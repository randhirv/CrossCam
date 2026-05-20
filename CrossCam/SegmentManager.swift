import Foundation
import AVFoundation

/// Manages dual-file segment rotation for the rolling buffer.
/// Two segment files alternate: when one reaches ~65s, the next starts,
/// then the old one closes. This guarantees ≥60s of lookback at any time.
///
/// Thread-safety contract:
/// ALL methods on this class must be called exclusively on `RecordingEngine.writerQueue`.
/// There is no internal synchronization — callers are responsible for serializing access
/// via that queue. Do not call any method from the main thread or any other queue.
final class SegmentManager {

    struct Segment {
        let url: URL
        let startTime: Date
        var endTime: Date?
        var duration: TimeInterval {
            (endTime ?? Date()).timeIntervalSince(startTime)
        }
    }

    private let segmentDirectory: URL
    private let maxSegmentDuration: TimeInterval = 65

    /// Completed segments available for lookback stitching (oldest first)
    private(set) var completedSegments: [Segment] = []

    /// The segment currently being written to
    private(set) var activeSegment: Segment?

    /// ISSUE-041: URLs that must not be pruned (pre-roll segments locked for an in-progress export).
    private var lockedSegmentURLs: Set<URL> = []

    init() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("CrossCam_Segments", isDirectory: true)
        self.segmentDirectory = tmp
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    }

    // MARK: - Segment Lifecycle
    // MARK: - writerQueue only

    /// Create a new segment file URL and mark it as active.
    func beginNewSegment() -> URL {
        let filename = "seg_\(UUID().uuidString).mov"
        let url = segmentDirectory.appendingPathComponent(filename)
        let segment = Segment(url: url, startTime: Date())
        activeSegment = segment
        return url
    }

    /// Finalize the active segment — move it to completed list.
    func finalizeActiveSegment() {
        guard var segment = activeSegment else { return }
        segment.endTime = Date()
        completedSegments.append(segment)
        activeSegment = nil
        pruneOldSegments()
    }

    /// ISSUE-040: Discard the active segment without adding it to completedSegments.
    /// Use this when the underlying AVAssetWriter was cancelled (zero frames written)
    /// and the file has already been deleted — no ghost entry should enter completedSegments.
    func cancelActiveSegment() {
        activeSegment = nil
    }

    // MARK: - Lock / Unlock (ISSUE-041)
    // MARK: - writerQueue only

    /// Protect segments from pruning while they are needed for an in-progress export.
    func lockSegments(_ segments: [Segment]) {
        for seg in segments { lockedSegmentURLs.insert(seg.url) }
    }

    /// Release all segment locks after export completes.
    func unlockAllSegments() {
        lockedSegmentURLs.removeAll()
    }

    /// Check if the active segment has exceeded its max duration.
    var shouldRotate: Bool {
        guard let active = activeSegment else { return true }
        return active.duration >= maxSegmentDuration
    }

    // MARK: - Lookback
    // MARK: - writerQueue only

    /// Returns segment URLs covering approximately the last `seconds` of footage.
    func segmentsForLookback(seconds: TimeInterval = 60) -> [Segment] {
        let cutoff = Date().addingTimeInterval(-seconds)
        // Include active segment + any completed segments that overlap the window
        var result: [Segment] = []
        for seg in completedSegments {
            if (seg.endTime ?? Date()) > cutoff {
                result.append(seg)
            }
        }
        if let active = activeSegment {
            result.append(active)
        }
        return result.sorted { $0.startTime < $1.startTime }
    }

    // MARK: - Cleanup
    // MARK: - writerQueue only

    /// Remove old segments aggressively — keep only the 2 most recent non-locked completed segments.
    /// ISSUE-041: Locked segments (pre-roll awaiting export) are never pruned by either policy.
    private func pruneOldSegments() {
        // Time-based: remove anything older than 90 seconds, but never locked segments
        let cutoff = Date().addingTimeInterval(-90)
        let expired = completedSegments.filter {
            ($0.endTime ?? Date()) < cutoff && !lockedSegmentURLs.contains($0.url)
        }
        for seg in expired {
            try? FileManager.default.removeItem(at: seg.url)
        }
        completedSegments.removeAll { ($0.endTime ?? Date()) < cutoff && !lockedSegmentURLs.contains($0.url) }

        // Count-based: keep at most 2 non-locked completed segments
        while completedSegments.filter({ !lockedSegmentURLs.contains($0.url) }).count > 2 {
            guard let oldestIdx = completedSegments.indices.first(where: {
                !lockedSegmentURLs.contains(completedSegments[$0].url)
            }) else { break }
            let oldest = completedSegments.remove(at: oldestIdx)
            try? FileManager.default.removeItem(at: oldest.url)
        }
    }

    /// Delete all segment files (app termination cleanup).
    func deleteAll() {
        for seg in completedSegments {
            try? FileManager.default.removeItem(at: seg.url)
        }
        if let active = activeSegment {
            try? FileManager.default.removeItem(at: active.url)
        }
        completedSegments.removeAll()
        activeSegment = nil
        lockedSegmentURLs.removeAll()
    }
}

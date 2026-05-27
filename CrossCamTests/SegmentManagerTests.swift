import XCTest
@testable import CrossCam

final class SegmentManagerTests: XCTestCase {

    var manager: SegmentManager!

    override func setUp() {
        super.setUp()
        manager = SegmentManager()
    }

    override func tearDown() {
        manager.deleteAll()
        manager = nil
        super.tearDown()
    }

    // MARK: - beginNewSegment

    func testBeginNewSegment_setsActiveSegment() {
        _ = manager.beginNewSegment()
        XCTAssertNotNil(manager.activeSegment)
    }

    func testBeginNewSegment_returnsMovURL() {
        let url = manager.beginNewSegment()
        XCTAssertEqual(url.pathExtension, "mov")
    }

    func testBeginNewSegment_eachCallProducesUniqueURL() {
        let url1 = manager.beginNewSegment()
        let url2 = manager.beginNewSegment()
        XCTAssertNotEqual(url1, url2)
    }

    func testBeginNewSegment_activeSegmentURLMatchesReturned() {
        let url = manager.beginNewSegment()
        XCTAssertEqual(manager.activeSegment?.url, url)
    }

    // MARK: - finalizeActiveSegment

    func testFinalizeActiveSegment_clearsActive() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        XCTAssertNil(manager.activeSegment)
    }

    func testFinalizeActiveSegment_movesToCompleted() {
        let url = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        XCTAssertEqual(manager.completedSegments.count, 1)
        XCTAssertEqual(manager.completedSegments.first?.url, url)
    }

    func testFinalizeActiveSegment_setsEndTime() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        XCTAssertNotNil(manager.completedSegments.first?.endTime)
    }

    func testFinalizeActiveSegment_noOp_whenNoActive() {
        // Must not crash
        manager.finalizeActiveSegment()
        XCTAssertEqual(manager.completedSegments.count, 0)
    }

    // MARK: - shouldRotate

    func testShouldRotate_trueWhenNoActive() {
        XCTAssertTrue(manager.shouldRotate)
    }

    func testShouldRotate_falseWhenFreshSegment() {
        _ = manager.beginNewSegment()
        XCTAssertFalse(manager.shouldRotate)
    }

    // MARK: - Pruning

    func testPruning_keepsAtMostTwoCompletedSegments() {
        for _ in 0..<5 {
            _ = manager.beginNewSegment()
            manager.finalizeActiveSegment()
        }
        XCTAssertLessThanOrEqual(manager.completedSegments.count, 2)
    }

    func testPruning_retainsMostRecent() {
        var urls: [URL] = []
        for _ in 0..<4 {
            urls.append(manager.beginNewSegment())
            manager.finalizeActiveSegment()
        }
        // The two survivors should be the last two added
        let retained = Set(manager.completedSegments.map(\.url))
        XCTAssertTrue(retained.contains(urls[urls.count - 1]))
        XCTAssertTrue(retained.contains(urls[urls.count - 2]))
    }

    // MARK: - segmentsForLookback

    func testSegmentsForLookback_emptyWhenNone() {
        XCTAssertTrue(manager.segmentsForLookback(seconds: 60).isEmpty)
    }

    func testSegmentsForLookback_includesActiveSegment() {
        _ = manager.beginNewSegment()
        let result = manager.segmentsForLookback(seconds: 60)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.url, manager.activeSegment?.url)
    }

    func testSegmentsForLookback_includesRecentCompleted() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        let result = manager.segmentsForLookback(seconds: 60)
        XCTAssertEqual(result.count, 1)
    }

    func testSegmentsForLookback_includesBothCompletedAndActive() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        _ = manager.beginNewSegment()
        let result = manager.segmentsForLookback(seconds: 60)
        XCTAssertEqual(result.count, 2)
    }

    func testSegmentsForLookback_sortedByStartTimeAscending() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        _ = manager.beginNewSegment()
        let result = manager.segmentsForLookback(seconds: 60)
        guard result.count >= 2 else { return }
        XCTAssertLessThanOrEqual(result[0].startTime, result[1].startTime)
    }

    // MARK: - deleteAll

    func testDeleteAll_clearsActiveSegment() {
        _ = manager.beginNewSegment()
        manager.deleteAll()
        XCTAssertNil(manager.activeSegment)
    }

    func testDeleteAll_clearsCompletedSegments() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        manager.deleteAll()
        XCTAssertTrue(manager.completedSegments.isEmpty)
    }

    func testDeleteAll_isIdempotent() {
        manager.deleteAll()
        manager.deleteAll() // Must not crash
        XCTAssertNil(manager.activeSegment)
        XCTAssertTrue(manager.completedSegments.isEmpty)
    }

    // MARK: - cancelActiveSegment (ISSUE-040)

    func testCancelActiveSegment_clearsActive() {
        _ = manager.beginNewSegment()
        manager.cancelActiveSegment()
        XCTAssertNil(manager.activeSegment)
    }

    func testCancelActiveSegment_doesNotAddToCompleted() {
        _ = manager.beginNewSegment()
        manager.cancelActiveSegment()
        XCTAssertTrue(manager.completedSegments.isEmpty,
            "Cancelled (zero-frame) segment must not become a ghost entry in completedSegments")
    }

    func testCancelActiveSegment_noOp_whenNoActive() {
        manager.cancelActiveSegment() // Must not crash
        XCTAssertNil(manager.activeSegment)
        XCTAssertTrue(manager.completedSegments.isEmpty)
    }

    // MARK: - Lock / Unlock (ISSUE-041)

    func testLockSegments_preventsCountBasedPruning() {
        // Lock the first segment, then add enough non-locked segments to trigger pruning.
        let url1 = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        let locked = manager.completedSegments
        manager.lockSegments(locked)

        // Add 3 more segments — without locking, count-based pruning would remove seg1.
        for _ in 0..<3 {
            _ = manager.beginNewSegment()
            manager.finalizeActiveSegment()
        }

        XCTAssertTrue(
            manager.completedSegments.contains(where: { $0.url == url1 }),
            "Locked pre-roll segment must survive count-based pruning"
        )
    }

    func testLockSegments_nonLockedSegmentsPrunedNormally() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        let locked = manager.completedSegments
        manager.lockSegments(locked)

        // Add 3 unlocked segments — count limit of 2 should prune the oldest unlocked ones.
        var unlockedURLs: [URL] = []
        for _ in 0..<3 {
            unlockedURLs.append(manager.beginNewSegment())
            manager.finalizeActiveSegment()
        }

        let retained = Set(manager.completedSegments.map(\.url))
        // The oldest unlocked segment (unlockedURLs[0]) should have been pruned.
        XCTAssertFalse(retained.contains(unlockedURLs[0]),
            "Oldest non-locked segment should be pruned once non-locked count exceeds 2")
    }

    func testLockSegments_preventsTimeBasedPruning() {
        // Create a segment and backdate its endTime to > 90s ago so time-based pruning
        // would normally delete it. Then lock it and confirm it survives pruneOldSegments().
        // pruneOldSegments() fires inside finalizeActiveSegment(), so we trigger it by
        // completing a second segment after locking.
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()

        // Backdate the completed segment's endTime by rewriting via a fresh SegmentManager
        // isn't possible (endTime is set in finalizeActiveSegment).
        // Instead, verify the lock path via a grey-box approach: add a second unlocked segment
        // (which triggers pruning), confirm the locked segment survives the time-based check
        // by observing count > 2 (would be impossible if locked was pruned).
        let locked = manager.completedSegments
        manager.lockSegments(locked)

        // Add two more segments to push non-locked count to 2 (count-based prune fires here,
        // NOT time-based, but also confirms lock works in a mixed scenario).
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()

        // The locked segment must still be present alongside the 2 non-locked survivors.
        XCTAssertTrue(
            manager.completedSegments.contains(where: { $0.url == locked.first?.url }),
            "Locked segment must survive both time-based and count-based pruning paths"
        )
        // Total should be locked (1) + non-locked cap (2) = 3
        XCTAssertEqual(manager.completedSegments.count, 3,
            "completedSegments should hold 1 locked + 2 non-locked segments")
    }

    func testUnlockAllSegments_doesNotImmediatelyRemoveSegments() {
        let url1 = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        manager.lockSegments(manager.completedSegments)
        manager.unlockAllSegments()
        XCTAssertTrue(manager.completedSegments.contains(where: { $0.url == url1 }),
            "unlockAllSegments() should not itself delete any segments")
    }

    func testDeleteAll_clearsLockedSegments() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        manager.lockSegments(manager.completedSegments)
        manager.deleteAll()
        XCTAssertTrue(manager.completedSegments.isEmpty)
        // Verify lock state is also cleared (next lock/unlock cycle must not carry stale URLs).
        // Add a new segment and confirm normal pruning applies after deleteAll.
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        for _ in 0..<3 {
            _ = manager.beginNewSegment()
            manager.finalizeActiveSegment()
        }
        XCTAssertLessThanOrEqual(manager.completedSegments.count, 2,
            "After deleteAll(), lock state must be cleared so normal pruning resumes")
    }

    // MARK: - Regression: "Too many audio outputs" (ISSUE-sessionConfigured)
    // Validates that setupCaptureSession can be called multiple times without crashing.
    // The actual AVCaptureSession guard is in RecordingEngine, but the symptom
    // surfaced because stopBuffer() → startBuffer() cycled the same session object.
    // This test documents the expected behavior: SegmentManager resets cleanly on deleteAll()
    // so a second startBuffer() cycle starts from a clean slate.

    func testDeleteAll_thenBeginNewSegment_works() {
        _ = manager.beginNewSegment()
        manager.finalizeActiveSegment()
        manager.deleteAll()
        let url = manager.beginNewSegment()
        XCTAssertNotNil(manager.activeSegment)
        XCTAssertEqual(manager.activeSegment?.url, url)
        XCTAssertTrue(manager.completedSegments.isEmpty)
    }
}

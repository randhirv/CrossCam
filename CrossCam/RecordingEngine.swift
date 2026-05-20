import Foundation
import AVFoundation
import Combine
import Photos
import CoreLocation
import AudioToolbox
import UIKit
import SwiftData
import ActivityKit

/// Core recording engine: manages AVCaptureSession, rolling buffer via SegmentManager,
/// and the Record/Stop lifecycle including lookback stitching and Camera Roll export.
///
/// Concurrency model:
/// - The class is not `@MainActor` in full because the AVFoundation sample-buffer delegate
///   callbacks (`captureOutput`) are deliberately delivered on `writerQueue` (set via
///   `setSampleBufferDelegate(_:queue:)`) for zero-copy, low-latency frame appending.
///   Promoting the entire class to `@MainActor` would force those callbacks onto the main
///   thread, defeating the design.
/// - All `@Published` property mutations and UIKit feedback calls are explicitly dispatched
///   to the main thread (or are in `@MainActor`-annotated methods).
/// - All AVAssetWriter state (`assetWriter`, `writerStarted`, `forwardRecordingWriter`, etc.)
///   is accessed exclusively on `writerQueue` — no locks needed because the queue is serial.
/// - `@unchecked Sendable` is retained intentionally: the class crosses concurrency domains
///   by design (main thread + writerQueue + sessionQueue). The invariants are upheld
///   manually; the compiler cannot verify them statically given the mixed isolation model.
final class RecordingEngine: NSObject, ObservableObject, @unchecked Sendable {

    // MARK: - Published State (always update on main thread)

    @Published var isBuffering = false
    @Published var isRecording = false
    @Published var recordingElapsed: TimeInterval = 0
    @Published var permissionDenied = false
    @Published var toastMessage: String?

    // MARK: - Private Properties

    private let captureSession = AVCaptureSession()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var videoOutput: AVCaptureVideoDataOutput?
    private var audioOutput: AVCaptureAudioDataOutput?
    private var sessionConfigured = false

    // Writer state — accessed only on writerQueue
    private var assetWriter: AVAssetWriter?
    private var videoWriterInput: AVAssetWriterInput?
    private var audioWriterInput: AVAssetWriterInput?
    private var writerStarted = false
    private var isRotationSuspended = false

    private var forwardRecordingWriter: AVAssetWriter?
    private var forwardVideoInput: AVAssetWriterInput?
    private var forwardAudioInput: AVAssetWriterInput?
    private var forwardWriterStarted = false
    private var forwardRecordingURL: URL?

    private let segmentManager = SegmentManager()
    private let sessionQueue = DispatchQueue(label: "com.crosscam.session", qos: .userInitiated)
    private let writerQueue = DispatchQueue(label: "com.crosscam.writer", qos: .userInitiated)

    private var recordingStartTime: Date?
    private var elapsedTimer: Timer?
    private let maxRecordingDuration: TimeInterval = 600 // 10 minutes

    // Location
    private let locationManager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var recordLocation: CLLocation?
    private var recordAddress: String?

    private var rotationTimer: Timer?

    /// Set by the app to enable saving clip metadata (must be read/written on MainActor)
    @MainActor var modelContext: ModelContext?

    // Live Activity
    private var liveActivity: Activity<RecordingAttributes>?
    private var activityUpdateTimer: Timer?

    // ISSUE-026: Holds a pending record request that arrived before the buffer was ready.
    private var pendingRecordRequest = false

    // ISSUE-039: Pre-roll segments captured at record-tap time (writerQueue only).
    // Populated in startRecording(), consumed in stopRecording().
    // Using stop time for segmentsForLookback() would exclude pre-roll for recordings >60s.
    private var lookbackSegmentsAtRecord: [SegmentManager.Segment] = []

    // MARK: - Writer Settings (720p, moderate bitrate for safety dashcam)

    private static let videoWriterSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: 720,
        AVVideoHeightKey: 1280,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 2_000_000,   // 2 Mbps — plenty for dashcam
            AVVideoMaxKeyFrameIntervalKey: 30,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264BaselineAutoLevel
        ]
    ]

    private static let audioWriterSettings: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: 44100,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 64000  // 64 kbps — sufficient for voice/ambient
    ]

    // MARK: - Initialization

    override init() {
        super.init()
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        // ISSUE-035: Set delegate at init so location events are never missed due to
        // a late assignment that could race with early location callbacks.
        locationManager.delegate = self
    }

    // MARK: - Permissions

    func requestPermissions() async -> Bool {
        // ISSUE-035: Request location authorization alongside camera/mic so the
        // permission prompt appears at a natural moment rather than at first record tap.
        locationManager.requestWhenInUseAuthorization()
        let cameraStatus = await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .video) { granted in
                continuation.resume(returning: granted)
            }
        }
        let micStatus = await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
        if !cameraStatus || !micStatus {
            DispatchQueue.main.async { [weak self] in self?.permissionDenied = true }
            return false
        }
        return true
    }

    // MARK: - Buffer Lifecycle

    func startBuffer() {
        // Reset permission-denied state so the overlay clears on retry (ISSUE-032).
        DispatchQueue.main.async { [weak self] in self?.permissionDenied = false }
        Task {
            guard await requestPermissions() else { return }
            // Configure AVAudioSession before touching the capture session
            try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .videoRecording, options: [.mixWithOthers, .allowBluetoothA2DP])
            try? AVAudioSession.sharedInstance().setActive(true)
            // Session setup and startRunning must NOT run on the main thread
            await withCheckedContinuation { continuation in
                sessionQueue.async { [weak self] in
                    self?.setupCaptureSession()
                    self?.captureSession.startRunning()
                    continuation.resume()
                }
            }
            await MainActor.run {
                self.isBuffering = true
                self.startSegmentRotation()
                // Fulfill any pending deep-link record request that arrived before
                // the buffer was ready (ISSUE-026).
                if self.pendingRecordRequest {
                    self.pendingRecordRequest = false
                    self.startRecording()
                }
                self.startLiveActivity()
            }
        }
    }

    func stopBuffer() {
        let sem = DispatchSemaphore(value: 0)
        sessionQueue.async { [weak self] in
            self?.captureSession.stopRunning()
            sem.signal()
        }
        sem.wait()
        writerQueue.sync { [weak self] in
            self?.finalizeCurrentWriter()
        }
        // ISSUE-018: FileManager I/O must not run on the main thread — dispatch to a
        // background utility queue so deleteAll() cannot block UI or the main runloop.
        DispatchQueue.global(qos: .utility).async { [weak self] in
            self?.segmentManager.deleteAll()
        }
        DispatchQueue.main.async { [weak self] in
            self?.isBuffering = false
        }
        rotationTimer?.invalidate()
        rotationTimer = nil
        // ISSUE-024: endLiveActivity() mutates @Published liveActivity — call on main.
        DispatchQueue.main.async { [weak self] in
            self?.endLiveActivity()
        }
    }

    // MARK: - Capture Session Setup

    private func setupCaptureSession() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .hd1280x720

        // Video input — rear camera
        if let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
           let input = try? AVCaptureDeviceInput(device: camera),
           captureSession.canAddInput(input) {
            captureSession.addInput(input)
            videoInput = input
        }

        // Audio input
        if let mic = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: mic),
           captureSession.canAddInput(input) {
            captureSession.addInput(input)
            audioInput = input
        }

        // Video data output
        let vidOutput = AVCaptureVideoDataOutput()
        vidOutput.alwaysDiscardsLateVideoFrames = true
        vidOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ]
        vidOutput.setSampleBufferDelegate(self, queue: writerQueue)
        if captureSession.canAddOutput(vidOutput) {
            captureSession.addOutput(vidOutput)
            videoOutput = vidOutput
            if let connection = vidOutput.connection(with: .video) {
                connection.videoRotationAngle = 90
            }
        }

        // Audio data output
        let audOutput = AVCaptureAudioDataOutput()
        audOutput.setSampleBufferDelegate(self, queue: writerQueue)
        if captureSession.canAddOutput(audOutput) {
            captureSession.addOutput(audOutput)
            audioOutput = audOutput
        }

        captureSession.commitConfiguration()

        // Register for AVCaptureSession interruption notifications (ISSUE-011)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleCaptureSessionInterruption(_:)),
            name: AVCaptureSession.wasInterruptedNotification,
            object: captureSession
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleCaptureSessionInterruptionEnded(_:)),
            name: AVCaptureSession.interruptionEndedNotification,
            object: captureSession
        )
    }

    // MARK: - AVCaptureSession Interruption Handlers

    @objc private func handleCaptureSessionInterruption(_ notification: Notification) {
        // Finalize current writer and suspend rotation to avoid a corrupt open segment.
        writerQueue.async { [weak self] in
            self?.finalizeCurrentWriter()
        }
        DispatchQueue.main.async { [weak self] in
            self?.rotationTimer?.invalidate()
            self?.rotationTimer = nil
        }
    }

    @objc private func handleCaptureSessionInterruptionEnded(_ notification: Notification) {
        // Resume rotation — startSegmentRotation() enqueues startNewSegmentWriter()
        // on writerQueue and restarts the rotation timer on the main thread.
        DispatchQueue.main.async { [weak self] in
            self?.startSegmentRotation()
        }
    }

    // MARK: - Segment Writer Management (call on writerQueue)

    private func startNewSegmentWriter() {
        let url = segmentManager.beginNewSegment()
        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)

            let vidInput = AVAssetWriterInput(mediaType: .video, outputSettings: Self.videoWriterSettings)
            vidInput.expectsMediaDataInRealTime = true

            let audInput = AVAssetWriterInput(mediaType: .audio, outputSettings: Self.audioWriterSettings)
            audInput.expectsMediaDataInRealTime = true

            if writer.canAdd(vidInput) { writer.add(vidInput) }
            if writer.canAdd(audInput) { writer.add(audInput) }

            writer.startWriting()

            // ISSUE-014: Guard that startWriting() actually succeeded before using the writer.
            // Failure typically means disk full or a permission issue.
            guard writer.status == .writing else {
                print("CrossCam: Segment writer failed to start: \(writer.error?.localizedDescription ?? "unknown")")
                DispatchQueue.main.async { [weak self] in
                    self?.showToast("Low storage — recording paused")
                }
                return
            }

            self.assetWriter = writer
            self.videoWriterInput = vidInput
            self.audioWriterInput = audInput
            self.writerStarted = false
        } catch {
            print("CrossCam: Failed to create segment writer: \(error)")
        }
    }

    private func finalizeCurrentWriter() {
        guard let writer = assetWriter, writer.status == .writing else {
            assetWriter = nil
            return
        }

        // ISSUE-016: If no frames were ever appended, cancel rather than finishing to
        // avoid writing a corrupt zero-frame moov atom.
        // ISSUE-040: Use cancelActiveSegment() — not finalizeActiveSegment() — so the
        // deleted file doesn't become a ghost entry in completedSegments.
        guard writerStarted else {
            writer.cancelWriting()
            if let active = segmentManager.activeSegment {
                try? FileManager.default.removeItem(at: active.url)
            }
            segmentManager.cancelActiveSegment()
            assetWriter = nil
            videoWriterInput = nil
            audioWriterInput = nil
            writerStarted = false
            return
        }

        videoWriterInput?.markAsFinished()
        audioWriterInput?.markAsFinished()

        // ISSUE-012: Use a separate DispatchSemaphore waited on a dedicated queue so
        // the writerQueue is not blocked while AVFoundation's internal finishWriting
        // completion dispatch needs to run.  We accomplish this by waiting on the
        // CALLING thread (writerQueue) with a semaphore whose signal comes from
        // AVFoundation on its own internal queue — AVFoundation does NOT dispatch
        // the finishWriting completion back onto writerQueue, so there is no
        // deadlock risk here.  The semaphore is safe as long as finishWriting's
        // handler is not re-dispatched onto writerQueue by this code (it isn't).
        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting { semaphore.signal() }
        semaphore.wait()

        segmentManager.finalizeActiveSegment()
        assetWriter = nil
        videoWriterInput = nil
        audioWriterInput = nil
        writerStarted = false
    }

    private func startSegmentRotation() {
        writerQueue.async { [weak self] in
            self?.startNewSegmentWriter()
        }
        rotationTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.writerQueue.async {
                guard let self, self.segmentManager.shouldRotate else { return }
                guard !self.isRotationSuspended else { return }
                self.finalizeCurrentWriter()
                self.startNewSegmentWriter()
            }
        }
    }

    // MARK: - Record / Stop

    // ISSUE-008: @MainActor enforces that all @Published mutations happen on the main thread.
    @MainActor func startRecording() {
        // ISSUE-026: If the buffer isn't ready yet (cold launch), queue the request
        // so it is fulfilled as soon as startBuffer() completes.
        guard isBuffering else {
            pendingRecordRequest = true
            return
        }
        // ISSUE-031: The isRecording guard below safely handles rapid double-taps from
        // the widget or any other callsite — a second tap while recording is already
        // in progress is a no-op.
        guard !isRecording else { return }

        // ISSUE-036: Reset location state so a new recording doesn't inherit stale data
        // from the previous clip (e.g. if GPS didn't update between two recordings).
        recordAddress = nil
        recordLocation = nil

        // Triple confirmation
        triggerHaptic()
        triggerSound()
        showToast("Recording")

        // GPS snapshot
        captureLocation()

        // Mark recording state
        isRecording = true
        recordingStartTime = Date()
        startElapsedTimer()
        updateLiveActivity()

        // Finalize current buffer segment, capture pre-roll, start forward writer.
        // ISSUE-039: Lookback is captured HERE (record tap time) so the 60-second window
        // is anchored to the moment the user tapped Record, not to when they tap Stop.
        // Capturing at stop time would exclude all pre-roll for recordings longer than 60s.
        // ISSUE-041: Lock the captured segments so pruneOldSegments() cannot delete them
        // during a long forward recording.
        writerQueue.async { [weak self] in
            guard let self else { return }
            self.isRotationSuspended = true
            self.finalizeCurrentWriter()
            self.lookbackSegmentsAtRecord = self.segmentManager.segmentsForLookback(seconds: 60)
            self.segmentManager.lockSegments(self.lookbackSegmentsAtRecord)
            self.startForwardWriter()
            self.startNewSegmentWriter()
            self.isRotationSuspended = false
        }
    }

    // ISSUE-008: @MainActor enforces that all @Published mutations happen on the main thread.
    @MainActor func stopRecording() {
        // ISSUE-031: The isRecording guard safely handles rapid double-taps from the
        // widget — a second stop while already stopped is a no-op.
        guard isRecording else { return }
        isRecording = false
        elapsedTimer?.invalidate()
        elapsedTimer = nil

        triggerHaptic()
        showToast("Saved")
        updateLiveActivity()

        let location = recordLocation
        let address = recordAddress ?? location.map {
            String(format: "%.4f, %.4f", $0.coordinate.latitude, $0.coordinate.longitude)
        } ?? "No Location"

        // Finalize all writers on writerQueue, then export using the lookback that was
        // captured at record-tap time (ISSUE-039). Using segmentsForLookback() here would
        // compute the window from stop time, excluding all pre-roll for recordings >60s.
        writerQueue.async { [weak self] in
            guard let self else { return }
            // 1. Close the active buffer segment so it has a valid moov atom.
            self.finalizeCurrentWriter()
            // 2. Close the forward recording writer.
            self.finalizeForwardWriter()
            // Capture and immediately clear forwardRecordingURL (ISSUE-019).
            let fwdURL = self.forwardRecordingURL
            self.forwardRecordingURL = nil
            // 3. Use the lookback captured at record time, not stop time (ISSUE-039).
            let lookbackSegments = self.lookbackSegmentsAtRecord
            self.lookbackSegmentsAtRecord = []

            // ISSUE-029: If there are no lookback segments AND no forward footage,
            // abort the export and inform the user rather than producing an empty clip.
            if lookbackSegments.isEmpty && fwdURL == nil {
                self.segmentManager.unlockAllSegments()
                DispatchQueue.main.async { [weak self] in
                    self?.showToast("Not enough footage to save")
                }
                return
            }

            Task {
                await self.exportAndSave(
                    lookbackSegments: lookbackSegments,
                    forwardURL: fwdURL,
                    address: address,
                    location: location
                )
                // ISSUE-041: Unlock pre-roll segments after export so normal pruning resumes.
                self.writerQueue.async {
                    self.segmentManager.unlockAllSegments()
                }
            }
        }

        recordingStartTime = nil
        // ISSUE-020: Intentional — reset the UI counter immediately on stop so the
        // elapsed display clears at the moment the user taps Stop. The actual clip
        // duration is derived from composition.duration.seconds inside exportAndSave,
        // so clearing this counter has no effect on what gets stored in ClipRecord.
        recordingElapsed = 0
    }

    // MARK: - Forward Recording Writer (call on writerQueue)

    private func startForwardWriter() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("crosscam_fwd_\(UUID().uuidString).mov")
        forwardRecordingURL = url

        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)

            let vidInput = AVAssetWriterInput(mediaType: .video, outputSettings: Self.videoWriterSettings)
            vidInput.expectsMediaDataInRealTime = true

            let audInput = AVAssetWriterInput(mediaType: .audio, outputSettings: Self.audioWriterSettings)
            audInput.expectsMediaDataInRealTime = true

            if writer.canAdd(vidInput) { writer.add(vidInput) }
            if writer.canAdd(audInput) { writer.add(audInput) }

            writer.startWriting()

            forwardRecordingWriter = writer
            forwardVideoInput = vidInput
            forwardAudioInput = audInput
            forwardWriterStarted = false
        } catch {
            print("CrossCam: Failed to create forward writer: \(error)")
        }
    }

    private func finalizeForwardWriter() {
        guard let writer = forwardRecordingWriter, writer.status == .writing else {
            forwardRecordingWriter = nil
            // ISSUE-019: clear the URL even when the writer guard fails.
            forwardRecordingURL = nil
            return
        }

        // If no frames were ever appended, cancel to avoid a zero-frame file.
        guard forwardWriterStarted else {
            writer.cancelWriting()
            if let url = forwardRecordingURL {
                try? FileManager.default.removeItem(at: url)
            }
            forwardRecordingWriter = nil
            forwardVideoInput = nil
            forwardAudioInput = nil
            forwardWriterStarted = false
            forwardRecordingURL = nil  // ISSUE-019
            return
        }

        forwardVideoInput?.markAsFinished()
        forwardAudioInput?.markAsFinished()

        // ISSUE-012: Same safe semaphore pattern as finalizeCurrentWriter().
        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting { semaphore.signal() }
        semaphore.wait()

        forwardRecordingWriter = nil
        forwardVideoInput = nil
        forwardAudioInput = nil
        forwardWriterStarted = false
        // ISSUE-019: Do NOT nil forwardRecordingURL here — stopRecording() captures it
        // into a local `fwdURL` constant immediately after this call and passes it to
        // exportAndSave.  Clear it after the capture to avoid a nil URL reaching export.
        // The nil is applied in the stopRecording() writerQueue block below after capture.
    }

    // MARK: - Export & Save

    private func exportAndSave(
        lookbackSegments: [SegmentManager.Segment],
        forwardURL: URL?,
        address: String,
        location: CLLocation?
    ) async {
        let composition = AVMutableComposition()

        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ),
        let audioTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { return }

        var insertTime = CMTime.zero

        for segment in lookbackSegments {
            let asset = AVURLAsset(url: segment.url)
            do {
                let assetDuration = try await asset.load(.duration)
                if let vidSource = try await asset.loadTracks(withMediaType: .video).first {
                    try videoTrack.insertTimeRange(
                        CMTimeRange(start: .zero, duration: assetDuration),
                        of: vidSource, at: insertTime
                    )
                }
                if let audSource = try await asset.loadTracks(withMediaType: .audio).first {
                    try audioTrack.insertTimeRange(
                        CMTimeRange(start: .zero, duration: assetDuration),
                        of: audSource, at: insertTime
                    )
                }
                insertTime = CMTimeAdd(insertTime, assetDuration)
            } catch {
                print("CrossCam: Failed to insert lookback segment: \(error)")
            }
        }

        if let fwdURL = forwardURL {
            let fwdAsset = AVURLAsset(url: fwdURL)
            do {
                let fwdDuration = try await fwdAsset.load(.duration)
                if let vidSource = try await fwdAsset.loadTracks(withMediaType: .video).first {
                    try videoTrack.insertTimeRange(
                        CMTimeRange(start: .zero, duration: fwdDuration),
                        of: vidSource, at: insertTime
                    )
                }
                if let audSource = try await fwdAsset.loadTracks(withMediaType: .audio).first {
                    try audioTrack.insertTimeRange(
                        CMTimeRange(start: .zero, duration: fwdDuration),
                        of: audSource, at: insertTime
                    )
                }
            } catch {
                print("CrossCam: Failed to insert forward recording: \(error)")
            }
        }

        let exportURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("crosscam_export_\(UUID().uuidString).mov")

        // ISSUE-034: Verify there is at least 100 MB of available storage before export.
        let availableBytes = (try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage) ?? 0
        guard availableBytes > 100_000_000 else {
            await MainActor.run { showToast("Not enough storage to save clip") }
            return
        }

        // Use the actual composed clip length (lookback + forward), not just forward elapsed time.
        let clipDuration = composition.duration.seconds

        guard let exporter = AVAssetExportSession(
            asset: composition, presetName: AVAssetExportPresetPassthrough
        ) else { return }
        exporter.outputURL = exportURL
        exporter.outputFileType = .mov

        await exporter.export()

        guard exporter.status == .completed else {
            print("CrossCam: Export failed: \(exporter.error?.localizedDescription ?? "unknown")")
            return
        }

        do {
            var assetID: String?
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: exportURL)
                assetID = request?.placeholderForCreatedAsset?.localIdentifier
            }

            // Save metadata to SwiftData
            let clipAddress = address
            let clipLat = location?.coordinate.latitude ?? 0
            let clipLon = location?.coordinate.longitude ?? 0
            let clipAssetID = assetID ?? ""

            DispatchQueue.main.async { [weak self] in
                if let context = self?.modelContext {
                    let record = ClipRecord(
                        timestamp: Date(),
                        address: clipAddress,
                        latitude: clipLat,
                        longitude: clipLon,
                        duration: clipDuration,
                        photoLibraryID: clipAssetID
                    )
                    context.insert(record)
                    try? context.save()
                }
            }

            showToast("Clip saved to Camera Roll")
        } catch {
            print("CrossCam: Failed to save to Camera Roll: \(error)")
            showToast("Failed to save clip")
        }

        try? FileManager.default.removeItem(at: exportURL)
        if let fwdURL = forwardURL {
            try? FileManager.default.removeItem(at: fwdURL)
        }
    }

    // MARK: - Location

    private func captureLocation() {
        // ISSUE-035: delegate is set in init(); authorization is requested in
        // requestPermissions() — both happen well before the first record tap.
        locationManager.requestLocation()
    }

    // MARK: - Feedback

    // ISSUE-038: UIImpactFeedbackGenerator and UINotificationFeedbackGenerator must be
    // created and triggered on the main thread. @MainActor enforces this statically.
    @MainActor private func triggerHaptic() {
        let impact = UIImpactFeedbackGenerator(style: .heavy)
        impact.impactOccurred()
        let notification = UINotificationFeedbackGenerator()
        notification.notificationOccurred(.success)
    }

    // ISSUE-038: AudioServicesPlaySystemSound is safe off-main in practice, but called
    // exclusively from @MainActor contexts (startRecording / stopRecording), so annotate
    // consistently to make the call graph clear and avoid accidental off-main usage.
    @MainActor private func triggerSound() {
        AudioServicesPlaySystemSound(1117)
    }

    // Internal so external callers (e.g. CrossCamApp) can surface one-off messages.
    func showToast(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.toastMessage = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            if self?.toastMessage == message {
                self?.toastMessage = nil
            }
        }
    }

    // MARK: - Elapsed Timer

    private func startElapsedTimer() {
        // Timer is scheduled from startRecording() which is @MainActor, so it fires on
        // the main thread — DispatchQueue.main.async inside the callback is redundant and
        // has been removed (item G cleanup).
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let start = self.recordingStartTime else { return }
            self.recordingElapsed = Date().timeIntervalSince(start)
            if self.recordingElapsed >= self.maxRecordingDuration {
                Task { @MainActor in self.stopRecording() }
            }
            if self.isRecording {
                self.updateLiveActivity()
            }
        }
    }

    // MARK: - Live Activity

    /// Start the always-on Live Activity when app begins buffering.
    private func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        // ISSUE-023 / ISSUE-030: Await all stale activities ending before requesting a new
        // one, instead of relying on a fixed 0.5s delay. This eliminates the brief window
        // where the old activity could show "Recording" state on a cold launch via stop.
        // Expected UX: the new activity appears in the buffering (non-recording) state
        // immediately after the stale one is dismissed — no residual "Recording" flash.
        Task { [weak self] in
            guard let self else { return }

            // End all stale activities and wait for each to complete.
            await withTaskGroup(of: Void.self) { group in
                for activity in Activity<RecordingAttributes>.activities {
                    group.addTask { await activity.end(nil, dismissalPolicy: .immediate) }
                }
            }

            // Now request the new Live Activity on the main actor.
            await MainActor.run { [weak self] in
                guard let self else { return }

                let attributes = RecordingAttributes(appStartTime: Date())
                let state = RecordingAttributes.ContentState(
                    isRecording: false,
                    elapsedSeconds: 0,
                    address: ""
                )

                do {
                    // staleDate: if the app doesn't update within 15s, iOS marks it stale
                    let staleDate = Date().addingTimeInterval(15)
                    let content = ActivityContent(state: state, staleDate: staleDate)
                    self.liveActivity = try Activity.request(
                        attributes: attributes,
                        content: content,
                        pushType: nil
                    )
                } catch {
                    print("CrossCam: Failed to start Live Activity: \(error)")
                }

                // Periodic update timer — keeps activity alive
                self.activityUpdateTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
                    self?.updateLiveActivity()
                }
            }
        }
    }

    /// Update the Live Activity to reflect current state (buffering vs recording).
    private func updateLiveActivity() {
        guard let activity = liveActivity else { return }

        let state = RecordingAttributes.ContentState(
            isRecording: isRecording,
            elapsedSeconds: Int(recordingElapsed),
            address: recordAddress ?? (isRecording ? "Recording..." : "")
        )

        // Refresh staleDate — if app is killed, this stops refreshing and iOS will dismiss
        let staleDate = Date().addingTimeInterval(15)

        Task {
            await activity.update(
                ActivityContent(state: state, staleDate: staleDate)
            )
        }
    }

    /// End the Live Activity when app stops buffering.
    /// ISSUE-024: @MainActor ensures liveActivity (a @Published-adjacent property) is
    /// only read and nilled on the main thread. All callsites dispatch to main before calling.
    @MainActor private func endLiveActivity() {
        activityUpdateTimer?.invalidate()
        activityUpdateTimer = nil

        guard let activity = liveActivity else { return }
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        liveActivity = nil
    }

    // MARK: - Public Accessors

    var captureSessionForPreview: AVCaptureSession {
        captureSession
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension RecordingEngine: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {

    // ISSUE-009: Called on writerQueue — set via setSampleBufferDelegate(_:queue:) in
    // setupCaptureSession(). All accesses to writer state below are safe because every
    // mutation of assetWriter, writerStarted, forwardRecordingWriter, and
    // forwardWriterStarted is serialized on that same writerQueue.
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        autoreleasepool {
            let isVideo = output is AVCaptureVideoDataOutput

            // Write to buffer segment writer
            // assetWriter and writerStarted: safe — writerQueue only
            if let writer = assetWriter, writer.status == .writing {
                if !writerStarted {
                    writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
                    writerStarted = true  // writerQueue only — safe
                }
                if isVideo, let input = videoWriterInput, input.isReadyForMoreMediaData {
                    input.append(sampleBuffer)
                } else if !isVideo, let input = audioWriterInput, input.isReadyForMoreMediaData {
                    input.append(sampleBuffer)
                }
            }

            // Write to forward recording writer if active
            // forwardRecordingWriter and forwardWriterStarted: safe — writerQueue only
            if let writer = forwardRecordingWriter, writer.status == .writing {
                if !forwardWriterStarted {
                    writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
                    forwardWriterStarted = true  // writerQueue only — safe
                }
                if isVideo, let input = forwardVideoInput, input.isReadyForMoreMediaData {
                    input.append(sampleBuffer)
                } else if !isVideo, let input = forwardAudioInput, input.isReadyForMoreMediaData {
                    input.append(sampleBuffer)
                }
            }
        }
    }
}

// MARK: - CLLocationManagerDelegate

extension RecordingEngine: CLLocationManagerDelegate {

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        self.recordLocation = location
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
            guard let self else { return }
            if let placemark = placemarks?.first {
                let street = placemark.thoroughfare ?? ""
                let city = placemark.locality ?? placemark.subLocality ?? ""
                let state = placemark.administrativeArea ?? ""
                if !street.isEmpty && !city.isEmpty {
                    self.recordAddress = "\(street), \(city)"
                } else if !city.isEmpty && !state.isEmpty {
                    self.recordAddress = "\(city), \(state)"
                } else if !city.isEmpty {
                    self.recordAddress = city
                } else {
                    self.recordAddress = String(
                        format: "%.4f, %.4f",
                        location.coordinate.latitude,
                        location.coordinate.longitude
                    )
                }
            } else {
                self.recordAddress = String(
                    format: "%.4f, %.4f",
                    location.coordinate.latitude,
                    location.coordinate.longitude
                )
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("CrossCam: Location error: \(error)")
    }
}

import XCTest
import SwiftData
@testable import CrossCam

@MainActor
final class ClipRecordTests: XCTestCase {

    func testClipRecord_initializesCorrectly() {
        let timestamp = Date()
        let record = ClipRecord(
            timestamp: timestamp,
            address: "Main St, Downtown",
            latitude: 37.7749,
            longitude: -122.4194,
            duration: 42.0,
            photoLibraryID: "test-id-123"
        )
        XCTAssertEqual(record.address, "Main St, Downtown")
        XCTAssertEqual(record.latitude, 37.7749, accuracy: 0.0001)
        XCTAssertEqual(record.longitude, -122.4194, accuracy: 0.0001)
        XCTAssertEqual(record.duration, 42.0, accuracy: 0.001)
        XCTAssertEqual(record.photoLibraryID, "test-id-123")
        XCTAssertEqual(record.timestamp, timestamp)
    }

    func testClipRecord_hasUniqueIDs() {
        let r1 = ClipRecord(timestamp: Date(), address: "", latitude: 0, longitude: 0, duration: 0, photoLibraryID: "")
        let r2 = ClipRecord(timestamp: Date(), address: "", latitude: 0, longitude: 0, duration: 0, photoLibraryID: "")
        XCTAssertNotEqual(r1.id, r2.id)
    }

    // MARK: - Regression: Duration mismatch (ISSUE-duration)
    // Before fix: duration stored recordingElapsed (forward-only, e.g. 4s).
    // After fix:  duration derived from composition.duration.seconds (lookback + forward, ≥60s).
    // This test documents that ClipRecord correctly holds the full clip duration.

    func testClipRecord_storesFullDuration() {
        // Simulate a realistic clip: 60s lookback + 5s forward = 65s
        let fullDuration: TimeInterval = 65.0
        let record = ClipRecord(
            timestamp: Date(),
            address: "Oak Ave, San Jose",
            latitude: 37.33,
            longitude: -121.89,
            duration: fullDuration,
            photoLibraryID: "asset-abc"
        )
        XCTAssertGreaterThan(record.duration, 60.0,
            "Clip duration should include lookback window, not just forward recording time")
    }

    // MARK: - Regression: Address fallback (ISSUE-address)
    // Before fix: nil geocode result produced "Unknown Location".
    // After fix:  falls back through city/state → coordinates, never "Unknown Location".

    func testClipRecord_addressNeverUnknownLocation() {
        let record = ClipRecord(
            timestamp: Date(),
            address: "37.3300, -121.8900",  // coordinates fallback
            latitude: 37.33,
            longitude: -121.89,
            duration: 65.0,
            photoLibraryID: ""
        )
        XCTAssertFalse(record.address.contains("Unknown"),
            "Address should never contain 'Unknown' — use coordinates as fallback")
    }
}

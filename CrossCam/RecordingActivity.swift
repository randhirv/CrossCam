import ActivityKit
import Foundation

/// ActivityKit attributes for the CrossCam Live Activity.
/// Active whenever the app is running (buffering). Shows Record/Stop control.
struct RecordingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Whether the user has tapped Record and is actively saving footage.
        var isRecording: Bool
        /// Elapsed seconds since Record was tapped (0 when just buffering).
        var elapsedSeconds: Int
        /// Reverse-geocoded address (shown during recording).
        var address: String
    }

    /// The time the app started buffering.
    var appStartTime: Date
}

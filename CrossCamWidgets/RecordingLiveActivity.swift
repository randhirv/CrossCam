import ActivityKit
import SwiftUI
import WidgetKit

// ISSUE-027: Centralise deep-link URLs as static constants so force-unwraps are limited
// to a single, clearly annotated location. These are compile-time-safe static literals —
// the string values are fixed and will never fail URL parsing at runtime.
private enum DeepLink {
    static let stop   = URL(string: "crosscam://stop")!   // static literal, safe
    static let record = URL(string: "crosscam://record")! // static literal, safe
}

/// Always-on Live Activity: shows Record button when buffering, Stop button + timer when recording.
struct RecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingAttributes.self) { context in
            // MARK: - Lock Screen Banner
            lockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                // MARK: - Expanded Dynamic Island
                DynamicIslandExpandedRegion(.leading) {
                    if context.state.isRecording {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(.red)
                                .frame(width: 10, height: 10)
                            Text("REC")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                        }
                    } else {
                        HStack(spacing: 6) {
                            Image(systemName: "video.fill")
                                .foregroundStyle(.green)
                            Text("Ready")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        }
                    }
                }

                DynamicIslandExpandedRegion(.center) {
                    if context.state.isRecording {
                        Text(context.state.address)
                            .font(.caption)
                            .lineLimit(1)
                    } else {
                        Text("CrossCam")
                            .font(.caption.bold())
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isRecording {
                        Text("\(context.state.elapsedSeconds / 60):\(String(format: "%02d", context.state.elapsedSeconds % 60))")
                            .font(.system(.body, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    if context.state.isRecording {
                        Link(destination: DeepLink.stop) {
                            HStack {
                                Image(systemName: "stop.fill")
                                Text("Stop Recording")
                            }
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(.red, in: RoundedRectangle(cornerRadius: 14))
                        }
                    } else {
                        Link(destination: DeepLink.record) {
                            HStack {
                                Circle()
                                    .fill(.red)
                                    .frame(width: 16, height: 16)
                                Text("Record")
                            }
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(.gray.opacity(0.3), in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
            } compactLeading: {
                // MARK: - Compact Leading
                if context.state.isRecording {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(.red)
                            .frame(width: 8, height: 8)
                        Text("REC")
                            .font(.caption2.bold())
                            .foregroundStyle(.red)
                    }
                } else {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(.green)
                            .frame(width: 8, height: 8)
                        Text("CAM")
                            .font(.caption2.bold())
                            .foregroundStyle(.green)
                    }
                }
            } compactTrailing: {
                // MARK: - Compact Trailing
                if context.state.isRecording {
                    Text("\(context.state.elapsedSeconds / 60):\(String(format: "%02d", context.state.elapsedSeconds % 60))")
                        .font(.caption2)
                        .monospacedDigit()
                } else {
                    // Tap the pill to open the app and record
                    Image(systemName: "record.circle")
                        .foregroundStyle(.red)
                }
            } minimal: {
                // MARK: - Minimal
                if context.state.isRecording {
                    Circle()
                        .fill(.red)
                        .frame(width: 10, height: 10)
                } else {
                    Circle()
                        .fill(.green)
                        .frame(width: 10, height: 10)
                }
            }
        }
    }

    // MARK: - Lock Screen View

    @ViewBuilder
    private func lockScreenView(context: ActivityViewContext<RecordingAttributes>) -> some View {
        if context.state.isRecording {
            // Recording state: timer + stop button
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(.red)
                            .frame(width: 10, height: 10)
                        Text("Recording")
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    Text(context.state.address)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("\(context.state.elapsedSeconds / 60):\(String(format: "%02d", context.state.elapsedSeconds % 60))")
                    .font(.system(.title2, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.white)

                Link(destination: DeepLink.stop) {
                    Image(systemName: "stop.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.red, in: Circle())
                }
                .padding(.leading, 8)
            }
            .padding(16)
            .background(.black)
        } else {
            // Buffering state: ready indicator + record button
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(.green)
                            .frame(width: 10, height: 10)
                        Text("CrossCam Ready")
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    Text("Tap to record and save the last 60 seconds")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Link(destination: DeepLink.record) {
                    Circle()
                        .fill(.red)
                        .frame(width: 52, height: 52)
                        .overlay(
                            Circle()
                                .stroke(.white, lineWidth: 3)
                                .frame(width: 58, height: 58)
                        )
                }
            }
            .padding(16)
            .background(.black)
        }
    }
}

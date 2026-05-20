import SwiftUI

/// Main screen: full-screen camera preview with Record/Stop button and toast overlay.
struct MainRecordingView: View {
    @EnvironmentObject var engine: RecordingEngine

    var body: some View {
        ZStack {
            // Full-screen camera preview
            CameraPreviewView(session: engine.captureSessionForPreview)
                .ignoresSafeArea()

            // Permission denied overlay
            if engine.permissionDenied {
                permissionDeniedOverlay
            }

            // Toast notification
            if let toast = engine.toastMessage {
                VStack {
                    toastView(toast)
                    Spacer()
                }
                .padding(.top, 60)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Bottom controls
            VStack {
                Spacer()

                // Elapsed time during recording
                if engine.isRecording {
                    Text(formatTime(engine.recordingElapsed))
                        .font(.system(size: 20, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 16)
                }

                RecordButtonView(isRecording: engine.isRecording) {
                    if engine.isRecording {
                        engine.stopRecording()
                    } else {
                        engine.startRecording()
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.3), value: engine.toastMessage)
        .animation(.easeInOut(duration: 0.2), value: engine.isRecording)
    }

    // MARK: - Subviews

    private func toastView(_ message: String) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color.red)
                .frame(width: 10, height: 10)
            Text(message)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private var permissionDeniedOverlay: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill")
                .font(.system(size: 48))
                .foregroundColor(.white)
            Text("Camera & Microphone Access Required")
                .font(.headline)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
            Text("Open Settings to grant CrossCam access to your camera and microphone.")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(24)
    }

    // MARK: - Helpers

    private func formatTime(_ interval: TimeInterval) -> String {
        let minutes = Int(interval) / 60
        let seconds = Int(interval) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

#Preview {
    MainRecordingView()
        .environmentObject(RecordingEngine())
}

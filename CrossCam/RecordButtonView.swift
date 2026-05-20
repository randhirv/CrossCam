import SwiftUI

/// Large, one-handed Record/Stop button.
/// Red circle when idle → red square (Stop) when recording.
struct RecordButtonView: View {
    let isRecording: Bool
    let action: () -> Void

    private let buttonSize: CGFloat = 80
    private let ringSize: CGFloat = 96

    var body: some View {
        Button(action: action) {
            ZStack {
                // Outer ring
                Circle()
                    .stroke(Color.white, lineWidth: 4)
                    .frame(width: ringSize, height: ringSize)

                // Inner shape: circle (record) or rounded square (stop)
                if isRecording {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.red)
                        .frame(width: buttonSize * 0.45, height: buttonSize * 0.45)
                } else {
                    Circle()
                        .fill(Color.red)
                        .frame(width: buttonSize, height: buttonSize)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isRecording ? "Stop Recording" : "Start Recording")
        .animation(.easeInOut(duration: 0.2), value: isRecording)
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        VStack(spacing: 40) {
            RecordButtonView(isRecording: false, action: {})
            RecordButtonView(isRecording: true, action: {})
        }
    }
}

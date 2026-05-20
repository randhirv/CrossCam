import SwiftUI
import SwiftData

@main
struct CrossCamApp: App {
    @StateObject private var recordingEngine = RecordingEngine()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(recordingEngine)
                .onAppear {
                    recordingEngine.startBuffer()
                }
                .onOpenURL { url in
                    guard url.scheme == "crosscam" else { return }
                    switch url.host {
                    case "record":
                        recordingEngine.startRecording()
                    case "stop":
                        // When the app is backgrounded (not killed), isRecording is
                        // still true in the live @StateObject — call stop immediately.
                        //
                        // When the app is cold-launched by the deep link (e.g. after
                        // a force-quit), the buffer is gone and there is nothing to
                        // save. In that case stopRecording() will be a no-op because
                        // isRecording == false, which is the correct behaviour.
                        //
                        // The subtle race: onOpenURL can fire while startBuffer()'s
                        // internal Task{} is still awaiting permission checks. If
                        // isRecording was already true before backgrounding (warm
                        // resume path) this is not a concern — the guard passes and
                        // the writerQueue already has valid writers. No delay needed.
                        //
                        // ISSUE-033: If this is a cold launch (app was terminated while
                        // recording), isRecording == false and there is nothing to save.
                        // Show a toast so the user knows the clip was lost.
                        if !recordingEngine.isRecording {
                            recordingEngine.showToast("Recording was lost — app was closed")
                        }
                        recordingEngine.stopRecording()
                    default:
                        break
                    }
                }
        }
        .modelContainer(for: ClipRecord.self)
    }
}

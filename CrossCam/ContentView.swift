import SwiftUI
import SwiftData

/// Root tab view with Record and Clips tabs.
/// Injects the SwiftData ModelContext into RecordingEngine on appear.
struct ContentView: View {
    @EnvironmentObject var engine: RecordingEngine
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            MainRecordingView()
                .tabItem {
                    Label("Record", systemImage: "video.fill")
                }

            LogView()
                .tabItem {
                    Label("Clips", systemImage: "map")
                }
        }
        .onAppear {
            engine.modelContext = modelContext
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active && !engine.isBuffering && !engine.isRecording {
                engine.startBuffer()
            }
        }
    }
}

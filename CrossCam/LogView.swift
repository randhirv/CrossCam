import SwiftUI
import SwiftData

/// Log screen container with Map/List toggle.
struct LogView: View {
    @State private var showMap = true

    var body: some View {
        NavigationStack {
            Group {
                if showMap {
                    LogMapView()
                } else {
                    LogListView()
                }
            }
            .navigationTitle("Clips")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("View", selection: $showMap) {
                        Image(systemName: "map").tag(true)
                        Image(systemName: "list.bullet").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 100)
                }
            }
        }
    }
}

#Preview {
    LogView()
        .modelContainer(for: ClipRecord.self, inMemory: true)
}

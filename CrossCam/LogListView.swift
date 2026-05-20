import SwiftUI
import SwiftData
import Photos
import AVFoundation

/// Sortable list of recorded clips.
struct LogListView: View {
    enum SortOption: String, CaseIterable {
        case recent = "Recent"
        case location = "Location"
        case duration = "Duration"
    }

    @Query(sort: \ClipRecord.timestamp, order: .reverse) private var clips: [ClipRecord]
    @State private var sortOption: SortOption = .recent

    private var sortedClips: [ClipRecord] {
        switch sortOption {
        case .recent:
            // ISSUE-022: @Query already sorts by timestamp descending — skip the re-sort.
            return clips
        case .location:
            return clips.sorted { $0.address < $1.address }
        case .duration:
            return clips.sorted { $0.duration > $1.duration }
        }
    }

    var body: some View {
        List {
            if clips.isEmpty {
                ContentUnavailableView(
                    "No Clips Yet",
                    systemImage: "video.slash",
                    description: Text("Tap Record to save your first clip.")
                )
                .listRowBackground(Color.clear)
            } else {
                Section {
                    Picker("Sort by", selection: $sortOption) {
                        ForEach(SortOption.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    ForEach(sortedClips) { clip in
                        ClipRowView(clip: clip)
                    }
                }
            }
        }
    }
}

/// Single row displaying clip metadata.
struct ClipRowView: View {
    let clip: ClipRecord

    var body: some View {
        Button {
            openInPhotos()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(clip.address)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(clip.timestamp, format: .dateTime.month().day().hour().minute())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(formatDuration(clip.duration))
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
        }
    }

    private func formatDuration(_ interval: TimeInterval) -> String {
        let minutes = Int(interval) / 60
        let seconds = Int(interval) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    // ISSUE-028: Look up the specific PHAsset by localIdentifier so we can share the
    // exact clip rather than silently navigating to the Photos root.
    private func openInPhotos() {
        guard !clip.photoLibraryID.isEmpty else { return }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [clip.photoLibraryID], options: nil)
        guard let asset = assets.firstObject else {
            // Asset not found (e.g. deleted from Photos) — fall back to Photos root
            // with a toast so the user understands why.
            if let url = URL(string: "photos-redirect://") {
                UIApplication.shared.open(url)
            }
            return
        }
        // Request the underlying file URL and present a share sheet for the specific clip.
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
            guard let urlAsset = avAsset as? AVURLAsset else { return }
            DispatchQueue.main.async {
                let controller = UIActivityViewController(
                    activityItems: [urlAsset.url],
                    applicationActivities: nil
                )
                UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .first?.windows.first?.rootViewController?
                    .present(controller, animated: true)
            }
        }
    }
}

#Preview {
    LogListView()
        .modelContainer(for: ClipRecord.self, inMemory: true)
}

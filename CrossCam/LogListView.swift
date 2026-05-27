import SwiftUI
import SwiftData
import Photos
import AVFoundation
import AVKit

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

    // ISSUE-042: Previously UIActivityViewController (share sheet) was used, which never
    // worked because PHAsset.fetchAssets() always returns empty under .addOnly authorization.
    // Fix: request .readWrite authorization and play inline with AVKit.VideoPlayer.
    @State private var playbackItem: VideoPlaybackItem?
    @State private var showNotFoundAlert = false
    @State private var showPermissionAlert = false
    @State private var isLoading = false

    var body: some View {
        Button {
            fetchAndPlay()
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

                if isLoading {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Text(formatDuration(clip.duration))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)

                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 4)
        }
        .sheet(item: $playbackItem) { item in
            ClipPlayerView(item: item)
        }
        // Clip was deleted from the Photos library
        .alert("Clip Not Found", isPresented: $showNotFoundAlert) {
            Button("Open CrossCam Clips in Photos") {
                openCrossCamInPhotos()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clip may have been deleted from your Photos library.")
        }
        // User previously denied full library access
        .alert("Photos Access Needed", isPresented: $showPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("CrossCam needs full Photos access to replay clips. Enable it in Settings → Privacy → Photos → CrossCam.")
        }
    }

    private func formatDuration(_ interval: TimeInterval) -> String {
        let minutes = Int(interval) / 60
        let seconds = Int(interval) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    private func fetchAndPlay() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        switch status {
        case .authorized, .limited:
            performFetch()
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
                DispatchQueue.main.async {
                    if newStatus == .authorized || newStatus == .limited {
                        self.performFetch()
                    } else {
                        self.showPermissionAlert = true
                    }
                }
            }
        default:
            showPermissionAlert = true
        }
    }

    private func performFetch() {
        guard !clip.photoLibraryID.isEmpty else {
            showNotFoundAlert = true
            return
        }
        isLoading = true
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [clip.photoLibraryID], options: nil)
        guard let asset = assets.firstObject else {
            isLoading = false
            showNotFoundAlert = true
            return
        }
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .automatic
        PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
            DispatchQueue.main.async {
                self.isLoading = false
                guard let urlAsset = avAsset as? AVURLAsset else {
                    self.showNotFoundAlert = true
                    return
                }
                self.playbackItem = VideoPlaybackItem(url: urlAsset.url)
            }
        }
    }

    /// Open the Photos app. Best-effort: attempt to deep-link to a CrossCam album
    /// if one exists; fall back to Photos root.
    private func openCrossCamInPhotos() {
        // Search for a CrossCam album
        let collections = PHAssetCollection.fetchAssetCollections(
            with: .album, subtype: .albumRegular, options: nil
        )
        var crossCamCollection: PHAssetCollection?
        collections.enumerateObjects { collection, _, stop in
            if collection.localizedTitle == "CrossCam" {
                crossCamCollection = collection
                stop.pointee = true
            }
        }
        // photos-redirect:// opens Photos; no public URL scheme exists to deep-link
        // to a specific album, so we open the app root regardless.
        _ = crossCamCollection // reserved for future album deep-link support
        if let url = URL(string: "photos-redirect://") {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Shared playback types (used by LogListView + LogMapView)

/// Identifiable wrapper so VideoPlaybackItem can drive a .sheet(item:).
struct VideoPlaybackItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// Full-screen inline video player presented as a modal sheet.
struct ClipPlayerView: View {
    let item: VideoPlaybackItem
    @State private var player: AVPlayer?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VideoPlayer(player: player)
                .ignoresSafeArea(edges: .bottom)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .onAppear {
            let p = AVPlayer(url: item.url)
            player = p
            p.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

#Preview {
    LogListView()
        .modelContainer(for: ClipRecord.self, inMemory: true)
}

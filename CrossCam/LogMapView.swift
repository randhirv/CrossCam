import SwiftUI
import SwiftData
import MapKit
import Photos
import AVFoundation
import AVKit

/// Map view showing pins at clip recording locations.
struct LogMapView: View {
    @Query(sort: \ClipRecord.timestamp, order: .reverse) private var clips: [ClipRecord]
    @State private var selectedClip: ClipRecord?

    var body: some View {
        Map(selection: $selectedClip) {
            ForEach(clips) { clip in
                Marker(
                    clip.address,
                    coordinate: CLLocationCoordinate2D(
                        latitude: clip.latitude,
                        longitude: clip.longitude
                    )
                )
                .tag(clip)
                .tint(.red)
            }
        }
        .sheet(item: $selectedClip) { clip in
            ClipDetailSheet(clip: clip)
                .presentationDetents([.medium])
        }
        .overlay {
            if clips.isEmpty {
                ContentUnavailableView(
                    "No Clips Yet",
                    systemImage: "video.slash",
                    description: Text("Tap Record to save your first clip.")
                )
            }
        }
    }
}

/// Bottom sheet showing clip details with inline playback.
struct ClipDetailSheet: View {
    let clip: ClipRecord
    @Environment(\.dismiss) private var dismiss

    // ISSUE-042: Same fix as ClipRowView — request .readWrite auth, play inline.
    @State private var playbackItem: VideoPlaybackItem?
    @State private var showNotFoundAlert = false
    @State private var showPermissionAlert = false
    @State private var isLoading = false

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                Text(clip.address)
                    .font(.headline)
                Text(clip.timestamp, style: .date)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(clip.timestamp, style: .time)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 24) {
                Label(formatDuration(clip.duration), systemImage: "clock")
                Label(
                    String(format: "%.4f, %.4f", clip.latitude, clip.longitude),
                    systemImage: "location"
                )
                .font(.caption)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            Button {
                fetchAndPlay()
            } label: {
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    Label("Play Clip", systemImage: "play.circle.fill")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            .disabled(isLoading)
        }
        .padding(24)
        .sheet(item: $playbackItem) { item in
            ClipPlayerView(item: item)
        }
        .alert("Clip Not Found", isPresented: $showNotFoundAlert) {
            Button("Open Photos") {
                if let url = URL(string: "photos-redirect://") {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clip may have been deleted from your Photos library.")
        }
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
}

#Preview {
    LogMapView()
        .modelContainer(for: ClipRecord.self, inMemory: true)
}

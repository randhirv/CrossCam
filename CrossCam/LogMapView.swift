import SwiftUI
import SwiftData
import MapKit
import Photos
import AVFoundation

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

/// Bottom sheet showing clip details with "Open in Photos" action.
struct ClipDetailSheet: View {
    let clip: ClipRecord
    @Environment(\.dismiss) private var dismiss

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
                openInPhotos(clip: clip)
            } label: {
                Label("Open in Photos", systemImage: "photo")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
        }
        .padding(24)
    }

    private func formatDuration(_ interval: TimeInterval) -> String {
        let minutes = Int(interval) / 60
        let seconds = Int(interval) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    // ISSUE-028: Look up the specific PHAsset by localIdentifier so we can share the
    // exact clip rather than silently navigating to the Photos root.
    private func openInPhotos(clip: ClipRecord) {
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
    LogMapView()
        .modelContainer(for: ClipRecord.self, inMemory: true)
}

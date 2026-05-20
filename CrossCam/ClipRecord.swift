import Foundation
import SwiftData

@Model
final class ClipRecord {
    var id: UUID
    var timestamp: Date
    var address: String
    var latitude: Double
    var longitude: Double
    var duration: TimeInterval
    var photoLibraryID: String

    init(
        timestamp: Date,
        address: String,
        latitude: Double,
        longitude: Double,
        duration: TimeInterval,
        photoLibraryID: String
    ) {
        self.id = UUID()
        self.timestamp = timestamp
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.duration = duration
        self.photoLibraryID = photoLibraryID
    }
}

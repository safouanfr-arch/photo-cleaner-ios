import Foundation
import Photos

struct MediaAsset: Identifiable, Hashable, Sendable {
    let id: String
    let localIdentifier: String
    let creationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let isScreenshot: Bool
    let burstIdentifier: String?

    init(asset: PHAsset) {
        let normalizedBurstIdentifier = asset.burstIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        self.id = asset.localIdentifier
        self.localIdentifier = asset.localIdentifier
        self.creationDate = asset.creationDate
        self.pixelWidth = asset.pixelWidth
        self.pixelHeight = asset.pixelHeight
        self.isScreenshot = asset.mediaSubtypes.contains(.photoScreenshot)
        self.burstIdentifier = normalizedBurstIdentifier?.isEmpty == false ? normalizedBurstIdentifier : nil
    }
}

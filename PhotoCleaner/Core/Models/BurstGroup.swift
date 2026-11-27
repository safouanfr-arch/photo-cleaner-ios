import Foundation

struct BurstGroup: Identifiable, Hashable, Sendable {
    let id: String
    let burstIdentifier: String
    let assets: [MediaAsset]

    var assetCount: Int {
        assets.count
    }

    var coverAsset: MediaAsset? {
        assets.first
    }

    init(burstIdentifier: String, assets: [MediaAsset]) {
        self.id = burstIdentifier
        self.burstIdentifier = burstIdentifier
        self.assets = assets
    }
}

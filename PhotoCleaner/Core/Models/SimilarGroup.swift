import Foundation

struct SimilarGroup: Identifiable, Sendable {
    let id: String
    let assets: [MediaAsset]
    let suggestedBestAssetID: String?
    let qualityScoresByAssetID: [String: QualityScore]

    var assetCount: Int {
        assets.count
    }

    var coverAsset: MediaAsset? {
        assets.first
    }

    var suggestedBestAsset: MediaAsset? {
        guard let suggestedBestAssetID else { return nil }
        return assets.first { $0.localIdentifier == suggestedBestAssetID }
    }

    init(
        assets: [MediaAsset],
        suggestedBestAssetID: String? = nil,
        qualityScoresByAssetID: [String: QualityScore] = [:]
    ) {
        self.assets = assets
        self.id = assets.first?.localIdentifier ?? UUID().uuidString
        self.suggestedBestAssetID = suggestedBestAssetID
        self.qualityScoresByAssetID = qualityScoresByAssetID
    }

    func qualityScore(for asset: MediaAsset) -> QualityScore? {
        qualityScoresByAssetID[asset.localIdentifier]
    }
}

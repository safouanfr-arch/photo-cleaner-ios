import Foundation

@MainActor
final class ScanCoordinator: ObservableObject {
    @Published private(set) var assets: [MediaAsset] = []
    @Published private(set) var screenshots: [MediaAsset] = []
    @Published private(set) var burstGroups: [BurstGroup] = []
    @Published private(set) var similarGroups: [SimilarGroup] = []
    @Published private(set) var keptSimilarAssetIDs: Set<String> = []
    @Published private(set) var isLoading = false
    @Published private(set) var isFindingSimilarities = false
    @Published private(set) var lastScanDate: Date?

    private let photoLibraryService: PhotoLibraryService
    private let similarityService: SimilarityService
    private let qualityScoringService: QualityScoringService
    private var hasLoaded = false
    private var scanGeneration = 0

    init(photoLibraryService: PhotoLibraryService) {
        self.photoLibraryService = photoLibraryService
        self.similarityService = SimilarityService(photoLibraryService: photoLibraryService)
        self.qualityScoringService = QualityScoringService(photoLibraryService: photoLibraryService)
    }

    var photoCount: Int {
        assets.count
    }

    var screenshotCount: Int {
        screenshots.count
    }

    var burstPhotoCount: Int {
        burstGroups.reduce(0) { partialResult, group in
            partialResult + group.assetCount
        }
    }

    var burstGroupCount: Int {
        burstGroups.count
    }

    var similarGroupCount: Int {
        similarGroups.count
    }

    var similarKeepCount: Int {
        similarGroups.reduce(0) { partialResult, group in
            partialResult + group.assets.filter { keptSimilarAssetIDs.contains($0.localIdentifier) }.count
        }
    }

    var similarDeleteCandidateCount: Int {
        similarDeletionCandidates.count
    }

    var similarDeletionCandidates: [MediaAsset] {
        similarGroups.flatMap { group in
            group.assets.filter { !keptSimilarAssetIDs.contains($0.localIdentifier) }
        }
    }

    var similarDeletionCandidateGroupCount: Int {
        similarGroups.filter { group in
            group.assets.contains { !keptSimilarAssetIDs.contains($0.localIdentifier) }
        }.count
    }

    func loadAssetsIfNeeded() async {
        guard !hasLoaded else { return }
        await loadAssets(force: false)
    }

    func refreshAssets() async {
        await loadAssets(force: true)
    }

    func reset() {
        scanGeneration += 1
        assets = []
        screenshots = []
        burstGroups = []
        similarGroups = []
        keptSimilarAssetIDs = []
        isLoading = false
        isFindingSimilarities = false
        lastScanDate = nil
        hasLoaded = false
    }

    func isSimilarAssetMarkedToKeep(_ asset: MediaAsset) -> Bool {
        keptSimilarAssetIDs.contains(asset.localIdentifier)
    }

    func toggleSimilarAssetSelection(for asset: MediaAsset, in group: SimilarGroup) {
        let assetID = asset.localIdentifier

        guard group.assets.contains(where: { $0.localIdentifier == assetID }) else {
            return
        }

        if keptSimilarAssetIDs.contains(assetID) {
            let keptCountInGroup = group.assets.filter { keptSimilarAssetIDs.contains($0.localIdentifier) }.count
            guard keptCountInGroup > 1 else { return }
            keptSimilarAssetIDs.remove(assetID)
        } else {
            keptSimilarAssetIDs.insert(assetID)
        }
    }

    func resetSimilarReviewSelection() {
        keptSimilarAssetIDs = Self.defaultKeptSimilarAssetIDs(for: similarGroups)
    }

    func keepSimilarAsset(_ asset: MediaAsset) {
        guard similarGroups.contains(where: { group in
            group.assets.contains(where: { $0.localIdentifier == asset.localIdentifier })
        }) else {
            return
        }

        keptSimilarAssetIDs.insert(asset.localIdentifier)
    }

    func qualityScoreForSimilarAsset(_ asset: MediaAsset) -> QualityScore? {
        for group in similarGroups {
            if let qualityScore = group.qualityScore(for: asset) {
                return qualityScore
            }
        }

        return nil
    }

    func deleteSimilarDeletionCandidates() async throws -> Int {
        let localIdentifiers = similarDeletionCandidates.map(\.localIdentifier)
        guard !localIdentifiers.isEmpty else {
            return 0
        }

        return try await photoLibraryService.deleteAssets(withLocalIdentifiers: localIdentifiers)
    }

    func refreshAfterDeletion() async {
        await refreshAssets()
    }

    private func loadAssets(force: Bool) async {
        guard !isLoading else { return }

        if hasLoaded && !force {
            return
        }

        scanGeneration += 1
        let currentScanGeneration = scanGeneration

        isLoading = true
        isFindingSimilarities = false
        similarGroups = []
        keptSimilarAssetIDs = []

        let fetchedAssets = await photoLibraryService.fetchAssets()
        let screenshots = Self.extractScreenshots(from: fetchedAssets)
        let burstGroups = Self.makeBurstGroups(from: fetchedAssets)

        assets = fetchedAssets
        self.screenshots = screenshots
        self.burstGroups = burstGroups
        lastScanDate = Date()
        hasLoaded = true

        isLoading = false

        await findSimilarGroups(in: fetchedAssets, scanGeneration: currentScanGeneration)
    }

    private func findSimilarGroups(in assets: [MediaAsset], scanGeneration: Int) async {
        guard !assets.isEmpty else { return }

        isFindingSimilarities = true
        let groups = await similarityService.findSimilarGroups(in: assets)
        let enrichedGroups = await qualityScoringService.enrich(groups: groups)

        guard scanGeneration == self.scanGeneration else { return }

        similarGroups = enrichedGroups
        keptSimilarAssetIDs = Self.defaultKeptSimilarAssetIDs(for: enrichedGroups)
        isFindingSimilarities = false
    }

    private static func extractScreenshots(from assets: [MediaAsset]) -> [MediaAsset] {
        assets.filter { $0.isScreenshot }
    }

    private static func makeBurstGroups(from assets: [MediaAsset]) -> [BurstGroup] {
        var groupedAssets: [String: [MediaAsset]] = [:]

        for asset in assets {
            guard let burstIdentifier = asset.burstIdentifier else { continue }
            groupedAssets[burstIdentifier, default: []].append(asset)
        }

        return groupedAssets
            .compactMap { burstIdentifier, assets in
                guard assets.count > 1 else { return nil }

                let sortedAssets = assets.sorted(by: sortAssetsByDateDescending)
                return BurstGroup(burstIdentifier: burstIdentifier, assets: sortedAssets)
            }
            .sorted(by: sortBurstGroupsByRecency)
    }

    private static func sortBurstGroupsByRecency(_ lhs: BurstGroup, _ rhs: BurstGroup) -> Bool {
        guard let lhsCoverAsset = lhs.coverAsset else { return false }
        guard let rhsCoverAsset = rhs.coverAsset else { return true }
        return sortAssetsByDateDescending(lhsCoverAsset, rhsCoverAsset)
    }

    private static func sortAssetsByDateDescending(_ lhs: MediaAsset, _ rhs: MediaAsset) -> Bool {
        switch (lhs.creationDate, rhs.creationDate) {
        case let (lhsDate?, rhsDate?):
            if lhsDate != rhsDate {
                return lhsDate > rhsDate
            }
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (nil, nil):
            break
        }

        return lhs.localIdentifier > rhs.localIdentifier
    }

    private static func defaultKeptSimilarAssetIDs(for groups: [SimilarGroup]) -> Set<String> {
        Set(groups.compactMap { group in
            group.suggestedBestAssetID ?? group.assets.first?.localIdentifier
        })
    }
}

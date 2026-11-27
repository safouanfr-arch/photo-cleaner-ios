import CoreImage
import Photos
import UIKit
import Vision

actor SimilarityService {
    private let photoLibraryService: PhotoLibraryService
    private let imageManager: PHCachingImageManager
    private let ciContext = CIContext()

    private var featurePrintCache: [String: VNFeaturePrintObservation] = [:]

    private let targetSize = CGSize(width: 224, height: 224)
    private let maxNeighborCount = 20
    private let maxTimeInterval: TimeInterval = 60
    private let similarityThreshold: Float = 8.0
    private let maxDimensionRatio: Double = 1.8
    private let maxAspectRatioDelta: Double = 0.25

    init(photoLibraryService: PhotoLibraryService) {
        self.photoLibraryService = photoLibraryService
        self.imageManager = PHCachingImageManager()
        self.imageManager.allowsCachingHighQualityImages = false
    }

    func findSimilarGroups(in assets: [MediaAsset]) -> [SimilarGroup] {
        guard assets.count > 1 else { return [] }

        featurePrintCache.removeAll(keepingCapacity: true)

        let sortedAssets = assets.sorted(by: Self.sortAssetsByDateDescending)
        let photoKitAssets = photoLibraryService.fetchPhotoKitAssets(for: sortedAssets.map(\.localIdentifier))

        guard !photoKitAssets.isEmpty else { return [] }

        var disjointSet = DisjointSet(count: sortedAssets.count)

        for index in sortedAssets.indices {
            let referenceAsset = sortedAssets[index]
            guard referenceAsset.creationDate != nil else { continue }

            var comparedNeighbors = 0
            var candidateIndex = index + 1

            while candidateIndex < sortedAssets.count && comparedNeighbors < maxNeighborCount {
                let candidateAsset = sortedAssets[candidateIndex]

                guard isWithinTimeWindow(referenceAsset, candidateAsset) else { break }

                if passesMetadataPrefilter(referenceAsset, candidateAsset),
                   let distance = visualDistance(
                    between: referenceAsset,
                    and: candidateAsset,
                    photoKitAssets: photoKitAssets
                   ),
                   distance <= similarityThreshold {
                    disjointSet.union(index, candidateIndex)
                }

                comparedNeighbors += 1
                candidateIndex += 1
            }
        }

        return buildGroups(from: sortedAssets, disjointSet: &disjointSet)
    }

    private func buildGroups(from assets: [MediaAsset], disjointSet: inout DisjointSet) -> [SimilarGroup] {
        var groupedIndexes: [Int: [Int]] = [:]

        for index in assets.indices {
            let rootIndex = disjointSet.find(index)
            groupedIndexes[rootIndex, default: []].append(index)
        }

        return groupedIndexes.values
            .compactMap { indexes in
                guard indexes.count > 1 else { return nil }

                let groupAssets = indexes
                    .map { assets[$0] }
                    .sorted(by: Self.sortAssetsByDateDescending)

                return SimilarGroup(assets: groupAssets)
            }
            .sorted { lhs, rhs in
                guard let lhsAsset = lhs.coverAsset else { return false }
                guard let rhsAsset = rhs.coverAsset else { return true }
                return Self.sortAssetsByDateDescending(lhsAsset, rhsAsset)
            }
    }

    private func isWithinTimeWindow(_ lhs: MediaAsset, _ rhs: MediaAsset) -> Bool {
        guard let lhsDate = lhs.creationDate, let rhsDate = rhs.creationDate else {
            return false
        }

        return abs(lhsDate.timeIntervalSince(rhsDate)) <= maxTimeInterval
    }

    private func passesMetadataPrefilter(_ lhs: MediaAsset, _ rhs: MediaAsset) -> Bool {
        guard lhs.isScreenshot == rhs.isScreenshot else {
            return false
        }

        let minWidth = max(1, min(lhs.pixelWidth, rhs.pixelWidth))
        let minHeight = max(1, min(lhs.pixelHeight, rhs.pixelHeight))

        let widthRatio = Double(max(lhs.pixelWidth, rhs.pixelWidth)) / Double(minWidth)
        let heightRatio = Double(max(lhs.pixelHeight, rhs.pixelHeight)) / Double(minHeight)

        guard widthRatio <= maxDimensionRatio, heightRatio <= maxDimensionRatio else {
            return false
        }

        let lhsAspectRatio = Double(lhs.pixelWidth) / Double(max(lhs.pixelHeight, 1))
        let rhsAspectRatio = Double(rhs.pixelWidth) / Double(max(rhs.pixelHeight, 1))

        return abs(lhsAspectRatio - rhsAspectRatio) <= maxAspectRatioDelta
    }

    private func visualDistance(
        between lhs: MediaAsset,
        and rhs: MediaAsset,
        photoKitAssets: [String: PHAsset]
    ) -> Float? {
        guard
            let lhsFeaturePrint = featurePrint(for: lhs, photoKitAssets: photoKitAssets),
            let rhsFeaturePrint = featurePrint(for: rhs, photoKitAssets: photoKitAssets)
        else {
            return nil
        }

        var distance: Float = 0

        do {
            try lhsFeaturePrint.computeDistance(&distance, to: rhsFeaturePrint)
            return distance
        } catch {
            return nil
        }
    }

    private func featurePrint(
        for asset: MediaAsset,
        photoKitAssets: [String: PHAsset]
    ) -> VNFeaturePrintObservation? {
        if let cachedFeaturePrint = featurePrintCache[asset.localIdentifier] {
            return cachedFeaturePrint
        }

        guard let photoKitAsset = photoKitAssets[asset.localIdentifier] else {
            return nil
        }

        guard
            let image = requestThumbnail(for: photoKitAsset),
            let cgImage = makeCGImage(from: image),
            let featurePrint = generateFeaturePrint(from: cgImage)
        else {
            return nil
        }

        featurePrintCache[asset.localIdentifier] = featurePrint
        return featurePrint
    }

    private func requestThumbnail(for asset: PHAsset) -> UIImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .fastFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        options.isSynchronous = true

        var requestedImage: UIImage?

        imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            requestedImage = image
        }

        return requestedImage
    }

    private func makeCGImage(from image: UIImage) -> CGImage? {
        if let cgImage = image.cgImage {
            return cgImage
        }

        if let ciImage = image.ciImage {
            return ciContext.createCGImage(ciImage, from: ciImage.extent)
        }

        return nil
    }

    private func generateFeaturePrint(from cgImage: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

        do {
            try handler.perform([request])
            return request.results?.first as? VNFeaturePrintObservation
        } catch {
            return nil
        }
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
}

private struct DisjointSet {
    private var parents: [Int]

    init(count: Int) {
        self.parents = Array(0..<count)
    }

    mutating func find(_ index: Int) -> Int {
        if parents[index] == index {
            return index
        }

        parents[index] = find(parents[index])
        return parents[index]
    }

    mutating func union(_ lhs: Int, _ rhs: Int) {
        let lhsRoot = find(lhs)
        let rhsRoot = find(rhs)

        guard lhsRoot != rhsRoot else { return }
        parents[rhsRoot] = lhsRoot
    }
}

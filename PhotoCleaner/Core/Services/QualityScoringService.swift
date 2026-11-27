import CoreImage
import Photos
import UIKit

actor QualityScoringService {
    private let photoLibraryService: PhotoLibraryService
    private let imageManager: PHCachingImageManager
    private let ciContext = CIContext()

    private let targetSize = CGSize(width: 256, height: 256)
    private let resolutionReferenceMegapixels = 12.0

    init(photoLibraryService: PhotoLibraryService) {
        self.photoLibraryService = photoLibraryService
        self.imageManager = PHCachingImageManager()
        self.imageManager.allowsCachingHighQualityImages = false
    }

    func enrich(groups: [SimilarGroup]) -> [SimilarGroup] {
        guard !groups.isEmpty else { return [] }

        let localIdentifiers = Array(
            Set(groups.flatMap { group in
                group.assets.map(\.localIdentifier)
            })
        )
        let photoKitAssets = photoLibraryService.fetchPhotoKitAssets(for: localIdentifiers)

        var scoreCache: [String: QualityScore] = [:]
        var enrichedGroups: [SimilarGroup] = []
        enrichedGroups.reserveCapacity(groups.count)

        for group in groups {
            var qualityScoresByAssetID: [String: QualityScore] = [:]
            qualityScoresByAssetID.reserveCapacity(group.assets.count)

            for asset in group.assets {
                if let cachedScore = scoreCache[asset.localIdentifier] {
                    qualityScoresByAssetID[asset.localIdentifier] = cachedScore
                    continue
                }

                let score = scoreForAsset(asset, photoKitAssets: photoKitAssets)
                scoreCache[asset.localIdentifier] = score
                qualityScoresByAssetID[asset.localIdentifier] = score
            }

            let suggestedBestAssetID = bestAssetID(
                in: group.assets,
                qualityScoresByAssetID: qualityScoresByAssetID
            )

            enrichedGroups.append(
                SimilarGroup(
                    assets: group.assets,
                    suggestedBestAssetID: suggestedBestAssetID,
                    qualityScoresByAssetID: qualityScoresByAssetID
                )
            )
        }

        return enrichedGroups
    }

    private func bestAssetID(
        in assets: [MediaAsset],
        qualityScoresByAssetID: [String: QualityScore]
    ) -> String? {
        assets.max { lhs, rhs in
            compare(lhs, rhs, qualityScoresByAssetID: qualityScoresByAssetID)
        }?.localIdentifier
    }

    private func compare(
        _ lhs: MediaAsset,
        _ rhs: MediaAsset,
        qualityScoresByAssetID: [String: QualityScore]
    ) -> Bool {
        let lhsScore = qualityScoresByAssetID[lhs.localIdentifier] ?? fallbackScore(for: lhs)
        let rhsScore = qualityScoresByAssetID[rhs.localIdentifier] ?? fallbackScore(for: rhs)

        if abs(lhsScore.totalScore - rhsScore.totalScore) > 0.01 {
            return lhsScore.totalScore < rhsScore.totalScore
        }

        if abs(lhsScore.sharpness - rhsScore.sharpness) > 0.01 {
            return lhsScore.sharpness < rhsScore.sharpness
        }

        let lhsPixelCount = lhs.pixelWidth * lhs.pixelHeight
        let rhsPixelCount = rhs.pixelWidth * rhs.pixelHeight
        if lhsPixelCount != rhsPixelCount {
            return lhsPixelCount < rhsPixelCount
        }

        switch (lhs.creationDate, rhs.creationDate) {
        case let (lhsDate?, rhsDate?):
            if lhsDate != rhsDate {
                return lhsDate < rhsDate
            }
        case (nil, _?):
            return true
        case (_?, nil):
            return false
        case (nil, nil):
            break
        }

        return lhs.localIdentifier < rhs.localIdentifier
    }

    private func scoreForAsset(
        _ asset: MediaAsset,
        photoKitAssets: [String: PHAsset]
    ) -> QualityScore {
        guard
            let photoKitAsset = photoKitAssets[asset.localIdentifier],
            let image = requestThumbnail(for: photoKitAsset),
            let cgImage = makeCGImage(from: image),
            let analysis = analyzePixels(in: cgImage)
        else {
            return fallbackScore(for: asset)
        }

        let sharpness = clamp(analysis.rawSharpness * 6.0)
        let exposure = clamp(1.0 - (abs(analysis.averageLuminance - 0.5) / 0.5))
        let resolution = resolutionScore(for: asset)
        let totalScore = clamp((sharpness * 0.55) + (resolution * 0.25) + (exposure * 0.20))
        let isLowQuality = sharpness < 0.18 || exposure < 0.18 || (!asset.isScreenshot && totalScore < 0.35)

        return QualityScore(
            sharpness: sharpness,
            resolution: resolution,
            exposure: exposure,
            totalScore: totalScore,
            isLowQuality: isLowQuality
        )
    }

    private func fallbackScore(for asset: MediaAsset) -> QualityScore {
        let resolution = resolutionScore(for: asset)
        let totalScore = clamp((0.50 * 0.55) + (resolution * 0.25) + (0.50 * 0.20))

        return QualityScore(
            sharpness: 0.50,
            resolution: resolution,
            exposure: 0.50,
            totalScore: totalScore,
            isLowQuality: !asset.isScreenshot && totalScore < 0.35
        )
    }

    private func resolutionScore(for asset: MediaAsset) -> Double {
        let pixelCount = Double(asset.pixelWidth * asset.pixelHeight)
        let megapixels = pixelCount / 1_000_000
        return clamp(megapixels / resolutionReferenceMegapixels)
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

    private func analyzePixels(in cgImage: CGImage) -> PixelAnalysis? {
        let width = cgImage.width
        let height = cgImage.height

        guard width > 1, height > 1 else {
            return nil
        }

        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        let bitmapInfo = CGBitmapInfo.byteOrder32Big
            .union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))

        var rgbaBuffer = [UInt8](repeating: 0, count: height * bytesPerRow)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else {
            return nil
        }

        let didDrawImage = rgbaBuffer.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let baseAddress = rawBuffer.baseAddress else {
                return false
            }

            guard let context = CGContext(
                data: baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo.rawValue
            ) else {
                return false
            }

            context.interpolationQuality = .low
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }

        guard didDrawImage else {
            return nil
        }

        var grayscalePixels = [Double](repeating: 0, count: width * height)
        var luminanceSum = 0.0

        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * bytesPerRow) + (x * bytesPerPixel)
                let red = Double(rgbaBuffer[offset]) / 255.0
                let green = Double(rgbaBuffer[offset + 1]) / 255.0
                let blue = Double(rgbaBuffer[offset + 2]) / 255.0
                let luminance = (0.299 * red) + (0.587 * green) + (0.114 * blue)

                grayscalePixels[(y * width) + x] = luminance
                luminanceSum += luminance
            }
        }

        let averageLuminance = luminanceSum / Double(grayscalePixels.count)

        var gradientSum = 0.0
        var gradientCount = 0

        for y in 0..<(height - 1) {
            for x in 0..<(width - 1) {
                let index = (y * width) + x
                let rightIndex = index + 1
                let bottomIndex = index + width

                gradientSum += abs(grayscalePixels[index] - grayscalePixels[rightIndex])
                gradientSum += abs(grayscalePixels[index] - grayscalePixels[bottomIndex])
                gradientCount += 2
            }
        }

        let rawSharpness = gradientSum / Double(max(gradientCount, 1))

        return PixelAnalysis(
            averageLuminance: averageLuminance,
            rawSharpness: rawSharpness
        )
    }

    private func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}

private struct PixelAnalysis {
    let averageLuminance: Double
    let rawSharpness: Double
}

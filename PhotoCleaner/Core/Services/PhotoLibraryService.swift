import Foundation
import Photos

final class PhotoLibraryService {
    func fetchAssets() async -> [MediaAsset] {
        await Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

            let fetchResult = PHAsset.fetchAssets(with: .image, options: options)
            var assets: [MediaAsset] = []
            assets.reserveCapacity(fetchResult.count)

            fetchResult.enumerateObjects { asset, _, _ in
                assets.append(MediaAsset(asset: asset))
            }

            return assets
        }.value
    }

    func asset(for localIdentifier: String) -> PHAsset? {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil)
        return result.firstObject
    }

    func fetchPhotoKitAssets(for localIdentifiers: [String]) -> [String: PHAsset] {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: localIdentifiers, options: nil)
        var assetsByIdentifier: [String: PHAsset] = [:]
        assetsByIdentifier.reserveCapacity(result.count)

        result.enumerateObjects { asset, _, _ in
            assetsByIdentifier[asset.localIdentifier] = asset
        }

        return assetsByIdentifier
    }

    func deleteAssets(withLocalIdentifiers localIdentifiers: [String]) async throws -> Int {
        guard !localIdentifiers.isEmpty else {
            return 0
        }

        let fetchedAssets = PHAsset.fetchAssets(withLocalIdentifiers: localIdentifiers, options: nil)
        var assetsToDelete: [PHAsset] = []
        assetsToDelete.reserveCapacity(fetchedAssets.count)

        fetchedAssets.enumerateObjects { asset, _, _ in
            assetsToDelete.append(asset)
        }

        guard !assetsToDelete.isEmpty else {
            return 0
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assetsToDelete as NSArray)
            }) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume(returning: ())
                } else {
                    continuation.resume(throwing: PhotoLibraryServiceError.deletionFailed)
                }
            }
        }

        return assetsToDelete.count
    }
}

private enum PhotoLibraryServiceError: LocalizedError {
    case deletionFailed

    var errorDescription: String? {
        switch self {
        case .deletionFailed:
            return "La suppression a echoue."
        }
    }
}

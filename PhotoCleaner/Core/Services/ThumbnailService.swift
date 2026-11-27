import Photos
import UIKit

final class ThumbnailService {
    static let shared = ThumbnailService(photoLibraryService: PhotoLibraryService())

    private let photoLibraryService: PhotoLibraryService
    private let imageManager: PHCachingImageManager

    init(photoLibraryService: PhotoLibraryService) {
        self.photoLibraryService = photoLibraryService
        self.imageManager = PHCachingImageManager()
        self.imageManager.allowsCachingHighQualityImages = false
    }

    @discardableResult
    func requestThumbnail(
        for asset: MediaAsset,
        targetSize: CGSize,
        completion: @escaping (UIImage?) -> Void
    ) -> PHImageRequestID {
        guard let phAsset = photoLibraryService.asset(for: asset.localIdentifier) else {
            completion(nil)
            return PHInvalidImageRequestID
        }

        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false

        return imageManager.requestImage(
            for: phAsset,
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            completion(image)
        }
    }

    func cancelRequest(_ requestID: PHImageRequestID) {
        guard requestID != PHInvalidImageRequestID else { return }
        imageManager.cancelImageRequest(requestID)
    }
}

import Photos
import SwiftUI
import UIKit

struct AssetThumbnailView: View {
    let asset: MediaAsset

    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID

    private let thumbnailService = ThumbnailService.shared
    private let targetSize = CGSize(width: 240, height: 240)

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color(.tertiarySystemFill))

            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipped()
        .task(id: asset.localIdentifier) {
            loadThumbnail()
        }
        .onDisappear {
            thumbnailService.cancelRequest(requestID)
        }
    }

    private func loadThumbnail() {
        image = nil
        thumbnailService.cancelRequest(requestID)

        requestID = thumbnailService.requestThumbnail(for: asset, targetSize: targetSize) { loadedImage in
            Task { @MainActor in
                self.image = loadedImage
            }
        }
    }
}

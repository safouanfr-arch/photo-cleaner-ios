import SwiftUI

struct AssetGridView: View {
    let assets: [MediaAsset]

    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 140), spacing: 2)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(assets) { asset in
                AssetThumbnailView(asset: asset)
            }
        }
    }
}

import SwiftUI

struct SimilarGroupsReviewView: View {
    @ObservedObject var scanCoordinator: ScanCoordinator

    var body: some View {
        Group {
            if scanCoordinator.isFindingSimilarities && scanCoordinator.similarGroups.isEmpty {
                loadingState
            } else if scanCoordinator.similarGroups.isEmpty {
                emptyState
            } else {
                reviewContent
            }
        }
        .navigationTitle("Tri des similaires")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !scanCoordinator.similarGroups.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        DeletionCandidatesView(scanCoordinator: scanCoordinator)
                    } label: {
                        Text("Candidates")
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Reset") {
                        scanCoordinator.resetSimilarReviewSelection()
                    }
                }
            }
        }
    }

    private var loadingState: some View {
        VStack(spacing: 16) {
            ProgressView("Analyse visuelle en cours...")
            Text("Les groupes similaires sont en preparation.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)

            Text("Aucun groupe similaire")
                .font(.headline)

            Text("Le scan MVP n'a pas trouve de photos visuellement assez proches pour creer une revue.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var reviewContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                summaryCard

                LazyVStack(spacing: 16) {
                    ForEach(Array(scanCoordinator.similarGroups.enumerated()), id: \.element.id) { index, group in
                        SimilarGroupReviewCard(
                            title: "Groupe \(index + 1)",
                            group: group,
                            scanCoordinator: scanCoordinator
                        )
                    }
                }
            }
            .padding()
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Selection locale")
                .font(.headline)

            Text("\(scanCoordinator.similarDeleteCandidateCount) candidates a supprimer")
                .font(.title2.weight(.bold))

            Text("\(scanCoordinator.similarKeepCount) photos marquees a garder sur \(scanCoordinator.similarGroupCount) groupes.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Touchez une photo pour basculer entre garder et candidate. Au moins une photo reste gardee par groupe.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            NavigationLink {
                DeletionCandidatesView(scanCoordinator: scanCoordinator)
            } label: {
                HStack {
                    Text("Voir les candidates")
                        .font(.subheadline.weight(.semibold))

                    Spacer()

                    Text("\(scanCoordinator.similarDeleteCandidateCount)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }
}

private struct SimilarGroupReviewCard: View {
    let title: String
    let group: SimilarGroup
    @ObservedObject var scanCoordinator: ScanCoordinator

    private let assetColumns = [
        GridItem(.adaptive(minimum: 96, maximum: 120), spacing: 10)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)

                    Text("\(keepCount) a garder - \(deleteCandidateCount) candidates")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("\(group.assetCount) photos")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let suggestedBestAsset = group.suggestedBestAsset {
                suggestedAssetSection(for: suggestedBestAsset)
            }

            LazyVGrid(columns: assetColumns, spacing: 10) {
                ForEach(orderedAssets) { asset in
                    SimilarSelectionThumbnailView(
                        asset: asset,
                        qualityScore: group.qualityScore(for: asset),
                        isSuggested: asset.localIdentifier == group.suggestedBestAssetID,
                        isKept: scanCoordinator.isSimilarAssetMarkedToKeep(asset)
                    ) {
                        scanCoordinator.toggleSimilarAssetSelection(for: asset, in: group)
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    private var orderedAssets: [MediaAsset] {
        guard
            let suggestedBestAssetID = group.suggestedBestAssetID,
            let suggestedAsset = group.assets.first(where: { $0.localIdentifier == suggestedBestAssetID })
        else {
            return group.assets
        }

        let remainingAssets = group.assets.filter { $0.localIdentifier != suggestedBestAssetID }
        return [suggestedAsset] + remainingAssets
    }

    private var keepCount: Int {
        group.assets.filter { scanCoordinator.isSimilarAssetMarkedToKeep($0) }.count
    }

    private var deleteCandidateCount: Int {
        group.assetCount - keepCount
    }

    private func suggestedAssetSection(for asset: MediaAsset) -> some View {
        let isKept = scanCoordinator.isSimilarAssetMarkedToKeep(asset)
        let qualityScore = group.qualityScore(for: asset)

        return HStack(spacing: 12) {
            AssetThumbnailView(asset: asset)
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.green, lineWidth: 2)
                }

            VStack(alignment: .leading, spacing: 6) {
                Label("Suggestion automatique", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)

                Text(isKept ? "Actuellement marquee a garder" : "Actuellement candidate a supprimer")
                    .font(.subheadline)
                    .foregroundStyle(isKept ? .primary : .secondary)

                if let qualityScore {
                    Text("Score \(qualityScore.totalScore.formatted(.number.precision(.fractionLength(2))))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    if qualityScore.isLowQuality {
                        Label("Qualite faible", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            }

            Spacer()
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(.systemBackground))
        )
    }
}

private struct SimilarSelectionThumbnailView: View {
    let asset: MediaAsset
    let qualityScore: QualityScore?
    let isSuggested: Bool
    let isKept: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                AssetThumbnailView(asset: asset)
                    .frame(height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if isSuggested {
                            Text("Reco")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .foregroundStyle(.white)
                                .background(
                                    Capsule()
                                        .fill(Color.blue.opacity(0.92))
                                )
                                .padding(6)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if qualityScore?.isLowQuality == true {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.yellow)
                                .padding(6)
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(borderColor, lineWidth: 2)
                    }

                Text(isKept ? "A garder" : "Candidate")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isKept ? .green : .secondary)

                if let qualityScore {
                    Text("Score \(qualityScore.totalScore.formatted(.number.precision(.fractionLength(2))))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
    }

    private var borderColor: Color {
        if isKept {
            return .green
        }

        return Color(.quaternaryLabel)
    }
}

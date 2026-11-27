import SwiftUI

struct DeletionCandidatesView: View {
    @ObservedObject var scanCoordinator: ScanCoordinator
    @State private var isShowingDeleteConfirmation = false
    @State private var isDeleting = false
    @State private var feedbackAlert: DeletionFeedbackAlert?

    private let columns = [
        GridItem(.adaptive(minimum: 110, maximum: 140), spacing: 10)
    ]

    var body: some View {
        Group {
            if isDeleting {
                deletingState
            } else if scanCoordinator.similarDeletionCandidates.isEmpty {
                emptyState
            } else {
                content
            }
        }
        .navigationTitle("Candidates")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Confirmer la suppression",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Supprimer \(scanCoordinator.similarDeleteCandidateCount) photos", role: .destructive) {
                Task {
                    await deleteCandidates()
                }
            }

            Button("Annuler", role: .cancel) {
            }
        } message: {
            Text("Cette action supprimera definitivement les photos actuellement candidates depuis votre phototheque.")
        }
        .alert(item: $feedbackAlert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    private var deletingState: some View {
        VStack(spacing: 16) {
            ProgressView("Suppression en cours...")

            Text("Les photos selectionnees sont en cours de suppression, puis la phototheque sera rescanee.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 34))
                .foregroundStyle(.green)

            Text("Aucune candidate")
                .font(.headline)

            Text("Toutes les photos des groupes similaires sont actuellement marquees a garder.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                summaryCard

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(scanCoordinator.similarDeletionCandidates) { asset in
                        DeletionCandidateThumbnailView(
                            asset: asset,
                            qualityScore: scanCoordinator.qualityScoreForSimilarAsset(asset)
                        ) {
                            scanCoordinator.keepSimilarAsset(asset)
                        }
                    }
                }
            }
            .padding()
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Confirmation locale")
                .font(.headline)

            Text("\(scanCoordinator.similarDeleteCandidateCount) photos candidates")
                .font(.title2.weight(.bold))

            Text("\(scanCoordinator.similarDeletionCandidateGroupCount) groupes concernes")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Touchez une photo pour la retirer de la selection locale de suppression.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button(role: .destructive) {
                isShowingDeleteConfirmation = true
            } label: {
                Text("Supprimer \(scanCoordinator.similarDeleteCandidateCount) photos")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(scanCoordinator.similarDeletionCandidates.isEmpty)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }
}

private struct DeletionCandidateThumbnailView: View {
    let asset: MediaAsset
    let qualityScore: QualityScore?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                AssetThumbnailView(asset: asset)
                    .frame(height: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                            .stroke(Color(.quaternaryLabel), lineWidth: 1)
                    }

                Text("Candidate")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let qualityScore {
                    Text("Score \(qualityScore.totalScore.formatted(.number.precision(.fractionLength(2))))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Text("Retirer")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}

private struct DeletionFeedbackAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

private extension DeletionCandidatesView {
    func deleteCandidates() async {
        let candidateCount = scanCoordinator.similarDeleteCandidateCount
        guard candidateCount > 0 else {
            return
        }

        isDeleting = true

        let deletedCount: Int

        do {
            deletedCount = try await scanCoordinator.deleteSimilarDeletionCandidates()
        } catch {
            feedbackAlert = DeletionFeedbackAlert(
                title: "Suppression impossible",
                message: error.localizedDescription
            )
            isDeleting = false
            return
        }

        await scanCoordinator.refreshAfterDeletion()

        feedbackAlert = DeletionFeedbackAlert(
            title: "Suppression terminee",
            message: "\(deletedCount) photos ont ete supprimees."
        )

        isDeleting = false
    }
}

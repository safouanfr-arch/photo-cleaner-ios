import SwiftUI

struct DashboardView: View {
    @ObservedObject var scanCoordinator: ScanCoordinator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                summaryCard

                if let lastScanDate = scanCoordinator.lastScanDate {
                    Text("Dernier chargement: \(lastScanDate.formatted(date: .abbreviated, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if scanCoordinator.isLoading && scanCoordinator.assets.isEmpty {
                    ProgressView("Chargement des photos...")
                        .frame(maxWidth: .infinity, minHeight: 180)
                } else if scanCoordinator.assets.isEmpty {
                    emptyState
                } else {
                    reviewEntrySection
                    statsSection
                }
            }
            .padding()
        }
        .navigationTitle("Phototheque")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task {
                        await scanCoordinator.refreshAssets()
                    }
                } label: {
                    if scanCoordinator.isLoading || scanCoordinator.isFindingSimilarities {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(scanCoordinator.isLoading || scanCoordinator.isFindingSimilarities)
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Dashboard")
                .font(.headline)

            Text("\(scanCoordinator.photoCount) photos detectees")
                .font(.title2.weight(.bold))

            Text("Point d'entree rapide vers le tri des groupes similaires.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)

            Text("Aucune photo trouvee")
                .font(.headline)

            Text("La phototheque est vide ou les photos ne sont pas accessibles localement.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
    }

    private var statsSection: some View {
        LazyVGrid(columns: statsColumns, spacing: 12) {
            StatCardView(
                title: "Photos",
                value: "\(scanCoordinator.photoCount)",
                systemImage: "photo.stack"
            )

            StatCardView(
                title: "Screenshots",
                value: "\(scanCoordinator.screenshotCount)",
                systemImage: "camera.viewfinder"
            )

            StatCardView(
                title: "Rafales",
                value: "\(scanCoordinator.burstGroupCount)",
                systemImage: "square.stack.3d.down.right.fill"
            )

            StatCardView(
                title: "Similaires",
                value: scanCoordinator.isFindingSimilarities ? "..." : "\(scanCoordinator.similarGroupCount)",
                systemImage: "square.grid.2x2"
            )

            StatCardView(
                title: "Candidates",
                value: scanCoordinator.isFindingSimilarities ? "..." : "\(scanCoordinator.similarDeleteCandidateCount)",
                systemImage: "trash.slash"
            )
        }
    }

    private var reviewEntrySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Workflow")
                .font(.headline)

            if scanCoordinator.isFindingSimilarities && scanCoordinator.similarGroups.isEmpty {
                ProgressView("Analyse des groupes similaires...")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(.secondarySystemBackground))
                    )
            } else if scanCoordinator.similarGroups.isEmpty {
                categoryCard(
                    title: "Aucun groupe similaire",
                    subtitle: "Le scan MVP n'a pas encore trouve de groupe a revoir."
                )
            } else {
                NavigationLink {
                    SimilarGroupsReviewView(scanCoordinator: scanCoordinator)
                } label: {
                    workflowCard(
                        title: "Revoir les groupes similaires",
                        subtitle: "\(scanCoordinator.similarGroupCount) groupes a revoir",
                        detail: "\(scanCoordinator.similarDeleteCandidateCount) photos actuellement marquees comme candidates a supprimer."
                    )
                }
                .buttonStyle(.plain)

                NavigationLink {
                    DeletionCandidatesView(scanCoordinator: scanCoordinator)
                } label: {
                    workflowCard(
                        title: "Verifier les candidates",
                        subtitle: "\(scanCoordinator.similarDeleteCandidateCount) photos candidates",
                        detail: "\(scanCoordinator.similarDeletionCandidateGroupCount) groupes concernes avant toute suppression reelle."
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func categoryCard(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            )
    }

    private func workflowCard(title: String, subtitle: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(subtitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    private var statsColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]
    }
}

private struct StatCardView: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: systemImage)
                .font(.headline)
                .foregroundStyle(.blue)

            Text(value)
                .font(.title3.weight(.bold))

            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }
}

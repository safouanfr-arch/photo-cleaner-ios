import Photos
import SwiftUI
import UIKit

struct PermissionView: View {
    let status: PHAuthorizationStatus
    let requestAccess: () async -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 52))
                .foregroundStyle(.blue)

            VStack(spacing: 12) {
                Text("Acces a la phototheque")
                    .font(.title2.weight(.semibold))

                Text(message)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            actionSection

            Spacer()
        }
        .padding(24)
    }

    @ViewBuilder
    private var actionSection: some View {
        switch status {
        case .notDetermined:
            Button {
                Task {
                    await requestAccess()
                }
            } label: {
                Text("Autoriser l'acces")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)

        case .denied, .restricted:
            Button {
                openSettings()
            } label: {
                Text("Ouvrir Reglages")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)

        default:
            ProgressView()
        }
    }

    private var message: String {
        switch status {
        case .notDetermined:
            return "L'app a besoin d'un acces en lecture a votre phototheque pour afficher vos photos localement."
        case .denied:
            return "L'acces a ete refuse. Ouvrez Reglages pour autoriser l'app a lire votre phototheque."
        case .restricted:
            return "L'acces a la phototheque est restreint sur cet appareil."
        default:
            return "Preparation de la phototheque..."
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

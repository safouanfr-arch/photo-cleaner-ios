import Photos
import SwiftUI

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var permissionManager = PhotoLibraryPermissionManager()
    @StateObject private var scanCoordinator: ScanCoordinator

    init() {
        let photoLibraryService = PhotoLibraryService()
        _scanCoordinator = StateObject(
            wrappedValue: ScanCoordinator(photoLibraryService: photoLibraryService)
        )
    }

    var body: some View {
        Group {
            if permissionManager.isAuthorized {
                NavigationStack {
                    DashboardView(scanCoordinator: scanCoordinator)
                }
            } else {
                PermissionView(status: permissionManager.status) {
                    await permissionManager.requestAccess()
                }
            }
        }
        .task {
            await refreshAppState()
        }
        .onChange(of: permissionManager.status) { newStatus in
            if newStatus == .authorized || newStatus == .limited {
                Task {
                    await scanCoordinator.loadAssetsIfNeeded()
                }
            } else {
                scanCoordinator.reset()
            }
        }
        .onChange(of: scenePhase) { newPhase in
            guard newPhase == .active else { return }

            Task {
                await refreshAppState()
            }
        }
    }

    private func refreshAppState() async {
        permissionManager.refreshStatus()

        guard permissionManager.isAuthorized else {
            scanCoordinator.reset()
            return
        }

        await scanCoordinator.loadAssetsIfNeeded()
    }
}

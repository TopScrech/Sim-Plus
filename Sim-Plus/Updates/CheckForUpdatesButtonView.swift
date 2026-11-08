import SwiftUI

struct CheckForUpdatesButtonView: View {
    @Environment(UpdateController.self) private var updates
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Check for updates") {
            if !updates.isSettingsOpen {
                openWindow(id: "main")
                NSApp.activate()
            }
            Task { await updates.checkForUpdates() }
        }
        .disabled(updates.isCheckingForUpdates)
    }
}

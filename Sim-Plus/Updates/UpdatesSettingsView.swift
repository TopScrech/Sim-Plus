import SwiftUI

struct UpdatesSettingsView: View {
    @Environment(UpdateController.self) private var model

    var body: some View {
        @Bindable var model = model

        Form {
            Section("Updates") {
                LabeledContent("Version", value: model.appVersionDescription)

                Toggle("Pre-release updates", isOn: $model.allowsPrereleaseUpdates)

                Toggle("GitHub proxy", isOn: $model.usesGitHubProxy)

                if model.usesGitHubProxy {
                    TextField("GitHub proxy URL", text: $model.gitHubProxyURLString)

                    if model.showsResetGitHubProxyURLButton {
                        Button("Reset", action: model.resetGitHubProxyURL)
                    }
                }

                Button("Check for updates", systemImage: "arrow.trianglehead.2.clockwise.rotate.90") {
                    Task { await model.checkForUpdates() }
                }
                .disabled(model.isCheckingForUpdates)

                Text(model.updateStatusText)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

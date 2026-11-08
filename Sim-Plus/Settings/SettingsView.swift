import KeyboardShortcuts
import ScrechKit

struct SettingsView: View {
    @Environment(UpdateController.self) private var updates

    var body: some View {
        @Bindable var updates = updates

        TabView {
            TogglesFormView()
                .tabItem {
                    Label("Window", systemImage: "macwindow")
                }

            NotificationsFormView()
                .tabItem {
                    Label("Shortcuts", systemImage: "keyboard")
                }

            PickersFormView()
                .tabItem {
                    Label("Screenshots", systemImage: "camera.on.rectangle")
                }

            PathToTerminalTextFieldView()
                .tabItem {
                    Label("Locations", systemImage: "externaldrive")
                }

            UpdatesSettingsView()
                .tabItem {
                    Label("Updates", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                }
        }
        .formStyle(.grouped)
        .frame(width: 550, height: 440)
        .onAppear { updates.isSettingsOpen = true }
        .onDisappear { updates.isSettingsOpen = false }
        .sheet(isPresented: $updates.isSettingsUpdatePromptPresented, onDismiss: discardDismissedUpdate) {
            UpdateSheet()
                .environment(updates)
                .interactiveDismissDisabled(updates.isCheckingForUpdates)
        }
        .alert(updates.statusAlert?.title ?? "", isPresented: $updates.isSettingsStatusAlertPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(updates.statusAlert?.message ?? "")
        }
    }

    private func discardDismissedUpdate() {
        guard !updates.isUpdatePromptPresented, !updates.isCheckingForUpdates else { return }
        Task { await updates.dismissUpdatePrompt() }
    }
}

#Preview {
    SettingsView()
        .environment(Preferences())
        .environment(UpdateController())
}

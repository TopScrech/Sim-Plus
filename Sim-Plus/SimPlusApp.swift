import ScrechKit
import KeyboardShortcuts

@main
struct SimPlusApp: App {
    @AppStorage("CRWantsMenuBarIcon") private var wantsMenuBarIcon = true

    @State var preferences: Preferences
    @State var controller: SimulatorsController
    @State var deepLinks = DeepLinksController()
    @State private var updates = UpdateController()

    init() {
        let preferences = Preferences()
        let controller = SimulatorsController(preferences: preferences)
        _preferences = State(initialValue: preferences)
        _controller = State(initialValue: controller)

        controller.startWatching()
        registerGlobalShortcuts()
    }

    var body: some Scene {
        @Bindable var updates = updates

        Window("Sim-Plus", id: "main") {
            MainView()
                .environment(controller)
                .environment(preferences)
                .environment(UIState.shared)
                .environment(deepLinks)
                .environment(updates)
                .task { updates.startAutomaticChecks() }
                .sheet(isPresented: $updates.isMainUpdatePromptPresented, onDismiss: discardDismissedUpdate) {
                    UpdateSheet()
                        .environment(updates)
                        .interactiveDismissDisabled(updates.isCheckingForUpdates)
                }
                .alert(updates.statusAlert?.title ?? "", isPresented: $updates.isMainStatusAlertPresented) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(updates.statusAlert?.message ?? "")
                }
        }
        .commands {
            SimulatorCommands()
            SidebarCommands()

            CommandGroup(replacing: .appInfo) {
                Button("About Sim-Plus") {
                    let authors = Bundle.main.authors

                    if authors.isNotEmpty {
                        let content = NSViewController()
                        content.title = "Sim-Plus"
                        let view = NSHostingView(rootView: AboutView(authors: authors))
                        view.frame.size = view.fittingSize
                        content.view = view
                        let panel = NSPanel(contentViewController: content)
                        panel.styleMask = [.closable, .titled]
                        panel.orderFront(nil)
                        panel.makeKey()
                    } else {
                        NSApp.orderFrontStandardAboutPanel(nil)
                    }
                }

                CheckForUpdatesButtonView()
                    .environment(updates)
            }
        }

        Settings {
            SettingsView()
                .environment(preferences)
                .environment(updates)
        }

        MenuBarExtra("Sim+", systemImage: "iphone", isInserted: $wantsMenuBarIcon) {
            MenuBarContent()
                .environment(controller)
                .environment(deepLinks)
                .environment(updates)
        }
    }

    private func discardDismissedUpdate() {
        guard !updates.isUpdatePromptPresented, !updates.isCheckingForUpdates else { return }
        Task { await updates.dismissUpdatePrompt() }
    }

    private func registerGlobalShortcuts() {
        KeyboardShortcuts.onKeyUp(for: .resendLastPushNotification, action: QuickActions.resendLastPushNotification)
        KeyboardShortcuts.onKeyUp(for: .restartLastSelectedApp, action: QuickActions.restartLastSelectedApp)
        KeyboardShortcuts.onKeyUp(for: .reopenLastURL, action: QuickActions.reopenLastURL)
    }
}

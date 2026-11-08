import ScrechKit

/// Hosts a LoadingView followed by the main ControlView, or a LoadingFailedView if simctl failed
struct MainView: View {
    @Environment(SimulatorsController.self) var controller
    @Environment(UIState.self) var uiState
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var uiState = uiState

		Group {
			switch controller.loadingStatus {
			case .failed:
				LoadingFailedView(
					title: "Loading failed",
					text: "This usually happens because the command /usr/bin/xcrun can't be found."
				)
			case .invalidCommandLineTool:
				LoadingFailedView(
					title: "Loading failed. You need to use Xcode 11.4+ and install the command line tools.",
					text: "If you already have Xcode 11.4+ installed, go to Xcode's Preferences, choose the Locations tab, then make sure Xcode is selected for Command Line Tools."
				)
			case .success:
				SplitLayoutView()
			default:
				LoadingView()
			}
        }
        .focusedSceneValue(controller)
        .focusedSceneValue(preferences)
        .background {
            WindowLevelView(isFloating: preferences.wantsFloatingWindow)
        }
        .onAppear {
            controller.startWatching()
        }
        .onChange(of: [preferences.showDefaultSimulator,
                       preferences.showBootedDevicesFirst,
                       preferences.shouldShowOnlyActiveDevices]) {
            controller.filterSimulators()
        }
        .frame(minWidth: 800, maxWidth: .infinity, minHeight: 550, maxHeight: .infinity)
        .sheet(item: $uiState.currentSheet, content: sheetView)
        .alert(item: $uiState.currentAlert, content: alert)
    }

    private func sheetView(for sheet: UIState.Sheet) -> some View {
        Group {
			switch sheet {
			case .preferences:
				SettingsView()
			case .createSimulator:
				CreateSimulatorActionSheet(deviceType: controller.deviceTypes.first, runtime: controller.runtimes.first)
			case .deepLinkEditor:
				DeepLinkEditorView()
			case .notificationEditor:
				NotificationEditorView()
			case .confirmDeleteSelected:
				SimulatorActionSheet(
					icon: controller.selectedSimulators[0].image,
					message: "Delete Simulators?",
					informativeText: "Are you sure you want to delete the selected simulators? You will not be able to undo this action.",
					confirmationTitle: "Delete",
					confirm: deleteSelectedSimulators,
					content: EmptyView.init
				)
			}
        }
    }
    /// Deletes all simulators that are currently selected
    func deleteSelectedSimulators() {
        guard controller.selectedSimulatorIDs.isNotEmpty else { return }
        SimCtl.delete(controller.selectedSimulatorIDs)
    }

    private func alert(for _: UIState.Alert) -> Alert {
        let confirmButton = Alert.Button.default(Text("Confirm")) {
            SimCtl.execute(.delete(.unavailable))
        }

        return Alert(title: Text("Are you sure you want to delete all unavailable simulators?"), primaryButton: confirmButton, secondaryButton: .cancel())
    }
}

#Preview {
    let preferences = Preferences()
    MainView()
        .environment(SimulatorsController(preferences: preferences))
        .environment(preferences)
        .environment(DeepLinksController())
        .environment(UIState.shared)
        .environment(UpdateController())
}

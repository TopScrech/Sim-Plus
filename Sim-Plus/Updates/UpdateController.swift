import SwiftUI
import AutoUpdate
import OSLog

@Observable
@MainActor
final class UpdateController {
    static let defaultGitHubProxyURLString = "https://gh-proxy.com"
    private static let logger = Logger(subsystem: "dev.topscrech.Sim-Plus", category: "Updates")

    var isCheckingForUpdates = false
    var updateStatusText: LocalizedStringKey = "Not checked yet"
    var updateChangelogEntries: [UpdateChangelogEntry] = []
    var isUpdatePromptPresented = false
    var isStatusAlertPresented = false
    var statusAlert: UpdateStatusAlert?
    var isSettingsOpen = false

    var isMainUpdatePromptPresented: Bool {
        get { isUpdatePromptPresented && !isSettingsOpen }
        set { if !newValue && !isSettingsOpen { isUpdatePromptPresented = false } }
    }

    var isSettingsUpdatePromptPresented: Bool {
        get { isUpdatePromptPresented && isSettingsOpen }
        set { if !newValue && isSettingsOpen { isUpdatePromptPresented = false } }
    }

    var isMainStatusAlertPresented: Bool {
        get { isStatusAlertPresented && !isSettingsOpen }
        set { if !newValue && !isSettingsOpen { isStatusAlertPresented = false } }
    }

    var isSettingsStatusAlertPresented: Bool {
        get { isStatusAlertPresented && isSettingsOpen }
        set { if !newValue && isSettingsOpen { isStatusAlertPresented = false } }
    }

    var allowsPrereleaseUpdates = UserDefaults.standard.bool(forKey: "allowPrereleaseUpdates") {
        didSet { UserDefaults.standard.set(allowsPrereleaseUpdates, forKey: "allowPrereleaseUpdates") }
    }

    var usesGitHubProxy = UserDefaults.standard.bool(forKey: "useGitHubProxy") {
        didSet { UserDefaults.standard.set(usesGitHubProxy, forKey: "useGitHubProxy") }
    }

    var gitHubProxyURLString = UserDefaults.standard.string(forKey: "gitHubProxyURL") ?? UpdateController.defaultGitHubProxyURLString {
        didSet { UserDefaults.standard.set(gitHubProxyURLString, forKey: "gitHubProxyURL") }
    }

    private var appUpdater = AppUpdater(owner: "TopScrech", repository: "Sim-Plus")
    private let installer = PreparedUpdateInstaller()
    private var preparedUpdate: PreparedUpdate?
    @ObservationIgnored private var automaticCheckTask: Task<Void, Never>?

    var updatePromptTitle: LocalizedStringKey {
        "Update \(preparedUpdate?.release.tagName ?? "") available"
    }

    var appVersionDescription: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var showsResetGitHubProxyURLButton: Bool {
        gitHubProxyURLString != Self.defaultGitHubProxyURLString
    }

    private var gitHubProxyURL: URL? {
        guard usesGitHubProxy,
              let components = URLComponents(string: gitHubProxyURLString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = components.scheme,
              ["https", "http"].contains(scheme.lowercased()),
              let host = components.host, !host.isEmpty else { return nil }
        return components.url
    }

    func resetGitHubProxyURL() {
        gitHubProxyURLString = Self.defaultGitHubProxyURLString
    }

    func startAutomaticChecks() {
        guard automaticCheckTask == nil else { return }
        automaticCheckTask = Task { [weak self] in
            while !Task.isCancelled {
                guard self != nil else { return }
                await self?.checkAutomaticallyIfIdle()
                do {
                    try await Task.sleep(for: .seconds(24 * 60 * 60))
                } catch {
                    return
                }
            }
        }
    }

    private func checkAutomaticallyIfIdle() async {
        guard !isCheckingForUpdates, preparedUpdate == nil else { return }
        await checkForUpdates(isAutomatic: true)
    }

    deinit {
        automaticCheckTask?.cancel()
    }

    func checkForUpdates(isAutomatic: Bool = false) async {
        guard !isCheckingForUpdates else { return }
        if preparedUpdate != nil {
            isUpdatePromptPresented = true
            return
        }

        isCheckingForUpdates = true
        updateStatusText = "Checking for updates"
        defer { isCheckingForUpdates = false }

        appUpdater = AppUpdater(
            owner: "TopScrech",
            repository: "Sim-Plus",
            allowPrereleases: allowsPrereleaseUpdates,
            gitHubProxyURL: gitHubProxyURL,
            codeSigningValidation: Self.updateCodeSigningValidation()
        )

        do {
            switch try await appUpdater.prepareUpdateIfAvailable() {
            case .upToDate:
                updateStatusText = "The latest version is already installed"
                if !isAutomatic {
                    presentStatus(title: "You’re up to date", message: updateStatusText)
                }
            case .prepared(let update):
                guard !Task.isCancelled else {
                    await appUpdater.discardPreparedUpdate(update)
                    return
                }
                preparedUpdate = update
                updateChangelogEntries = await loadUpdateChangelogEntries(for: update.release)
                updateStatusText = "Update available: \(update.release.tagName)"
                isUpdatePromptPresented = true
            }
        } catch {
            updateStatusText = "Update failed"
            Self.logger.error("Update check failed: \(error)")
            if !isAutomatic {
                presentStatus(title: "Update failed", message: "\(error.localizedDescription)")
            }
        }
    }

    func dismissUpdatePrompt() async {
        isUpdatePromptPresented = false
        guard let update = preparedUpdate else { return }
        preparedUpdate = nil
        updateChangelogEntries = []
        await appUpdater.discardPreparedUpdate(update)
        updateStatusText = "Update postponed"
    }

    func installPreparedUpdate() async {
        guard !isCheckingForUpdates, let update = preparedUpdate else { return }
        isCheckingForUpdates = true
        updateStatusText = "Installing \(update.release.tagName)"
        isUpdatePromptPresented = false
        defer { isCheckingForUpdates = false }

        do {
            let installedAppURL = try installer.install(update)
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/open")
            process.arguments = ["-n", installedAppURL.path(percentEncoded: false)]
            try process.run()
            Darwin.exit(EXIT_SUCCESS)
        } catch {
            await appUpdater.discardPreparedUpdate(update)
            preparedUpdate = nil
            updateChangelogEntries = []
            updateStatusText = "Update failed"
            Self.logger.error("Update install failed: \(error)")
            presentStatus(title: "Update failed", message: "\(error.localizedDescription)")
        }
    }

    private func presentStatus(title: LocalizedStringKey, message: LocalizedStringKey) {
        statusAlert = UpdateStatusAlert(title: title, message: message)
        isStatusAlertPresented = true
    }

    private func loadUpdateChangelogEntries(for targetRelease: Release) async -> [UpdateChangelogEntry] {
        guard let currentVersion = try? SemanticVersion(parsing: appVersionDescription),
              let targetVersion = targetRelease.semanticVersion else {
            return [changelogEntry(for: targetRelease)]
        }

        do {
            let releases = try await GitHubReleaseProvider(session: .shared, proxyURL: gitHubProxyURL)
                .releases(owner: "TopScrech", repository: "Sim-Plus")
            let entries = releases
                .compactMap { release -> (Release, SemanticVersion)? in
                    guard let version = release.semanticVersion else { return nil }
                    return (release, version)
                }
                .filter { release, version in
                    version > currentVersion && version <= targetVersion && (allowsPrereleaseUpdates || !release.isPrerelease)
                }
                .sorted { $0.1 > $1.1 }
                .map { changelogEntry(for: $0.0) }
            return entries.isEmpty ? [changelogEntry(for: targetRelease)] : entries
        } catch {
            Self.logger.error("Failed to fetch intermediate changelogs: \(error)")
            return [changelogEntry(for: targetRelease)]
        }
    }

    private func changelogEntry(for release: Release) -> UpdateChangelogEntry {
        let notes = release.body.trimmingCharacters(in: .whitespacesAndNewlines)
        return UpdateChangelogEntry(
            tagName: release.tagName,
            isPrerelease: release.isPrerelease,
            notes: notes.isEmpty ? "No release notes" : "\(notes)"
        )
    }

    private static func updateCodeSigningValidation() -> AppUpdater.CodeSigningValidation {
        // Local development signatures cannot match a Developer ID release
        guard let authority = currentCodeSigningAuthority() else { return .required }
        return authority.hasPrefix("Developer ID Application:") ? .required : .skipped
    }

    private static func currentCodeSigningAuthority() -> String? {
        let process = Process()
        let standardError = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/codesign")
        process.arguments = ["-dvvv", Bundle.main.bundleURL.path(percentEncoded: false)]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = standardError
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = standardError.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let details = String(decoding: data, as: UTF8.self)
        guard let line = details.split(separator: "\n").first(where: { $0.hasPrefix("Authority=") }) else { return nil }
        return String(line.dropFirst("Authority=".count))
    }
}

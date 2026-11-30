import AppKit
import NautaConnectCore
import ServiceManagement

/// Credentials + language + launch-at-login. Programmatic AppKit, no nibs.
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let usernameField = NSTextField()
    private let passwordField = NSSecureTextField()
    private let languagePopup = NSPopUpButton()
    private let launchAtLoginCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let showElapsedCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let forgetCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let store = SessionStore.shared
    var onSave: (() -> Void)?

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 310),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.center()
        self.init(window: window)
        window.delegate = self
        buildUI()
        loadValues()
    }

    private func buildUI() {
        guard let window else { return }
        window.title = L10n.t(.settingsTitle)

        let usernameLabel = label(L10n.t(.usernameLabel))
        let passwordLabel = label(L10n.t(.passwordLabel))
        let languageLabel = label(L10n.t(.languageLabel))

        usernameField.setAccessibilityLabel(L10n.t(.usernameLabel))
        passwordField.setAccessibilityLabel(L10n.t(.passwordLabel))
        languagePopup.setAccessibilityLabel(L10n.t(.languageLabel))
        showElapsedCheckbox.title = L10n.t(.showElapsed)
        forgetCheckbox.title = L10n.t(.forgetPassword)
        usernameField.placeholderString = L10n.t(.usernamePlaceholder)
        languagePopup.addItems(withTitles: Language.allCases.map(\.displayName))

        launchAtLoginCheckbox.title = L10n.t(.launchAtLogin)
        // SMAppService needs macOS 13+; hide the option on older systems.
        if #unavailable(macOS 13.0) {
            launchAtLoginCheckbox.isHidden = true
        }

        let saveButton = NSButton(title: L10n.t(.save), target: self, action: #selector(save))
        saveButton.bezelStyle = .rounded
        saveButton.keyEquivalent = "\r"

        let cliButton = NSButton(title: L10n.t(.enableCLI), target: self, action: #selector(enableCLI))
        cliButton.bezelStyle = .rounded

        let grid = NSGridView(views: [
            [usernameLabel, usernameField],
            [passwordLabel, passwordField],
            [NSGridCell.emptyContentView, forgetCheckbox],
            [languageLabel, languagePopup],
            [NSGridCell.emptyContentView, showElapsedCheckbox],
            [NSGridCell.emptyContentView, launchAtLoginCheckbox],
            [NSGridCell.emptyContentView, cliButton],
            [NSGridCell.emptyContentView, saveButton],
        ])
        grid.rowSpacing = 10
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.translatesAutoresizingMaskIntoConstraints = false

        let content = window.contentView!
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            grid.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20),
            usernameField.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),
        ])
    }

    private func label(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.alignment = .right
        return field
    }

    private func loadValues() {
        usernameField.stringValue = store.username
        if !store.username.isEmpty,
           KeychainHelper.loadPassword(account: store.username) != nil {
            passwordField.placeholderString = L10n.t(.passwordStored)
        } else {
            forgetCheckbox.isEnabled = false
        }
        showElapsedCheckbox.state = store.showElapsed ? .on : .off
        languagePopup.selectItem(at: Language.allCases.firstIndex(of: store.language) ?? 0)
        if #available(macOS 13.0, *) {
            let status = SMAppService.mainApp.status
            launchAtLoginCheckbox.state = (status == .enabled || status == .requiresApproval) ? .on : .off
        }
    }

    @objc private func save() {
        let username = usernameField.stringValue.trimmingCharacters(in: .whitespaces)
        let password = passwordField.stringValue
        guard !password.contains("\n"), !password.contains("\r") else {
            showError(.invalidPassword)
            return
        }
        if forgetCheckbox.state == .on {
            guard KeychainHelper.deletePassword(account: store.username) else {
                showError(.keychainError)
                return
            }
        }
        if !password.isEmpty {
            guard !username.isEmpty else {
                window?.makeFirstResponder(usernameField)
                return
            }
            guard KeychainHelper.savePassword(password, account: username) else {
                showError(.keychainError)
                return
            }
        }

        store.username = username
        store.showElapsed = showElapsedCheckbox.state == .on
        let language = Language.allCases[languagePopup.indexOfSelectedItem]
        store.language = language
        L10n.language = language
        onSave?()

        if #available(macOS 13.0, *) {
            do {
                let status = SMAppService.mainApp.status
                let enabled = status == .enabled || status == .requiresApproval
                if launchAtLoginCheckbox.state == .on && !enabled {
                    try SMAppService.mainApp.register()
                } else if launchAtLoginCheckbox.state == .off && enabled {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                showError(.launchError)
                return
            }
        }

        // Language may have changed; rebuild the window next time it opens.
        close()
    }

    @objc private func enableCLI() {
        guard let window else { return }
        let files = FileManager.default
        let configuration = (ProcessInfo.processInfo.environment["ZDOTDIR"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
            ?? files.homeDirectoryForCurrentUser).appendingPathComponent(".zshrc")
        let prompt = NSAlert()
        prompt.messageText = L10n.t(.enableCLI)
        prompt.informativeText = L10n.t(.shellAliasPrompt) + "\n\n" + configuration.path
        prompt.addButton(withTitle: L10n.t(.enableCLI))
        prompt.addButton(withTitle: L10n.t(.cancel))
        prompt.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            do {
                try ShellAlias.install(executable: CLIClient.bundledExecutable, configuration: configuration)
                let result = NSAlert()
                result.messageText = L10n.t(.shellAliasReady)
                result.beginSheetModal(for: window)
            } catch ShellAlias.InstallError.existingAlias {
                showError(.shellAliasConflict)
            } catch ShellAlias.InstallError.cliMissing {
                showError(.cliUnavailable)
            } catch {
                showError(.shellAliasFailed)
            }
        }
    }

    private func showError(_ key: L10n.Key) {
        guard let window else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.t(key)
        alert.beginSheetModal(for: window)
    }

    func windowWillClose(_ notification: Notification) {
        passwordField.stringValue = ""
    }
}

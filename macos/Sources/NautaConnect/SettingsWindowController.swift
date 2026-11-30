import AppKit
import NautaConnectCore
import ServiceManagement

/// Native preferences for the account, menu bar appearance, and app behavior.
final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSTabViewDelegate {
    private let usernameField = NSTextField()
    private let passwordField = NSSecureTextField()
    private let languagePopup = NSPopUpButton()
    private let retryField = NSTextField()
    private let iconPopup = NSPopUpButton()
    private var tabs = NSTabView()
    private weak var applyButton: NSButton?
    private weak var installAliasesButton: NSButton?
    private var terminalExamples: [ShellAlias.Command: NSStackView] = [:]
    private var aliasButtons: [ShellAlias.Command: NSButton] = [:]
    private let icons = MenuBarIcon.allCases.filter(\.isAvailable)
    private let launchAtLoginCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let showElapsedCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let forgetCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let store = SessionStore.shared
    var onSave: (() -> Void)?

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 350),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.center()
        self.init(window: window)
        window.delegate = self
        usernameField.widthAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true
        retryField.widthAnchor.constraint(greaterThanOrEqualToConstant: 96).isActive = true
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
        retryField.setAccessibilityLabel(L10n.t(.retryCount))
        showElapsedCheckbox.title = L10n.t(.showElapsed)
        forgetCheckbox.title = L10n.t(.forgetPassword)
        usernameField.placeholderString = L10n.t(.usernamePlaceholder)
        languagePopup.addItems(withTitles: Language.allCases.map(\.displayName))

        launchAtLoginCheckbox.title = L10n.t(.launchAtLogin)

        let saveButton = NSButton(title: L10n.t(.save), target: self, action: #selector(save))
        saveButton.bezelStyle = .rounded
        saveButton.keyEquivalent = "\r"
        applyButton = saveButton

        iconPopup.setAccessibilityLabel(L10n.t(.menuBarIcon))
        for icon in icons {
            iconPopup.addItem(withTitle: icon.label)
            iconPopup.lastItem?.image = icon.image()
        }

        addTab(.accountTab, rows: [
            [usernameLabel, usernameField],
            [passwordLabel, passwordField],
            [NSGridCell.emptyContentView, forgetCheckbox],
        ])
        addTab(.appearanceTab, rows: [
            [label(L10n.t(.menuBarIcon)), iconPopup],
            [NSGridCell.emptyContentView, showElapsedCheckbox],
        ])
        var general: [[NSView]] = [
            [languageLabel, languagePopup],
            [label(L10n.t(.retryCount)), retryField],
        ]
        if #available(macOS 13.0, *) {
            general.append([NSGridCell.emptyContentView, launchAtLoginCheckbox])
        }
        addTab(.generalTab, rows: general)
        addTerminalTab()
        addAboutTab()
        tabs.delegate = self

        guard let content = window.contentView else { return }
        tabs.translatesAutoresizingMaskIntoConstraints = false
        saveButton.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(tabs)
        content.addSubview(saveButton)
        NSLayoutConstraint.activate([
            tabs.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            tabs.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            tabs.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            tabs.bottomAnchor.constraint(equalTo: saveButton.topAnchor, constant: -12),
            saveButton.trailingAnchor.constraint(equalTo: tabs.trailingAnchor),
            saveButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),
        ])
    }

    private func addTab(_ key: L10n.Key, rows: [[NSView]]) {
        let tab = NSTabViewItem(identifier: key.rawValue)
        tab.label = L10n.t(key)
        let page = NSView()
        tab.view = page

        let grid = NSGridView(views: rows)
        grid.rowSpacing = 10
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: page.topAnchor, constant: 20),
            grid.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 18),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: page.trailingAnchor, constant: -18),
            grid.bottomAnchor.constraint(lessThanOrEqualTo: page.bottomAnchor, constant: -12),
        ])
        tabs.addTabViewItem(tab)
    }

    func selectAbout() {
        tabs.selectTabViewItem(withIdentifier: L10n.Key.aboutTab.rawValue)
    }

    func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        let identifier = tabViewItem?.identifier as? String
        applyButton?.isHidden = [L10n.Key.aboutTab.rawValue, L10n.Key.terminalTab.rawValue].contains(identifier ?? "")
    }

    private func addTerminalTab() {
        let tab = NSTabViewItem(identifier: L10n.Key.terminalTab.rawValue)
        tab.label = L10n.t(.terminalTab)
        let page = NSView()
        tab.view = page

        let intro = NSTextField(wrappingLabelWithString: L10n.t(.terminalIntro))
        let names = NSStackView()
        names.orientation = .horizontal
        names.spacing = 18
        let selected = selectedAliases
        aliasButtons.removeAll()
        for command in ShellAlias.Command.allCases {
            let button = NSButton(checkboxWithTitle: command.rawValue, target: self, action: #selector(updateTerminalExamples))
            button.state = selected.contains(command) || (selected.isEmpty && command == .nauta) ? .on : .off
            aliasButtons[command] = button
            names.addArrangedSubview(button)
        }

        let examples = NSStackView()
        examples.orientation = .horizontal
        examples.alignment = .top
        examples.spacing = 24
        terminalExamples.removeAll()
        let operations = ["--help", "up", "login", "connect", "status", "down", "logout"]
        for command in ShellAlias.Command.allCases {
            let commands = operations.map { "\(command.rawValue) \($0)" } + ["..."]
            let rows = commands.map { command in
                let row = NSTextField(labelWithString: command)
                row.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
                row.isSelectable = true
                return row
            }
            let column = NSStackView(views: rows)
            column.orientation = .vertical
            column.alignment = .leading
            column.spacing = 2
            terminalExamples[command] = column
            examples.addArrangedSubview(column)
        }
        let install = NSButton(title: L10n.t(.enableCLI), target: self, action: #selector(enableCLI))
        install.bezelStyle = .rounded
        installAliasesButton = install

        let stack = NSStackView(views: [intro, names, examples, install])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: page.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: page.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: page.bottomAnchor, constant: -12),
            intro.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        updateTerminalExamples()
        tabs.addTabViewItem(tab)
    }

    private var selectedAliases: [ShellAlias.Command] {
        ShellAlias.Command.allCases.filter { aliasButtons[$0]?.state == .on }
    }

    @objc private func updateTerminalExamples() {
        let selected = selectedAliases
        installAliasesButton?.isEnabled = !selected.isEmpty
        for (command, column) in terminalExamples {
            column.isHidden = !selected.contains(command)
        }
    }

    private func addAboutTab() {
        let tab = NSTabViewItem(identifier: L10n.Key.aboutTab.rawValue)
        tab.label = L10n.t(.aboutTab)
        let page = NSView()
        tab.view = page

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        let name = NSTextField(labelWithString: "NautaConnect")
        name.font = .systemFont(ofSize: NSFont.systemFontSize + 4, weight: .semibold)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        let versionName = version == "—" ? version : "v" + version
        let versionLabel = NSTextField(labelWithString: String(format: L10n.t(.aboutVersion), versionName, build))
        let license = NSTextField(labelWithString: L10n.t(.aboutLicense))
        license.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [icon, name, versionLabel, license])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(stack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 48),
            icon.heightAnchor.constraint(equalTo: icon.widthAnchor),
            stack.centerXAnchor.constraint(equalTo: page.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: page.centerYAnchor),
        ])
        tabs.addTabViewItem(tab)
    }

    private func label(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.alignment = .right
        return field
    }

    private func loadValues() {
        usernameField.stringValue = store.username
        retryField.stringValue = String(store.connectionRetries)
        passwordField.stringValue = ""
        let hasPassword = !store.username.isEmpty && KeychainHelper.loadPassword(account: store.username) != nil
        passwordField.placeholderString = hasPassword ? L10n.t(.passwordStored) : nil
        forgetCheckbox.isEnabled = hasPassword
        forgetCheckbox.state = .off
        showElapsedCheckbox.state = store.showElapsed ? .on : .off
        iconPopup.selectItem(at: icons.firstIndex { $0.rawValue == store.menuBarIcon } ?? 0)
        languagePopup.selectItem(at: Language.allCases.firstIndex(of: store.language) ?? 0)
        if #available(macOS 13.0, *) {
            let status = SMAppService.mainApp.status
            launchAtLoginCheckbox.state = (status == .enabled || status == .requiresApproval) ? .on : .off
        }
    }

    @objc private func save() {
        guard window?.makeFirstResponder(nil) == true else { return }
        guard let retries = Int(retryField.stringValue.trimmingCharacters(in: .whitespaces)),
              (0...999999).contains(retries) else {
            tabs.selectTabViewItem(withIdentifier: L10n.Key.generalTab.rawValue)
            showError(.retryRange)
            return
        }
        let username = usernameField.stringValue.trimmingCharacters(in: .whitespaces)
        let password = passwordField.stringValue
        guard !password.contains("\n"), !password.contains("\r") else {
            showError(.invalidPassword)
            return
        }
        if !password.isEmpty && username.isEmpty {
            tabs.selectTabViewItem(withIdentifier: L10n.Key.accountTab.rawValue)
            window?.makeFirstResponder(usernameField)
            return
        }
        if forgetCheckbox.state == .on {
            guard KeychainHelper.deletePassword(account: store.username) else {
                showError(.keychainError)
                return
            }
        }
        if !password.isEmpty {
            guard KeychainHelper.savePassword(password, account: username) else {
                showError(.keychainError)
                return
            }
        }

        store.username = username
        store.connectionRetries = retries
        store.showElapsed = showElapsedCheckbox.state == .on
        store.menuBarIcon = icons[iconPopup.indexOfSelectedItem].rawValue
        let language = Language.allCases[languagePopup.indexOfSelectedItem]
        store.language = language

        var launchError = false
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
                launchError = true
            }
        }

        if L10n.language != language {
            L10n.language = language
            rebuildLocalizedUI()
        }
        loadValues()
        onSave?()
        if launchError { showError(.launchError) }
    }

    private func rebuildLocalizedUI() {
        guard let window, let content = window.contentView else { return }
        let selected = tabs.selectedTabViewItem.map { tabs.indexOfTabViewItem($0) } ?? 0
        for control in [usernameField, passwordField, languagePopup, iconPopup, retryField, launchAtLoginCheckbox,
                        showElapsedCheckbox, forgetCheckbox] as [NSView] {
            control.removeFromSuperview()
        }
        languagePopup.removeAllItems()
        iconPopup.removeAllItems()
        tabs = NSTabView()
        window.contentView = NSView(frame: content.bounds)
        buildUI()
        tabs.selectTabViewItem(at: selected)
    }

    @objc private func enableCLI() {
        guard let window else { return }
        let aliases = selectedAliases
        guard !aliases.isEmpty else { return }
        let files = FileManager.default
        let configuration = (ProcessInfo.processInfo.environment["ZDOTDIR"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
            ?? files.homeDirectoryForCurrentUser).appendingPathComponent(".zshrc")
        let prompt = NSAlert()
        prompt.messageText = L10n.t(.enableCLI)
        prompt.informativeText = L10n.t(.shellAliasPrompt) + "\n\n" + aliases.map(\.rawValue).joined(separator: ", ") + "\n" + configuration.path
        prompt.addButton(withTitle: L10n.t(.enableCLI))
        prompt.addButton(withTitle: L10n.t(.cancel))
        prompt.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            do {
                try ShellAlias.install(commands: aliases, executable: CLIClient.bundledExecutable, configuration: configuration)
                let result = NSAlert()
                result.messageText = L10n.t(.shellAliasReady)
                result.beginSheetModal(for: window)
            } catch ShellAlias.InstallError.existingAlias(let command) {
                showMessage(String(format: L10n.t(.shellAliasConflict), command.rawValue))
            } catch ShellAlias.InstallError.cliMissing {
                showError(.cliUnavailable)
            } catch {
                showError(.shellAliasFailed)
            }
        }
    }

    private func showError(_ key: L10n.Key) {
        showMessage(L10n.t(key))
    }

    private func showMessage(_ message: String) {
        guard let window else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.beginSheetModal(for: window)
    }

    func windowWillClose(_ notification: Notification) {
        passwordField.stringValue = ""
    }
}

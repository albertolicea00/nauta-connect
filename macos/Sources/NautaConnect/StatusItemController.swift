import AppKit
import NautaConnectCore

/// Presents the shared CLI session as a native status menu.
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let client = CLIClient()
    private let store = SessionStore.shared
    private var settingsController: SettingsWindowController?
    private var status: CLIStatus?
    private var sampledAt = Date()
    private var refreshing = false
    private var working = false
    private var loginTask: Task<Void, Never>?
    private var loginProgress: CLILoginProgress?
    private weak var menuStatus: NSMenuItem?
    private var unavailable = false
    private var lastRefresh = Date.distantPast
    private var timer: Timer?

    override init() {
        super.init()
        updateIcon()
        statusItem.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.updateButton()
            self?.refreshIfNeeded()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        updateButton()
        refreshIfNeeded()

        // The status button can come back blank after sleep or a display change.
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(restoreButton), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(restoreButton), name: NSWorkspace.screensDidWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(restoreButton),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func restoreButton() {
        statusItem.isVisible = true
        updateIcon()
        updateButton()
        lastRefresh = .distantPast
        refreshIfNeeded()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let headline = disabled(statusLine)
        menu.addItem(headline)
        menuStatus = headline
        if let status, status.status != .inactive {
            if let user = status.username { menu.addItem(disabled(user)) }
            if let elapsed = formattedElapsed {
                menu.addItem(disabled("\(L10n.t(.sessionTime)): \(elapsed)"))
            }
            menu.addItem(disabled("\(L10n.t(.timeLeft)): \(status.remaining ?? "—")"))
            menu.addItem(item(.refreshTimeLeft, #selector(refreshAction)))
        }
        menu.addItem(.separator())
        if let loginTask {
            if !loginTask.isCancelled { menu.addItem(item(.cancelRetry, #selector(cancelConnection))) }
        } else if working || refreshing {
            menu.addItem(disabled(L10n.t(.statusWorking)))
        } else if unavailable {
            menu.addItem(item(.refreshTimeLeft, #selector(refreshAction)))
        } else if store.session != nil || (status != nil && status?.status != .inactive) {
            menu.addItem(item(.disconnect, #selector(disconnectAction)))
        } else {
            menu.addItem(item(.connect, #selector(connectAction)))
            menu.addItem(item(.importSession, #selector(importBrowserSession)))
        }
        menu.addItem(.separator())
        menu.addItem(item(.settings, #selector(openSettings), key: ","))
        menu.addItem(item(.aboutMenu, #selector(openAbout)))
        menu.addItem(item(.quit, #selector(quit), key: "q"))
        refreshIfNeeded()
    }

    private var statusLine: String {
        if loginTask?.isCancelled == true { return L10n.t(.cancelingRetry) }
        if let progress = loginProgress {
            if let next = progress.nextAttempt {
                let seconds = max(0, Int(ceil(next.timeIntervalSinceNow)))
                return String(format: L10n.t(.retryCountdown), progress.attempt, progress.total, seconds)
            }
            return progress.message
        }
        if working || (status == nil && refreshing) { return L10n.t(.statusWorking) }
        if unavailable { return L10n.t(.cliUnavailable) }
        switch status?.status {
        case .active: return L10n.t(.statusConnected)
        case .exhausted: return L10n.t(.statusExhausted)
        case .unknown: return L10n.t(.statusUnknown)
        default: return L10n.t(store.session == nil ? .statusDisconnected : .legacySession)
        }
    }

    private func item(_ key: L10n.Key, _ action: Selector, key shortcut: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: L10n.t(key), action: action, keyEquivalent: shortcut)
        item.target = self
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    @objc private func connectAction() {
        guard !working, !refreshing else { return }
        let username = store.username
        guard !username.isEmpty,
              let password = KeychainHelper.loadPassword(account: username), !password.isEmpty else {
            openSettings()
            return
        }
        let retries = store.connectionRetries
        loginTask = perform {
            try await self.client.login(username: username, password: password, language: L10n.language,
                                        retries: retries) { [weak self] progress in
                self?.loginProgress = progress
                self?.updateButton()
            }
        }
    }

    @objc private func cancelConnection() {
        loginTask?.cancel()
        updateButton()
    }

    @objc private func importBrowserSession() {
        guard !working, !refreshing, status?.status == .inactive, store.session == nil else { return }
        let alert = NSAlert()
        alert.messageText = L10n.t(.importSession)
        alert.informativeText = L10n.t(.importInstructions)
        alert.addButton(withTitle: L10n.t(.importAction))
        alert.addButton(withTitle: L10n.t(.cancel))

        let username = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        username.stringValue = store.username
        username.placeholderString = L10n.t(.usernamePlaceholder)
        username.setAccessibilityLabel(L10n.t(.usernameLabel))
        alert.accessoryView = username
        alert.window.initialFirstResponder = username
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let source = NSPasteboard.general.string(forType: .string), !source.isEmpty else {
            showError(L10n.t(.importMissingSource))
            return
        }
        let account = username.stringValue
        perform {
            try await self.client.adopt(pageSource: source, username: account, language: L10n.language)
        }
    }

    @objc private func disconnectAction() {
        guard !working, !refreshing else { return }
        perform {
            if self.status?.status == .inactive, let legacy = self.store.session {
                try await PortalClient().logout(legacy)
                self.store.session = nil
            } else {
                try await self.client.logout(language: L10n.language)
            }
        }
    }

    @discardableResult
    private func perform(_ operation: @escaping () async throws -> Void) -> Task<Void, Never> {
        working = true
        updateButton()
        return Task { @MainActor in
            defer {
                loginTask = nil
                loginProgress = nil
                working = false
                refresh()
            }
            do {
                try await operation()
            } catch is CancellationError {
                return
            } catch {
                showError(error.localizedDescription)
            }
        }
    }

    @objc private func refreshAction() { refresh() }

    private func refreshIfNeeded() {
        if Date().timeIntervalSince(lastRefresh) >= 15 { refresh() }
    }

    private func refresh() {
        guard !refreshing, !working else { return }
        refreshing = true
        lastRefresh = Date()
        Task { @MainActor in
            do {
                status = try await client.status(language: L10n.language)
                sampledAt = Date()
                unavailable = false
            } catch {
                unavailable = true
            }
            refreshing = false
            updateButton()
        }
    }

    @objc private func openSettings() {
        if let existing = settingsController, existing.window?.isVisible == true {
            existing.window?.makeKeyAndOrderFront(nil)
        } else {
            let controller = SettingsWindowController()
            controller.onSave = { [weak self] in
                self?.updateIcon()
                self?.updateButton()
            }
            settingsController = controller
            controller.showWindow(nil)
            controller.window?.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func openAbout() {
        openSettings()
        settingsController?.selectAbout()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private var formattedElapsed: String? {
        guard let status, let elapsed = status.elapsedSeconds else { return nil }
        let total = elapsed + (status.status == .active ? max(0, Int(Date().timeIntervalSince(sampledAt))) : 0)
        return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    private func updateIcon() {
        let selected = MenuBarIcon(rawValue: store.menuBarIcon)
        statusItem.button?.image = (selected.flatMap { $0.isAvailable ? $0 : nil } ?? .home).image()
    }

    private func updateButton() {
        let button = statusItem.button
        let disconnected = !working && !unavailable && status?.status == .inactive && store.session == nil
        button?.alphaValue = disconnected ? 0.48 : 1
        let showTimer = store.showElapsed && !unavailable && status?.status == .active
        button?.title = showTimer ? formattedElapsed.map { " " + $0 } ?? "" : ""
        let headline = statusLine
        button?.toolTip = headline
        button?.setAccessibilityLabel("NautaConnect")
        button?.setAccessibilityValue(headline)
        if menuStatus?.title != headline { menuStatus?.title = headline }
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.t(.errorTitle)
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

import Foundation

public struct Language: RawRepresentable, CaseIterable, Equatable {
    public let rawValue: String

    public static let english = Language(code: "en")
    public static let spanish = Language(code: "es")

    private init(code: String) {
        rawValue = code
    }

    public init?(rawValue: String) {
        guard Localizations.catalogs[rawValue] != nil else { return nil }
        self.init(code: rawValue)
    }

    public static var allCases: [Language] {
        Localizations.catalogs.keys.sorted().map { Language(code: $0) }
    }

    public static var system: Language {
        for preference in Locale.preferredLanguages {
            var parts = preference.lowercased().replacingOccurrences(of: "_", with: "-").split(separator: "-")
            while !parts.isEmpty {
                if let language = Language(rawValue: parts.joined(separator: "-")) {
                    return language
                }
                parts.removeLast()
            }
        }
        return .english
    }

    public var displayName: String {
        Localizations.catalogs[rawValue]?.name ?? rawValue
    }
}

public enum L10n {
    public static var language: Language = .english

    public enum Key: String, CaseIterable {
        case statusExhausted
        case statusUnknown
        case legacySession
        case cliUnavailable
        case invalidPassword
        case showElapsed
        case passwordStored
        case forgetPassword
        case keychainError
        case launchError
        case enableCLI
        case shellAliasPrompt
        case shellAliasReady
        case shellAliasConflict
        case shellAliasFailed
        case cancel
        case accountTab
        case appearanceTab
        case generalTab
        case menuBarIcon
        case iconGlobe
        case iconHome
        case iconRouter
        case iconWiFi
        case iconAntenna
        case iconNetwork
        case aboutTab
        case aboutMenu
        case aboutVersion
        case aboutLicense
        case iconCuba
        case terminalTab
        case terminalIntro
        case importSession
        case importAction
        case importInstructions
        case importMissingSource
        case retryCount
        case retryRange
        case retryCountdown
        case cancelRetry
        case cancelingRetry
        case statusConnected
        case statusDisconnected
        case statusNotOnNetwork
        case statusWorking
        case connect
        case disconnect
        case timeLeft
        case timeLeftUnknown
        case sessionTime
        case settings
        case quit
        case settingsTitle
        case usernameLabel
        case usernamePlaceholder
        case passwordLabel
        case languageLabel
        case launchAtLogin
        case save
        case saved
        case errorTitle
        case missingCredentials
        case refreshTimeLeft
    }

    public static func t(_ key: Key) -> String {
        Localizations.catalogs[language.rawValue]?.messages[key.rawValue]
            ?? Localizations.catalogs[Language.english.rawValue]?.messages[key.rawValue]
            ?? key.rawValue
    }

}

private enum Localizations {
    struct Catalog: Decodable {
        let name: String
        let messages: [String: String]
    }

    static let catalogs: [String: Catalog] = {
        let packaged = Bundle.main.url(forResource: "NautaConnect_NautaConnectCore", withExtension: "bundle")
            .flatMap(Bundle.init(url:))
        let bundle = packaged ?? .module
        let urls = bundle.urls(forResourcesWithExtension: "json", subdirectory: "Localizations") ?? []

        var catalogs: [String: Catalog] = [:]
        for url in urls {
            guard let data = try? Data(contentsOf: url),
                  let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { continue }
            catalogs[url.deletingPathExtension().lastPathComponent] = catalog
        }
        return catalogs
    }()
}

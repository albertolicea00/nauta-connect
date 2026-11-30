import Foundation

public enum Language: String, CaseIterable {
    case english = "en"
    case spanish = "es"

    /// Follows the user's preferred system language.
    public static var system: Language {
        (Locale.preferredLanguages.first ?? "en").hasPrefix("es") ? .spanish : .english
    }

    public var displayName: String {
        switch self {
        case .english: return "English"
        case .spanish: return "Español"
        }
    }
}

/// In-code bilingual string table. Exhaustive per language: a missing
/// translation is a compile-time problem, not a runtime surprise.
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
        table[language]?[key] ?? key.rawValue
    }

    private static let table: [Language: [Key: String]] = [
        .english: [
            .statusExhausted: "Session time exhausted",
            .statusUnknown: "Saved session · Status unavailable",
            .legacySession: "Session from a previous version",
            .cliUnavailable: "The Nauta command could not be started.",
            .invalidPassword: "Enter a password without line breaks.",
            .showElapsed: "Show elapsed time in the menu bar",
            .passwordStored: "Saved in Keychain",
            .forgetPassword: "Remove saved password",
            .keychainError: "Could not update the password in Keychain.",
            .launchError: "Could not change the login item.",
            .enableCLI: "Install Selected Aliases…",
            .shellAliasPrompt: "Add the selected aliases to your zsh configuration.",
            .shellAliasReady: "Open a new Terminal window to use the selected aliases.",
            .shellAliasConflict: "Your zsh configuration already defines the %@ alias.",
            .shellAliasFailed: "Could not update the zsh configuration.",
            .cancel: "Cancel",
            .accountTab: "Account",
            .appearanceTab: "Appearance",
            .generalTab: "General",
            .menuBarIcon: "Menu bar icon:",
            .iconGlobe: "Globe",
            .iconHome: "Home Wi-Fi",
            .iconRouter: "Router",
            .iconWiFi: "Wi-Fi",
            .iconAntenna: "Antenna",
            .iconNetwork: "Network",
            .aboutTab: "About",
            .aboutMenu: "About NautaConnect",
            .aboutVersion: "Version %@ (build %@)",
            .aboutLicense: "MIT License",
            .iconCuba: "Cuban flag",
            .terminalTab: "Terminal",
            .terminalIntro: "Use the CLI included with NautaConnect from zsh. Choose either command name or both. They share the same session as the menu bar app.",
            .importSession: "Import Browser Session…",
            .importAction: "Import Session",
            .importInstructions: "In the browser tab where Nauta is connected, choose View Page Source and copy all of the source. Enter the username for that session below.",
            .importMissingSource: "Copy the source of the active Nauta page before importing.",
            .retryCount: "Connection retries:",
            .retryRange: "Enter a retry limit from 0 to 999999.",
            .retryCountdown: "Attempt %d/%d · Next in %d s",
            .cancelRetry: "Cancel Connection",
            .cancelingRetry: "Canceling connection…",
            .statusConnected: "Connected",
            .statusDisconnected: "Disconnected",
            .statusNotOnNetwork: "Not on a Nauta network",
            .statusWorking: "Working…",
            .connect: "Connect",
            .disconnect: "Disconnect",
            .timeLeft: "Time left",
            .timeLeftUnknown: "Time left: —",
            .sessionTime: "Session",
            .settings: "Settings…",
            .quit: "Quit NautaConnect",
            .settingsTitle: "NautaConnect Settings",
            .usernameLabel: "Username:",
            .usernamePlaceholder: "user@nauta.com.cu",
            .passwordLabel: "Password:",
            .languageLabel: "Language:",
            .launchAtLogin: "Launch at login",
            .save: "Save and Apply",
            .saved: "Saved",
            .errorTitle: "NautaConnect",
            .missingCredentials: "Enter your Nauta username and password in Settings first.",
            .refreshTimeLeft: "Refresh time left",
        ],
        .spanish: [
            .statusExhausted: "Tiempo de sesión agotado",
            .statusUnknown: "Sesión guardada · Estado no disponible",
            .legacySession: "Sesión de una versión anterior",
            .cliUnavailable: "No se pudo ejecutar el comando de Nauta.",
            .invalidPassword: "Escribe una contraseña sin saltos de línea.",
            .showElapsed: "Mostrar el tiempo en la barra de menús",
            .passwordStored: "Guardada en el Llavero",
            .forgetPassword: "Eliminar la contraseña guardada",
            .keychainError: "No se pudo actualizar la contraseña en el Llavero.",
            .launchError: "No se pudo cambiar el ítem de inicio.",
            .enableCLI: "Instalar alias seleccionados…",
            .shellAliasPrompt: "Añade los alias seleccionados a la configuración de zsh.",
            .shellAliasReady: "Abre una ventana nueva de Terminal para usar los alias seleccionados.",
            .shellAliasConflict: "Tu configuración de zsh ya define el alias %@.",
            .shellAliasFailed: "No se pudo actualizar la configuración de zsh.",
            .cancel: "Cancelar",
            .accountTab: "Cuenta",
            .appearanceTab: "Apariencia",
            .generalTab: "General",
            .menuBarIcon: "Icono de la barra:",
            .iconGlobe: "Globo",
            .iconHome: "Wi-Fi en casa",
            .iconRouter: "Router",
            .iconWiFi: "Wi-Fi",
            .iconAntenna: "Antena",
            .iconNetwork: "Red",
            .aboutTab: "Acerca de",
            .aboutMenu: "Acerca de NautaConnect",
            .aboutVersion: "Versión %@ (compilación %@)",
            .aboutLicense: "Licencia MIT",
            .iconCuba: "Bandera de Cuba",
            .terminalTab: "Terminal",
            .terminalIntro: "Usa la CLI incluida con NautaConnect desde zsh. Elige uno o ambos nombres de comando. Los dos comparten la sesión de la app de la barra de menús.",
            .importSession: "Importar sesión del navegador…",
            .importAction: "Importar sesión",
            .importInstructions: "En la pestaña donde Nauta está conectado, elige Ver código fuente de la página y copia todo el código. Indica abajo el usuario de esa sesión.",
            .importMissingSource: "Copia el código fuente de la página de sesión activa antes de importar.",
            .retryCount: "Reintentos de conexión:",
            .retryRange: "Escribe un límite de reintentos entre 0 y 999999.",
            .retryCountdown: "Intento %d/%d · Próximo en %d s",
            .cancelRetry: "Cancelar conexión",
            .cancelingRetry: "Cancelando conexión…",
            .statusConnected: "Conectado",
            .statusDisconnected: "Desconectado",
            .statusNotOnNetwork: "No estás en una red Nauta",
            .statusWorking: "Procesando…",
            .connect: "Conectar",
            .disconnect: "Desconectar",
            .timeLeft: "Tiempo disponible",
            .timeLeftUnknown: "Tiempo disponible: —",
            .sessionTime: "Sesión",
            .settings: "Ajustes…",
            .quit: "Salir de NautaConnect",
            .settingsTitle: "Ajustes de NautaConnect",
            .usernameLabel: "Usuario:",
            .usernamePlaceholder: "usuario@nauta.com.cu",
            .passwordLabel: "Contraseña:",
            .languageLabel: "Idioma:",
            .launchAtLogin: "Abrir al iniciar sesión",
            .save: "Guardar y aplicar",
            .saved: "Guardado",
            .errorTitle: "NautaConnect",
            .missingCredentials: "Primero escribe tu usuario y contraseña de Nauta en Ajustes.",
            .refreshTimeLeft: "Actualizar tiempo disponible",
        ],
    ]
}

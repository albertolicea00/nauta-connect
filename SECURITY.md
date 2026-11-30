# Security Policy

The latest release of each NautaConnect client receives security fixes.

## Reporting a vulnerability

Report vulnerabilities in NautaConnect privately through **Security → Report a vulnerability** on GitHub. Avoid public issues for security reports. Include the affected component, version, and reproduction details with credentials and session data removed. You should get a response within a week.

NautaConnect is an unofficial client. Report vulnerabilities in the Nauta portal itself to ETECSA.

## How clients handle credentials and sessions

### macOS

- Your Nauta password is stored exclusively in the **macOS Keychain** (service `com.nautaconnect.macos`). It never touches UserDefaults, log files, or disk in plain text.
- UserDefaults stores the username and UI preferences. The bundled CLI stores the current session tokens and login timestamp in its shared local session file. The app sends the password to the CLI through standard input.
- All portal traffic goes over HTTPS to `secure.etecsa.net:8443` using the system TLS stack. Certificate validation is **never** disabled.
- The app talks only to the ETECSA portal. No telemetry, no analytics, no third-party servers.

### Windows

- Your Nauta password is stored exclusively in the **Windows Credential Manager** (generic credential `NautaConnect`). It never touches INI files, the registry, or logs.
- The username and language are stored in `%APPDATA%\NautaConnect\`. The bundled CLI stores current session tokens and the login timestamp under `%LOCALAPPDATA%` and receives the password through standard input.
- All portal traffic goes over HTTPS to `secure.etecsa.net:8443` through the bundled CLI. Legacy logout uses WinHTTP. Certificate validation is **never** disabled.
- The app talks only to the ETECSA portal. No telemetry, no analytics, no third-party servers.

### Browser extension

- Credentials are entered on the official ETECSA portal. The extension reads visible status and time from the open portal tab without collecting credentials or session tokens.
- The current version uses extension storage for its language preference. Earlier versions may still have legacy data in their local storage.
- The manifest limits host access to `secure.etecsa.net`. The content script and popup limit session observation to the HTTPS origin on port `8443`.

### CLI

- The password is read from a hidden prompt or standard input and is used only for the login request.
- The CLI stores the username, portal session tokens, and login timestamp in a local JSON file under the user's state directory. On POSIX systems, the file is created with mode `0600`.
- Portal traffic uses HTTPS with certificate validation, and redirects are restricted to the ETECSA portal origin.

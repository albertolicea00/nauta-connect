# NautaConnect repository instructions

- Write code, comments, and commit messages in English.
- Use Conventional Commits with subjects of at most 50 characters. Omit AI attribution and `Co-Authored-By` trailers.
- Keep UI text in each client's localization files and update the English and Spanish messages when adding strings.
- Keep each component's technical specification in sync with changes to the portal flow.
- Use anonymized fixtures. Keep real Nauta credentials, session tokens, and unredacted portal captures out of the repository and logs.

## CLI

- Keep the Go CLI and TUI on the same portal and session logic.
- Put CLI translations in [cli/locales](cli/locales/).

## macOS

- Use native AppKit for the menu bar and settings. Bundle the Go CLI and use it for current sessions.
- Store passwords in the macOS Keychain. Keep UI strings in [Localizations](macos/Sources/NautaConnectCore/Localizations/) and the protocol in [SPECS.md](macos/SPECS.md).

## Windows

- Use native Win32 with C++17. Bundle the Go CLI beside the tray application for current sessions. Keep WinHTTP available for legacy logout.
- Store passwords in Windows Credential Manager. Keep UI strings in `windows/src/i18n.cpp`.
- Keep `windows/src/portal_parse.{h,cpp}` portable so the tests can run on other platforms. Update [SPECS.md](windows/SPECS.md) when changing the portal flow.

## Browser extension

- Use vanilla JavaScript and Manifest V3. Node is used for tests. Keep the Chrome and Firefox manifests in sync.
- Read state from the official portal tab. Keep credentials and session tokens on that page.
- Keep translations in `extension/_locales/` and the portal tab flow in [SPECS.md](extension/SPECS.md).

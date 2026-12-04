# NautaConnect for macOS — Technical Specifications

Native menu bar client for the ETECSA Nauta captive portal (`https://secure.etecsa.net:8443/`). This document is the engineering reference: architecture, portal protocol, build, storage, i18n and testing.

## 1. Requirements

- macOS 12.0+ (Monterey). Launch-at-login uses `SMAppService` and is only offered on macOS 13+.
- Build: Swift 5.7+ toolchain (Xcode 14+ or Command Line Tools) and Go 1.25+.
- The bundle includes the native app and the Go CLI for the build machine’s architecture.

## 2. Architecture

SwiftPM package with three targets:

| Target | Kind | Contents |
|---|---|---|
| `NautaConnectCore` | library | CLI process bridge, preferences, Keychain, localization, and legacy session support. |
| `NautaConnect` | executable | AppKit UI: `NSStatusItem`, menu, settings window, menu bar icon drawing. |
| `NautaConnectCoreTests` | tests | CLI bridge tests and legacy parser tests against anonymized fixtures. |

```
Sources/
  NautaConnectCore/     CLIClient, PortalParser, PortalClient, SessionStore, KeychainHelper, L10n
  NautaConnect/         main, AppDelegate, StatusItemController, MenuBarIcon, SettingsWindowController
Tests/
  NautaConnectCoreTests/  CLIClientTests, PortalParserTests + Fixtures/
scripts/                build-app.sh (bundles .app), make-icons.sh (SVG → .icns)
assets/                 AppIcon.icns generated from ../icon.svg
```

The app is an `LSUIElement` (no Dock icon). The `NSStatusItem` provides the menu and the optional elapsed-time title. The UI polls the bundled `Contents/Helpers/nauta` for shared session status every 15 seconds and runs login and logout asynchronously. Login passes the password through standard input. Settings opens in a separate AppKit window with General, Account, Terminal, and About tabs; it checks for a stored password without reading it, so opening Settings does not prompt for Keychain access. After wake or a display change, the app redraws the status button and refreshes the status.

## 3. ETECSA portal protocol

Reverse-engineered from the official portal pages. **It can only be exercised on a real ETECSA network (Nauta WiFi / Nauta Hogar); there is no public sandbox.** Everything below must be re-verified on-network before a release.

Base URL: `https://secure.etecsa.net:8443`

### 3.1 Fetch login page

```
GET /
```

- Captures the `JSESSIONID` cookie (handled by `URLSession`).
- Parses from the HTML (see `PortalParser`):
  - `CSRFHW` — anti-CSRF token, hidden input, regex `name=["']CSRFHW["'][^>]*?value=["']([^"']*)["']`
  - `wlanuserip` — client IP as seen by the AC, same hidden-input pattern
  - `loggerId` — request logger id, same hidden-input pattern

### 3.2 Login

```
POST //LoginServlet          ← the double slash is intentional; it is what the portal form uses
Content-Type: application/x-www-form-urlencoded
```

| Field | Value |
|---|---|
| `wlanuserip` | from login page |
| `wlanacname` | `""` |
| `wlanmac` | `""` |
| `firsturl` | `notFound.jsp` |
| `ssid` | `""` |
| `usertype` | `""` |
| `gotopage` | `/nauta_etecsa/LoginURL/pc_login.jsp` |
| `successpage` | `/nauta_etecsa/OnlineURL/pc_index.jsp` |
| `loggerId` | `<loggerId>+<username>` (portal appends the username with a `+`) |
| `lang` | `es_ES` |
| `username` | full account, e.g. `user@nauta.com.cu` |
| `password` | account password |
| `CSRFHW` | from login page |

**Success**: response body contains `ATTRIBUTE_UUID=<hex>` → captured with regex `ATTRIBUTE_UUID=([A-Fa-f0-9]+)`. This UUID is the session handle required to log out.

**Failure**: response body contains a JavaScript `alert("...")` with the reason (wrong credentials, no time left, user already connected…) → captured with regex `alert\s*\(\s*["']([^"']+)["']` and surfaced verbatim in the UI.

### 3.3 Logout

```
GET /LogoutServlet?ATTRIBUTE_UUID=<uuid>&CSRFHW=<token>&wlanuserip=<ip>&username=<user>&remove=1
```

Success ⇔ response body contains `SUCCESS` (the portal answers `logoutcallback('SUCCESS')`). Anything else keeps the session marked as active so the user can retry — silently dropping the state would leak paid time.

### 3.4 Remaining time

```
POST /EtecsaQueryServlet
op=getLeftTime&ATTRIBUTE_UUID=<uuid>&CSRFHW=<token>&wlanuserip=<ip>&username=<user>
```

Response body is (or contains) the remaining time as `HH:MM:SS` (hours may exceed 2 digits) → regex `(\d{1,3}:\d{2}:\d{2})`.

### 3.5 Session persistence

The Go CLI saves the shared session after login so logout survives app and CLI restarts. A session saved in UserDefaults by an earlier macOS build can be disconnected through the menu when the CLI has no session.

### 3.6 Network detection

Login starts by fetching the portal page. If an existing session cannot be verified, the menu shows that its status is unavailable and keeps the disconnect action accessible.

## 4. Storage & security

| Data | Where |
|---|---|
| Password | macOS Keychain, service `com.nautaconnect.macos`, account = username |
| Username, language, timer visibility | UserDefaults (`com.nautaconnect.macos` domain) |
| Current portal session | Shared Go CLI state file |

TLS certificate validation is never disabled. See [SECURITY.md](../SECURITY.md).

## 5. Localization

The app reads locale catalogs from `NautaConnectCore/Localizations/`. The
system language is selected by default and can be overridden in Settings.
Missing messages use English. See [Translations](../CONTRIBUTING.md#translations)
to add a locale.

## 6. Build & run

```sh
swift build                 # debug build
swift test                  # CLI bridge and parser tests
./scripts/build-app.sh      # release bundle with the Go CLI, ad-hoc signed
open dist/NautaConnect.app
```

Icons are pre-generated and committed. To regenerate from the SVG sources (requires `librsvg`: `brew install librsvg`):

```sh
./scripts/make-icons.sh
```

## 7. Testing

- `swift test` runs `PortalParserTests` against anonymized HTML fixtures captured from the real portal (login page, online page, failed login). Tokens/IPs in fixtures are synthetic.
- The full login/logout flow **cannot be tested off-network**. On-network release checklist:
  1. Connect with a valid account → menu shows Connected + timer starts.
  2. Quit and relaunch the app → session restored, Disconnect still works.
  3. Disconnect → portal confirms `SUCCESS`, timer stops.
  4. Wrong password → the portal's alert message is shown, no session stored.
  5. Remaining time matches the value shown by the portal's own online page.

## 8. Roadmap

- **[nauta.cu](https://www.nauta.cu/) user portal integration**: authenticated scraping/API of the user portal for account balance, expiry date, recharge and transfers. Kept out of v1 — it is a separate host, separate auth (captcha involved) and can rot independently of the captive portal protocol.
- Low-time notifications (`UserNotifications`) fed by §3.4 polling.
- Nauta network auto-detection via `NWPathMonitor` + captive-portal probe.

# NautaConnect for Windows — Technical Specifications

Native system-tray client for the ETECSA Nauta captive portal (`https://secure.etecsa.net:8443/`). This document is the engineering reference: architecture, portal protocol, build, storage, i18n and testing.

## 1. Requirements

- Runtime: Windows 10 or newer. Keep the native tray app and its bundled `nauta.exe` in the same directory.
- Build: CMake 3.16+, Go 1.25+, and a C++17 compiler. MSVC (Visual Studio 2019+) is the reference toolchain; MinGW-w64 also works.

## 2. Architecture

The Win32 tray uses the bundled Go CLI for login, status and logout. A worker thread runs each operation and sends the result to the hidden message window. The app passes passwords over a child stdin pipe. The WinHTTP client remains available to close a session persisted by an older build.

```
src/
  main.cpp           WinMain, message loop, app state machine, worker-thread dispatch
  cli_client.{h,cpp}    Bundled CLI process bridge
  tray.{h,cpp}       Shell_NotifyIcon wrapper: icon, tooltip, context menu
  flyout.{h,cpp}     Left-click popup window: status, timers, buttons
  settings_dlg.{h,cpp} Credentials + language dialog (resource-based)
  portal_parse.{h,cpp} Pure HTML/token parsing — PORTABLE, no windows.h (tested off-Windows)
  portal_client.{h,cpp} WinHTTP client for the portal endpoints
  session_store.{h,cpp} INI persistence in %APPDATA%\NautaConnect\
  credentials.{h,cpp}  Windows Credential Manager wrapper
  i18n.{h,cpp}       Bilingual (EN/ES) string table
res/                 app.rc (icon, version info, settings dialog), icon.ico, resource.h
tests/               Portable parser tests, bundled CLI smoke test, anonymized HTML fixtures
scripts/             make-icons.sh (SVG → .ico regeneration)
```

Threading model: all UI on the main thread. CLI commands (`login`, `logout`, `status --json`) run on detached worker threads that `PostMessage` their result back to the hidden window (`WM_APP_*`). The UI is never blocked; concurrent operations are prevented by the state machine (`Connecting…`/`Disconnecting…` states disable the actions).

## 3. ETECSA portal protocol

Reverse-engineered from the official portal pages. **It can only be exercised on a real ETECSA network (Nauta WiFi / Nauta Hogar); there is no public sandbox.** Everything below must be re-verified on-network before a release.

Base URL: `https://secure.etecsa.net:8443`. The Go CLI maintains the `JSESSIONID` cookie during login.

### 3.1 Fetch login page

```
GET /
```

The Go CLI parses the hidden inputs. The legacy parser fixtures cover these patterns:

| Token | Source | Regex |
|---|---|---|
| `CSRFHW` | hidden input | `name=["']CSRFHW["'][^>]*?value=["']([^"']*)["']` |
| `wlanuserip` | hidden input | same pattern, name `wlanuserip` |
| `loggerId` | hidden input | same pattern, name `loggerId` |

### 3.2 Login

```
POST //LoginServlet          ← the double slash is intentional; it matches the portal form action
Content-Type: application/x-www-form-urlencoded
```

Body fields: `wlanuserip`, `wlanacname=""`, `wlanmac=""`, `firsturl=notFound.jsp`, `ssid=""`, `usertype=""`, `gotopage=/nauta_etecsa/LoginURL/pc_login.jsp`, `successpage=/nauta_etecsa/OnlineURL/pc_index.jsp`, `loggerId=<loggerId>+<username>`, `lang=es_ES`, `username`, `password`, `CSRFHW`.

- **Success**: body contains `ATTRIBUTE_UUID=<hex>` → regex `ATTRIBUTE_UUID=([A-Fa-f0-9]+)`. That UUID is the logout handle.
- **Failure**: body contains `alert("...")` → regex `alert\s*\(\s*["']([^"']+)["']`; the message is shown verbatim in a balloon/message box.

### 3.3 Logout

```
GET /LogoutServlet?ATTRIBUTE_UUID=<uuid>&CSRFHW=<token>&wlanuserip=<ip>&username=<user>&remove=1
```

Success ⇔ body contains `SUCCESS` (portal answers `logoutcallback('SUCCESS')`). On failure the stored session is kept so the user can retry — dropping it would strand them logged in.

### 3.4 Remaining time

```
POST /EtecsaQueryServlet
op=getLeftTime&ATTRIBUTE_UUID=<uuid>&CSRFHW=<token>&wlanuserip=<ip>&username=<user>
```

Response body contains the remaining time as `HH:MM:SS` (hours may exceed 2 digits) → regex `(\d{1,3}:\d{2}:\d{2})`.

### 3.5 Session persistence

`{username, CSRFHW, wlanuserip, ATTRIBUTE_UUID, loginTime}` is persisted by the bundled CLI in the shared local session file. The tray can also close a session stored by an older build in `%APPDATA%\NautaConnect\session.ini`.

### 3.6 Network detection

The CLI probes `GET /` before submitting credentials and retries a transient probe failure. The tray polls the shared session so actions from the terminal are reflected in the menu.

## 4. Storage & security

| Data | Where |
|---|---|
| Password | Windows Credential Manager, generic credential `NautaConnect` |
| Username, language | `%APPDATA%\NautaConnect\settings.ini` |
| Current session tokens | Shared Go CLI session file under `%LOCALAPPDATA%` |

The Windows workflow runs `test_cli.exe` with a temporary state directory to verify status and logout through the bundled helper. TLS certificate validation is never disabled. See [SECURITY.md](../SECURITY.md).

## 5. Localization

UI is bilingual Spanish/English via the in-code string table in `i18n.{h,cpp}`. Default follows the Windows UI language (`es-*` → Spanish, otherwise English) and can be overridden in Settings. Adding a string = adding an enum entry + both translations (arrays are index-checked at compile time).

## 6. Build

```sh
cmake -B build
cmake --build build --config Release
# → nautaconnect.exe and nauta.exe in build/Release (MSVC) or build (MinGW)
```

On a non-Windows host only the portable parser tests are configured (the Win32 app target is skipped), which is how CI on the repo's macOS/Linux contributors and the test job work:

```sh
cmake -B build && cmake --build build && ./build/test_parse
```

Icons are pre-generated and committed. To regenerate from the SVG (requires `rsvg-convert` + Python/Pillow): `./scripts/make-icons.sh`.

## 7. Testing

- `test_parse` (portable, no windows.h) runs the parser against anonymized HTML fixtures captured from the real portal (login page, online page, failed login). Tokens/IPs in fixtures are synthetic.
- The full login/logout flow **cannot be tested off-network**. On-network release checklist:
  1. Connect with a valid account → tray tooltip shows the ticking timer.
  2. Kill and restart the app → session restored, Disconnect still works.
  3. Disconnect → portal confirms `SUCCESS`, timer stops.
  4. Wrong password → the portal's alert message is shown, no session stored.
  5. Remaining time matches the value shown by the portal's own online page.

## 8. Roadmap

- **[nauta.cu](https://www.nauta.cu/) user portal integration**: account balance, expiry date, recharges and transfers. Kept out of v1 — separate host, separate auth (captcha involved).
- Low-time notifications (tray balloons) fed by §3.4 polling.
- Optional "start with Windows" (HKCU Run key) in Settings.

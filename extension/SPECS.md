# NautaConnect extension — Technical Specifications

Manifest V3 browser extension (Chrome & Firefox) for the ETECSA Nauta captive portal (`https://secure.etecsa.net:8443/`). This document is the engineering reference: architecture, portal protocol, packaging and testing.

## 1. Requirements

- Chrome/Chromium 110+ (MV3 service worker), or Firefox 115+ (MV3 event scripts).
- Development: any editor. Node 18+ only if you want to run the tests. No build step, no npm packages.

## 2. Architecture

```
manifest.json            Chrome manifest (background.service_worker)
manifest.firefox.json    Firefox manifest (background.scripts + gecko id)
src/
  portal.js              Content script that reads visible portal state
  popup/                 Toolbar popup (open/focus portal, display observed state)
  options/               Language preference
_locales/en|es/           UI strings (messages.json)
icons/                   PNGs generated from ../icon.svg
scripts/package.sh       Builds dist/nautaconnect-v<version>-{chrome,firefox}.zip
test/                    Node tests and anonymized portal HTML fixtures
```

## 3. Portal workflow

- The action popup opens or focuses `https://secure.etecsa.net:8443/`.
- The user signs in and disconnects using the controls on the official page.
  The extension does not submit credentials or call the portal endpoints.
- On the official origin, `portal.js` detects the login form and recognizes
  the online page from the `getLeftTime` form. It reads visible time values from
  the DOM when present and never returns hidden input values or session tokens.
- The popup refreshes its snapshot while open and prefers an online page when
  several portal tabs exist. A closed or unrecognized page is shown as unknown
  or unavailable, since the extension cannot verify the session in that case.

## 4. Storage and permissions

The extension uses `storage` for the language preference. WebExtension
match patterns scope access to `https://secure.etecsa.net/*`. The popup and
content script additionally require the exact origin with port `8443`.
Credentials and session state from a previous extension version are no
longer read by the extension. See [SECURITY.md](../SECURITY.md).

## 5. Localization

`_locales/en` and `_locales/es` (`messages.json`). The manifest name/description use `__MSG___` keys with `default_locale: en`. Because `chrome.i18n` cannot switch language at runtime, the popup/options load the chosen locale's `messages.json` directly (`fetch` of the packaged file) and apply it to `[data-i18n]` nodes; "auto" follows `chrome.i18n.getUILanguage()`.

## 6. Packaging

```sh
./scripts/package.sh
# → dist/nautaconnect-v0.1.0-chrome.zip   (manifest.json)
# → dist/nautaconnect-v0.1.0-firefox.zip  (manifest.firefox.json renamed to manifest.json)
```

Load unpacked for development: `chrome://extensions` → Load unpacked (repo root). Firefox: `about:debugging` → Load Temporary Add-on. For Firefox development from the repo root, temporarily rename `manifest.firefox.json` → `manifest.json`.

## 7. Testing

```sh
node --test
```

Tests exercise session detection with synthetic portal fixtures and verify
that the content script returns display data only. On an ETECSA network,
load each build, open the portal, sign in, check the toolbar popup for visible
time values, and disconnect on the portal page.

## 8. Roadmap

- **[nauta.cu](https://www.nauta.cu/) user portal integration**: balance, expiry, recharges and transfers from the popup. Separate host, separate auth (captcha involved) — kept out of v1.
- Low-time notifications via `chrome.notifications` when the open page displays remaining time.
- Store listings (Chrome Web Store / AMO) once the flow is field-verified.

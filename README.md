# NautaConnect

NautaConnect is a lightweight bilingual client for connecting to and disconnecting from the ETECSA Nauta captive portal while keeping the session timer accessible from the operating system.

This repository is a monorepo containing the independently packaged clients:

- `extension/` — Chrome and Firefox extension.
- `macos/` — native macOS menu bar app.
- `windows/` — native Windows system-tray app.
- `cli/` — planned command-line client.

Each product keeps its own technical specification, tests, packaging scripts, and release workflow. The root repository preserves the histories of the former standalone repositories through Git subtree imports.

## Development

Read the component `README.md`, `SPECS.md`, and `CLAUDE.md` before changing a client.

```sh
cd extension && node --test
cd ../macos && swift test
cd ../windows && cmake -S . -B /tmp/nautaconnect-windows-build && cmake --build /tmp/nautaconnect-windows-build
```

The real login and logout flow requires an ETECSA Nauta network. Never commit credentials, session tokens, or real portal captures.

## Repository layout

```text
extension/               Browser extension
macos/                   macOS client
windows/                 Windows client
cli/                     Command-line client
doc-etecsa/              Reference material
.workspace/              Local working material, excluded where sensitive or unrelated
```

## License

MIT. See the component license files for the preserved standalone distributions.

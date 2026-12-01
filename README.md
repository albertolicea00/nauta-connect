# NautaConnect

NautaConnect is a lightweight client for connecting to and disconnecting from the ETECSA Nauta captive portal while keeping the session timer accessible from the operating system.

This repository is a monorepo containing the independently packaged clients:

- `extension/` — Chrome and Firefox extension.
- `macos/` — native macOS menu bar app.
- `windows/` — native Windows system-tray app.
- `cli/` — command-line client and interactive terminal UI (`nauta tui`).

Each client keeps its own technical documentation, tests, and packaging scripts where available. GitHub Actions workflows live in the root `.github/workflows/` directory. The root repository preserves the histories of the former standalone repositories through Git subtree imports.

## Install or update just the CLI

From this repository on macOS or Linux, run the root installer:

```sh
sh ./install.sh
```

To get the script without cloning the repository:

```sh
curl -fsSL https://raw.githubusercontent.com/albertolicea00/nauta-connect/main/install.sh -o install.sh
sh install.sh
```

Run the same script again to update to the latest published release. It checks
the downloaded archive and installs `nauta` in `~/.local/bin`. Use
`sh install.sh --version v0.1.0` to select a published version or `--dir` to
choose another directory. On Windows, extract the standalone
`nautaconnect-v*-windows-<arch>.zip` from Releases.

## Releases

Pushing a version tag such as `v0.1.0` runs the release workflow. It checks that
the component versions match the tag, builds the platform packages with the tag in each filename, and
attaches them to a draft on GitHub. Review and publish the draft from Releases
when it is ready. Public downloads and the installer work after publication.

## Development

Read the [repository instructions](AGENTS.md) and the relevant component documentation before making changes.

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
.workspace/              Local working material, excluded where sensitive or unrelated
```

## Contributing

See the [contribution guide](CONTRIBUTING.md), [code of conduct](CODE_OF_CONDUCT.md), and [security policy](SECURITY.md).

## License

NautaConnect is released under the [MIT License](LICENSE).

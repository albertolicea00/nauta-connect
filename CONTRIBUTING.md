# Contributing to NautaConnect

Open a bug report or feature request and select the component it affects. Use
the private reporting process in [SECURITY.md](SECURITY.md) for vulnerabilities.

## Development

Fork the repository and branch from `main`. Read the affected component's
documentation for setup, platform requirements, and test commands.

- [Browser extension](extension/README.md)
- [macOS](macos/README.md)
- [Windows](windows/README.md)
- [CLI](cli/README.md)

Write code, comments, and commit messages in English. Add or update both
English and Spanish translations when changing localized UI. Update the
component's protocol specification when changing portal endpoints, parameters,
or parsing. Use anonymized fixtures and keep real credentials, session tokens,
and raw portal captures out of the repository.

Use Conventional Commits with an imperative subject of at most 50 characters.
Keep each commit focused on one logical change and omit attribution trailers.

## Translations

The CLI and macOS discover translations by filename. To add a language,
copy the relevant English JSON file to a lowercase locale code such as
`fr.json` or `pt-br.json` and translate its values.

- CLI messages live in [cli/locales/](cli/locales/). Try a new catalog with
  `nauta --lang fr --help` after rebuilding.
- macOS messages and the name shown in the language picker live in
  [NautaConnectCore/Localizations/](macos/Sources/NautaConnectCore/Localizations/).
  Set `name` to the language's display name and translate `messages`.

Keep message keys, command names, and format placeholders such as `%s`,
`%@`, and `%d`. Missing translations use English. For a consistent
experience in the macOS app and its bundled CLI, add the same locale to
both folders. Rebuild the app to include the new catalog.

## Pull requests

Fill out the pull request template and run the checks for every affected
component. For UI changes, include screenshots where helpful. For portal
changes, say whether you tested on an ETECSA Nauta network.

Follow the [Code of Conduct](CODE_OF_CONDUCT.md) in project spaces.

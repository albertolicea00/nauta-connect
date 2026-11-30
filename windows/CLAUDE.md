# NautaConnect for Windows — agent rules

- All code, comments, and commit messages are written in English.
- User-facing UI strings are bilingual (Spanish and English) via `i18n.h` — never hardcode UI text.
- Commits follow Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `test:`, `ci:`). Subject ≤ 50 chars.
- Do not add `Co-Authored-By` trailers or any AI attribution to commits.
- Native Win32 UI in C++17. Bundle the Go CLI beside the tray executable and use it for new sessions. The WinHTTP client is available for legacy logout.
- `src/portal_parse.{h,cpp}` must stay portable (no windows.h) — it is compiled and tested on non-Windows hosts too.
- The ETECSA portal protocol is documented in [SPECS.md](SPECS.md); any change to endpoints or parsing must update it.
- Never commit real Nauta credentials, tokens, or captures containing them. Test fixtures must be anonymized.
- Passwords go to the Windows Credential Manager only — never INI files, never the registry, never logs.

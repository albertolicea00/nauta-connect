# Contributing to NautaConnect for Windows

Thanks for helping! This is a small, focused project — the bar for a good PR is low, the bar for keeping the app tiny is high.

## Ground rules

- **All code, comments and commit messages are in English.** UI strings are bilingual (ES/EN) through `i18n.{h,cpp}` — never hardcode user-facing text.
- **Pure Win32 + WinHTTP, C++17, zero dependencies.** PRs adding third-party libraries, .NET, or frameworks will be declined unless there is a truly exceptional reason.
- Target Windows 7 SP1+. Avoid APIs newer than that unless gracefully degraded.
- `src/portal_parse.{h,cpp}` must stay portable (no `windows.h`) — it is compiled and tested on macOS/Linux too.
- Keep [SPECS.md](SPECS.md) in sync: any change to portal endpoints, parameters or parsing must update it in the same PR.
- Never commit real credentials or raw portal captures — fixtures must be anonymized (synthetic tokens/IPs).

## Dev setup

```sh
git clone <your fork>
cd nautaconnect-windows
cmake -B build
cmake --build build --config Release
```

On Windows this produces `nautaconnect.exe` plus the `test_parse` test binary. On macOS/Linux only `test_parse` is configured — enough to work on the parser.

```sh
./build/test_parse    # (build/Release/test_parse.exe on MSVC)
```

## Commit style — Conventional Commits

```
<type>: <short imperative summary, ≤ 50 chars>

Optional body explaining *why*, wrapped at 72 chars.
```

Types used here: `feat`, `fix`, `docs`, `test`, `chore`, `ci`, `refactor`.

Examples:

```
feat: show low-time warning balloon
fix: keep session when logout returns FAILURE
docs: document EtecsaQueryServlet quirks
```

One logical change per commit. No `Co-Authored-By` or tool-attribution trailers.

## Pull requests

1. Fork, branch from `main` (`feat/...`, `fix/...`).
2. Make sure the CMake build passes (CI builds with MSVC on `windows-latest`) and `test_parse` is green.
3. If you touched the portal protocol and could verify it on a real ETECSA network, say so in the PR description — it is the only way to truly test it.
4. Fill in the PR template. Small PRs get reviewed fast.

## Reporting bugs

Use the issue templates. For anything involving credentials or session leakage, follow [SECURITY.md](SECURITY.md) instead of opening a public issue.

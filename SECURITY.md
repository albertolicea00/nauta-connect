# Security Policy

## Supported versions

Only the latest release receives security fixes.

## How credentials are handled

- Your Nauta password is stored exclusively in the **Windows Credential Manager** (generic credential `NautaConnect`). It never touches INI files, the registry, or logs.
- The username, session tokens (`CSRFHW`, `ATTRIBUTE_UUID`), language and login timestamp are stored in `%APPDATA%\NautaConnect\`. Session tokens are only valid for a single portal session.
- All portal traffic goes over HTTPS to `secure.etecsa.net:8443` through WinHTTP using the system TLS stack. Certificate validation is **never** disabled.
- The app talks only to the ETECSA portal. No telemetry, no analytics, no third-party servers.

## Reporting a vulnerability

Please report vulnerabilities privately via GitHub Security Advisories ("Report a vulnerability" on the repository's Security tab). Do not open public issues for security problems. You should get a response within a week.

## Scope notes

- This is an unofficial client. The portal itself (`secure.etecsa.net`) is operated by ETECSA; vulnerabilities in the portal should be reported to ETECSA, not here.
- Anything that could leak Nauta credentials or session tokens (logs, crash dumps, clipboard) is considered a vulnerability in scope.

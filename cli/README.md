# NautaConnect CLI

The NautaConnect CLI will provide a scriptable command-line client for connecting to, disconnecting from, and inspecting sessions on the ETECSA Nauta captive portal.

This component is part of the NautaConnect monorepo. Its implementation and technology choice are still pending. The CLI must preserve the same portal protocol, bilingual conventions, security requirements, and anonymized test-fixture rules as the native clients.

Planned commands include:

```text
nautaconnect login
nautaconnect logout
nautaconnect status
```

The complete login and logout flow requires a real ETECSA Nauta network.

# NautaConnect CLI

The NautaConnect CLI will provide a scriptable command-line client for connecting to, disconnecting from, and inspecting sessions on the ETECSA Nauta captive portal.

This component is part of the NautaConnect monorepo. Its implementation and technology choice are still pending. The CLI must preserve the same portal protocol, bilingual conventions, security requirements, and anonymized test-fixture rules as the native clients.

The CLI should accept both product names and short aliases:

```text
nautaconnect login
nautaconnect logout
nautaconnect status

nautaconnect up
nautaconnect down

nauta login
nauta logout
nauta status

nauta up
nauta down
```

The aliases map to the same operations:

| Command | Operation |
| --- | --- |
| `login`, `up` | Connect to the Nauta portal |
| `logout`, `down` | Disconnect from the Nauta portal |
| `status` | Show the current connection and elapsed time |

The installed executable may be named `nautaconnect`, with `nauta` provided as a symlink or packaging alias.

The complete login and logout flow requires a real ETECSA Nauta network.

# NautaConnect CLI

Connect to and manage an ETECSA Nauta session from the terminal on macOS,
Linux, or Windows. The CLI builds to a standalone executable.

## Install or update from a published release

On macOS and Linux use the [standalone installer](../README.md#install-or-update-just-the-cli).
On Windows download the standalone ZIP for your architecture from Releases.

## Build

From the repository root, with Go 1.25 or later:

```sh
cd cli
go build -o nauta .
```

On Windows use `go build -o nauta.exe .` and run it as `.\nauta.exe`. You can
also name the executable `nautaconnect` (or `nautaconnect.exe`). The examples
below assume the executable is on your PATH. On macOS and Linux you can run
it from the build directory as `./nauta`.

If you have a session open with the previous Python CLI, close it there before
switching to Go. The Go CLI uses its own session file.

## Usage

Run `nauta --version` to print the version (`0.1.0`).

```sh
nauta login usuario@nauta.com.cu
nauta status
nauta status --json
nauta logout
```

`up` and `connect` are aliases for `login`. `down` is an alias for `logout`. Login prompts for a
password without echoing it. Scripts can provide the password from their
secret source using `login --user USER --password-stdin`. Session data is
saved locally so you can log out from another terminal. The password is used
only for login and is never written to the session file.

```sh
nauta --lang es --timeout 5 up usuario@nauta.com.cu --session-time 900
nauta run-connected --user usuario@nauta.com.cu -- python my_task.py
```

The timer runs in the foreground and attempts logout at the deadline, on
Ctrl+C, or when the portal reports no time left. `run-connected` reuses an
active session managed by the CLI or starts one with the supplied credentials.
It runs the command directly, returns its exit status on successful cleanup,
and closes only a session it started.

Status includes elapsed and remaining time. A saved session whose time cannot
be verified returns `unknown` in JSON and exits with status 1. A failed logout
keeps the session data available for retry. Portal requests use validated HTTPS
and a configurable timeout. The full flow requires an ETECSA Nauta network.

## Interactive terminal

Run `nauta tui` in an interactive terminal. Press **C** to connect,
**D** to disconnect, **R** to refresh, or **Q** to quit. The login form masks
the password and uses the same session as the other CLI commands. When the
portal is temporarily unavailable, the screen shows retry progress.
Press **Esc** to cancel a connection attempt.

## Retry a connection

```sh
nauta up --retries 10 --retry-delay 2 --retry-max-delay 30
nauta up --r 10 --rd 2 --rmd 30
nauta up -r 999999
```

By default, login makes one attempt plus up to three retries. A retry follows
a temporary connection, rate-limit, or server failure while fetching the login
page. The first wait is 2 seconds and doubles up to a 60-second cap. Use
`--retries 0` for one attempt. Set the initial and maximum delay to the same
value for a fixed interval.

The CLI prints the attempt number and the next attempt time to standard
error. Use `--progress-json` for structured progress events. Press Ctrl+C to
stop waiting or cancel the portal check. If login is already awaiting
confirmation, the CLI lets that request finish so a confirmed session can be
saved. A rejected or unconfirmed login ends the retry loop.

## Import a session opened in a browser

On the Nauta page shown after login, open **View Page Source** and copy the
complete source. On macOS, pass it directly to the CLI:

```sh
pbpaste | nauta adopt --user usuario@nauta.com.cu
```

The source contains live session tokens. Keep it local and use the username
that opened the session. The CLI verifies that ETECSA reports remaining time
before saving it. After import, `nauta status`, `nauta down` and the macOS menu
can manage it. The original login time is unavailable for imported sessions.

## Development

Run the tests with `cd cli && go test ./...`. They use
synthetic portal responses and temporary state.

The UX draws on [nautapy](https://github.com/atscub/nautapy), including
[cross-terminal logout](https://github.com/atscub/nautapy/pull/17),
[configurable timeouts](https://github.com/atscub/nautapy/pull/18),
[reusing a session](https://github.com/atscub/nautapy/pull/21), and
[scheduled disconnection](https://github.com/atscub/nautapy/issues/20).

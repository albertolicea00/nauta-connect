"""Command-line entry points for NautaConnect."""

import argparse
import json
import locale
import math
import sqlite3
import subprocess
import sys
import time
import warnings
from getpass import GetPassWarning, getpass

from . import session
from .portal import Portal, PortalError

MESSAGES = {
    "login": ("Start a Nauta session", "Inicia una sesión Nauta"),
    "logout": ("End the saved session", "Cierra la sesión guardada"),
    "status": ("Show session status", "Muestra el estado de la sesión"),
    "run": ("Run a command with a Nauta session", "Ejecuta un comando con una sesión Nauta"),
    "username": ("Nauta username", "Usuario Nauta"),
    "password": ("Nauta password: ", "Contraseña Nauta: "),
    "stdin": ("Read password from standard input", "Lee la contraseña de la entrada estándar"),
    "timer": ("Disconnect after this many seconds in the foreground", "Desconecta tras estos segundos en primer plano"),
    "json": ("Print machine-readable status", "Muestra el estado en formato JSON"),
    "timeout": ("Portal request timeout in seconds", "Tiempo máximo de cada solicitud al portal, en segundos"),
    "language": ("Output language", "Idioma de salida"),
    "positive": ("Enter a positive finite number.", "Introduce un número positivo y finito."),
    "started": ("Session started.", "Sesión iniciada."),
    "ended": ("Session closed.", "Sesión cerrada."),
    "inactive": ("No saved session.", "No hay una sesión guardada."),
    "active": ("Session for {user}. Elapsed: {elapsed}. Remaining: {remaining}.",
               "Sesión de {user}. Transcurrido: {elapsed}. Restante: {remaining}."),
    "exhausted": ("Saved session has no time left.",
                  "La sesión guardada se quedó sin tiempo."),
    "existing": ("A saved session already exists. Check status or run logout.",
                 "Ya existe una sesión guardada. Consulta status o ejecuta logout."),
    "needs_user": ("Provide a username with --user or the positional argument.",
                   "Indica el usuario con --user o como argumento posicional."),
    "needs_password": ("Use an interactive terminal or --password-stdin.",
                       "Usa una terminal interactiva o --password-stdin."),
    "empty_password": ("The password is empty.", "La contraseña está vacía."),
    "needs_command": ("Provide a command after --.", "Indica un comando después de --."),
    "network": ("Could not reach the ETECSA portal or complete the request.",
                "No se pudo contactar al portal de ETECSA o completar la solicitud."),
    "storage": ("Could not access the local session database.",
                "No se pudo acceder a la base de datos local de la sesión."),
    "response": ("Unexpected response from the Nauta portal.", "Respuesta inesperada del portal Nauta."),
    "login_failed": ("Login rejected.", "Inicio de sesión rechazado."),
    "logout_failed": ("Logout was not confirmed. The session is saved for retry.",
                      "El portal no confirmó el cierre. La sesión se guardó para reintentar."),
    "unknown": ("unavailable", "no disponible"),
    "command_failed": ("Could not start the command.", "No se pudo iniciar el comando."),
}


def translator(language):
    index = int(language == "es")
    return lambda key: MESSAGES[key][index]


def parse_args(argv, language):
    # Read the language before building help for the subcommands.
    language_parser = argparse.ArgumentParser(add_help=False, allow_abbrev=False)
    language_parser.add_argument("--lang", choices=("en", "es"), default=language)
    prefix = argv[:argv.index("--")] if "--" in argv else argv
    options, _ = language_parser.parse_known_args(prefix)
    tr = translator(options.lang)
    parser = argparse.ArgumentParser(description="NautaConnect", allow_abbrev=False)
    parser.add_argument("--lang", choices=("en", "es"), default=language, help=tr("language"))

    def positive(value):
        try:
            number = float(value)
        except ValueError:
            number = 0
        if not math.isfinite(number) or number <= 0:
            raise argparse.ArgumentTypeError(tr("positive"))
        return number

    parser.add_argument("--timeout", type=positive, default=10, help=tr("timeout"))
    commands = parser.add_subparsers(dest="command", required=True)
    login = commands.add_parser("login", aliases=["up"], help=tr("login"))
    login.add_argument("username", nargs="?", help=tr("username"))
    login.add_argument("-t", "--session-time", type=positive, help=tr("timer"))
    commands.add_parser("logout", aliases=["down"], help=tr("logout"))
    status = commands.add_parser("status", help=tr("status"))
    status.add_argument("--json", action="store_true", help=tr("json"))
    run = commands.add_parser("run-connected", help=tr("run"))
    run.add_argument("payload", nargs=argparse.REMAINDER)
    for command in (login, run):
        command.add_argument("-u", "--user", help=tr("username"))
        command.add_argument("--password-stdin", action="store_true", help=tr("stdin"))
    return parser.parse_args(argv), tr


def credentials(args, tr):
    username = args.user or getattr(args, "username", None)
    if not username and sys.stdin.isatty() and not args.password_stdin:
        username = input(tr("username") + ": ").strip()
    if not username or not username.strip():
        raise PortalError("needs_user")
    if args.password_stdin:
        password = sys.stdin.readline().rstrip("\r\n")
    else:
        with warnings.catch_warnings():
            warnings.simplefilter("error", GetPassWarning)
            try:
                password = getpass(tr("password"))
            except (GetPassWarning, EOFError) as exc:
                raise PortalError("needs_password") from exc
    if not password:
        raise PortalError("empty_password")
    return username.strip(), password


def connect(path, portal, args, tr, reuse=False):
    with session.transaction(path) as db:
        current = session.load(db)
        if current:
            if reuse and not time_exhausted(portal.remaining(current)):
                return None
            raise PortalError("existing")
    username, password = credentials(args, tr)
    with session.transaction(path) as db:
        if session.load(db):
            raise PortalError("existing")
        current = portal.login(username, password)
        session.save(db, current)
    return current


def disconnect(path, portal, tr, expected=None, quiet=False):
    with session.transaction(path) as db:
        current = session.load(db)
        if not current or (expected is not None and current != expected):
            if not quiet:
                print(tr("inactive"))
            return
        portal.logout(current)
        session.clear(db)
    if not quiet:
        print(tr("ended"))


def time_exhausted(value):
    return all(int(part) == 0 for part in value.split(":"))


def report(path, portal, tr, as_json):
    with session.transaction(path) as db:
        current = session.load(db)
        remaining = None
        if current:
            try:
                remaining = portal.remaining(current)
            except (PortalError, OSError):
                pass
    state = "inactive"
    result = {"username": None, "elapsed_seconds": None, "remaining": remaining}
    if current:
        state = "unknown" if remaining is None else ("exhausted" if time_exhausted(remaining) else "active")
        elapsed = max(0, int(time.time() - current["started"]))
        result.update(username=current["username"], elapsed_seconds=elapsed)
    if as_json:
        print(json.dumps({"status": state, **result}))
    elif state in {"inactive", "exhausted"}:
        print(tr(state))
    else:
        hours, remainder = divmod(elapsed, 3600)
        minutes, seconds = divmod(remainder, 60)
        print(tr("active").format(user=current["username"],
                                  elapsed=f"{hours:02}:{minutes:02}:{seconds:02}",
                                  remaining=remaining or tr("unknown")))
    return 1 if state == "unknown" else 0


def wait_for_session(path, portal, current, seconds):
    deadline = time.monotonic() + seconds
    while (delay := deadline - time.monotonic()) > 0:
        time.sleep(min(delay, 5))
        with session.transaction(path) as db:
            if session.load(db) != current:
                return
            try:
                if time_exhausted(portal.remaining(current)):
                    return
            except (PortalError, OSError):
                # Keep the timer running through a temporary network failure.
                pass


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    default_language = "es" if (locale.getlocale()[0] or "").startswith("es") else "en"
    args, tr = parse_args(argv, default_language)
    path = session.state_path()
    portal = Portal(args.timeout)
    try:
        if args.command == "status":
            return report(path, portal, tr, args.json)
        if args.command in {"logout", "down"}:
            disconnect(path, portal, tr)
            return 0
        if args.command == "run-connected":
            payload = args.payload[1:] if args.payload[:1] == ["--"] else args.payload
            if not payload:
                raise PortalError("needs_command")
            current = connect(path, portal, args, tr, reuse=True)
            try:
                try:
                    code = subprocess.run(payload, check=False).returncode
                    return code if code >= 0 else 128 - code
                except OSError as exc:
                    raise PortalError("command_failed") from exc
            finally:
                if current:
                    disconnect(path, portal, tr, expected=current, quiet=True)
        current = connect(path, portal, args, tr)
        print(tr("started"), flush=True)
        if args.session_time is not None:
            try:
                wait_for_session(path, portal, current, args.session_time)
            finally:
                disconnect(path, portal, tr, expected=current)
        return 0
    except PortalError as exc:
        key, *detail = exc.args
        print(" ".join([tr(key), *filter(None, detail)]), file=sys.stderr)
    except (sqlite3.Error, json.JSONDecodeError):
        print(tr("storage"), file=sys.stderr)
    except OSError:
        print(tr("network"), file=sys.stderr)
    except KeyboardInterrupt:
        return 130
    return 1


if __name__ == "__main__":
    raise SystemExit(main())

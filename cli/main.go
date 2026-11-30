package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"strings"
	"time"

	"github.com/spf13/pflag"
	"golang.org/x/term"
)

type message string

func (m message) Error() string { return string(m) }

type language int

var messages = map[message][2]string{
	"flag_alias":       {"Alias for %s", "Alias de %s"},
	"retry_attempt":    {"Connecting · attempt %d/%d…", "Conectando · intento %d/%d…"},
	"retry_wait":       {"Attempt %d/%d: portal unavailable. Next attempt in %s (at %s).", "Intento %d/%d: portal no disponible. Próximo intento en %s (a las %s)."},
	"retry_count_help": {"Retries after a temporary portal failure (0–999999)", "Reintentos por un fallo temporal del portal (0–999999)"},
	"retry_delay_help": {"Initial retry wait in seconds", "Espera inicial entre reintentos, en segundos"},
	"retry_max_help":   {"Maximum retry wait in seconds", "Espera máxima entre reintentos, en segundos"},
	"retry_options":    {"Use 0–999999 retries and positive waits with --retry-delay no greater than --retry-max-delay.", "Usa de 0 a 999999 reintentos y esperas positivas, con --retry-delay menor o igual a --retry-max-delay."},
	"retry_json_help":  {"Write login progress as JSON lines to standard error", "Escribe el progreso del inicio de sesión como líneas JSON en la salida de errores"},
	"canceled":         {"Canceled.", "Cancelado."},
	"temporary":        {"The ETECSA portal is temporarily unavailable.", "El portal de ETECSA no está disponible temporalmente."},
	"login_uncertain":  {"The portal did not confirm the login. Check the Nauta portal before trying again.", "El portal no confirmó el inicio de sesión. Revisa el portal Nauta antes de volver a intentarlo."},
	"adopt_help":       {"Import the source of an active Nauta portal page from standard input", "Importa desde la entrada estándar el código fuente de una página de sesión activa"},
	"adopt_page":       {"Paste the complete source of the active Nauta portal page.", "Pega el código fuente completo de la página de sesión activa de Nauta."},
	"adopted":          {"Browser session imported.", "Sesión del navegador importada."},
	"network":          {"Could not reach the ETECSA portal.", "No se pudo contactar al portal de ETECSA."},
	"response":         {"Unexpected response from the portal.", "Respuesta inesperada del portal."},
	"login_failed":     {"Login rejected.", "Inicio de sesión rechazado."},
	"logout_failed":    {"Logout was not confirmed. Session retained.", "El portal no confirmó el cierre. Se conservó la sesión."},
	"storage":          {"Could not access the local session file.", "No se pudo acceder al archivo local de sesión."},
	"existing":         {"A saved session already exists. Check status or run logout.", "Ya hay una sesión guardada. Consulta status o ejecuta logout."},
	"user":             {"Provide a Nauta username with --user or as an argument.", "Indica el usuario Nauta con --user o como argumento."},
	"password":         {"Nauta password: ", "Contraseña Nauta: "},
	"password_input":   {"Use a terminal or --password-stdin with a nonempty password.", "Usa una terminal o --password-stdin con una contraseña no vacía."},
	"started":          {"Session started.", "Sesión iniciada."},
	"ended":            {"Session closed.", "Sesión cerrada."},
	"inactive":         {"No saved session.", "No hay una sesión guardada."},
	"exhausted":        {"The portal reports no time left.", "El portal indica que ya no queda tiempo."},
	"unknown":          {"unavailable", "no disponible"},
	"status":           {"Session for %s. Elapsed: %s. Remaining: %s.\n", "Sesión de %s. Transcurrido: %s. Restante: %s.\n"},
	"command":          {"Provide a command after --.", "Indica un comando después de --."},
	"timer":            {"Session time must be positive.", "El tiempo de sesión debe ser positivo."},
	"timeout":          {"Request timeout must be positive.", "El tiempo máximo de solicitud debe ser positivo."},
	"usage":            {"Usage: nauta [--lang en|es] [--timeout SECONDS] <command> [options]", "Uso: nauta [--lang en|es] [--timeout SEGUNDOS] <comando> [opciones]"},
	"commands":         {"Commands", "Comandos"},
	"login_help":       {"Start a session", "Inicia una sesión"},
	"logout_help":      {"Close the saved session", "Cierra la sesión guardada"},
	"status_help":      {"Show elapsed and remaining time", "Muestra el tiempo transcurrido y restante"},
	"run_help":         {"Run a command with a Nauta session", "Ejecuta un comando con una sesión Nauta"},
	"user_help":        {"Nauta username", "Usuario Nauta"},
	"stdin_help":       {"Read the password from standard input", "Lee la contraseña de la entrada estándar"},
	"timer_help":       {"Disconnect after this many seconds", "Desconecta tras estos segundos"},
	"json_help":        {"Print status as JSON", "Muestra el estado en JSON"},
}

func (l language) text(key message) string { return messages[key][l] }

func (l language) writeError(err error) {
	var rejection portalRejection
	var key message
	switch {
	case errors.As(err, &rejection):
		fmt.Fprintln(os.Stderr, l.text("login_failed"), rejection.detail)
	case errors.As(err, &key):
		fmt.Fprintln(os.Stderr, l.text(key))
	default:
		fmt.Fprintln(os.Stderr, err)
	}
}

type application struct {
	store  store
	portal *portal
	lang   language
}

func (a application) connect(ctx context.Context, username string, stdin, reuse bool, policy retryPolicy) (*session, error) {
	var exists bool
	err := a.store.withLock(ctx, func(current *session) error {
		exists = current != nil
		if !exists {
			return nil
		}
		if reuse {
			left, err := a.portal.remaining(ctx, *current)
			if err == nil && !exhausted(left) {
				return nil
			}
		}
		return message("existing")
	})
	if err != nil || exists {
		return nil, err
	}
	if strings.TrimSpace(username) == "" && !stdin && term.IsTerminal(int(os.Stdin.Fd())) {
		fmt.Fprint(os.Stderr, a.lang.text("user_help")+": ")
		line, err := bufio.NewReader(os.Stdin).ReadString('\n')
		if err != nil {
			return nil, message("user")
		}
		username = line
	}
	if strings.TrimSpace(username) == "" {
		return nil, message("user")
	}
	var password string
	if stdin {
		line, err := bufio.NewReader(os.Stdin).ReadString('\n')
		if err != nil && !errors.Is(err, io.EOF) {
			return nil, message("password_input")
		}
		password = strings.TrimRight(line, "\r\n")
	} else if term.IsTerminal(int(os.Stdin.Fd())) {
		fmt.Fprint(os.Stderr, a.lang.text("password"))
		value, err := term.ReadPassword(int(os.Stdin.Fd()))
		fmt.Fprintln(os.Stderr)
		if err != nil {
			return nil, message("password_input")
		}
		password = string(value)
	}
	if password == "" {
		return nil, message("password_input")
	}
	return loginWithRetry(ctx, policy, func() (*session, error) {
		var started *session
		err := a.store.withLock(ctx, func(current *session) error {
			if current != nil {
				return message("existing")
			}
			var err error
			started, err = a.portal.login(ctx, strings.TrimSpace(username), password)
			if err != nil {
				return err
			}
			if err := a.store.save(started); err != nil {
				return errors.Join(err, a.portal.logout(context.WithoutCancel(ctx), *started))
			}
			return nil
		})
		return started, err
	})
}

func (a application) disconnect(ctx context.Context, expected *session) (bool, error) {
	var closed bool
	err := a.store.withLock(ctx, func(current *session) error {
		if current == nil || (expected != nil && (!current.Started.Equal(expected.Started) || current.Token != expected.Token)) {
			return nil
		}
		if err := a.portal.logout(ctx, *current); err != nil {
			return err
		}
		closed = true
		return a.store.clear()
	})
	return closed, err
}

func exhausted(value string) bool { return strings.Trim(value, "0:") == "" }

type status struct {
	State     string  `json:"status"`
	Username  *string `json:"username"`
	Elapsed   *int64  `json:"elapsed_seconds"`
	Remaining *string `json:"remaining"`
}

func (a application) report(ctx context.Context, asJSON bool) (int, error) {
	out := status{State: "inactive"}
	err := a.store.withLock(ctx, func(current *session) error {
		if current == nil {
			return nil
		}
		elapsed := int64(max(0, time.Since(current.Started).Seconds()))
		out.Username = &current.Username
		if !current.Imported {
			out.Elapsed = &elapsed
		}
		left, err := a.portal.remaining(ctx, *current)
		if err != nil {
			out.State = "unknown"
		} else {
			out.State, out.Remaining = "active", &left
			if exhausted(left) {
				out.State = "exhausted"
			}
		}
		return nil
	})
	if err != nil {
		return 1, err
	}
	if asJSON {
		if err := json.NewEncoder(os.Stdout).Encode(out); err != nil {
			return 1, err
		}
	} else if out.Username == nil || out.State == "exhausted" {
		fmt.Println(a.lang.text(message(out.State)))
	} else {
		left := a.lang.text("unknown")
		if out.Remaining != nil {
			left = *out.Remaining
		}
		formatted := a.lang.text("unknown")
		if out.Elapsed != nil {
			elapsed := *out.Elapsed
			formatted = fmt.Sprintf("%02d:%02d:%02d", elapsed/3600, elapsed/60%60, elapsed%60)
		}
		fmt.Printf(a.lang.text("status"), *out.Username, formatted, left)
	}
	if out.State == "unknown" {
		return 1, nil
	}
	return 0, nil
}

func (a application) wait(ctx context.Context, started *session, duration time.Duration) {
	ctx, cancel := context.WithTimeout(ctx, duration)
	defer cancel()
	poll := time.NewTicker(5 * time.Second)
	defer poll.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-poll.C:
			var done bool
			_ = a.store.withLock(ctx, func(current *session) error {
				if current == nil || !current.Started.Equal(started.Started) || current.Token != started.Token {
					done = true
					return nil
				}
				left, err := a.portal.remaining(ctx, *current)
				done = err == nil && exhausted(left)
				return nil
			})
			if done {
				return
			}
		}
	}
}

func defaultLanguage() string {
	for _, name := range []string{"LC_ALL", "LC_MESSAGES", "LANG"} {
		if value := os.Getenv(name); value != "" {
			if strings.HasPrefix(strings.ToLower(value), "es") {
				return "es"
			}
			break
		}
	}
	return "en"
}

func run(ctx context.Context, argv []string) (int, language, error) {
	global := pflag.NewFlagSet("nauta", pflag.ContinueOnError)
	global.SetInterspersed(false)
	lang := global.String("lang", defaultLanguage(), "en | es")
	timeout := global.Uint64("timeout", 10, "seconds")
	global.Usage = func() {}
	err := global.Parse(argv)
	var l language
	if *lang == "es" {
		l = 1
	}
	if err != nil && !errors.Is(err, pflag.ErrHelp) {
		return 2, l, err
	}
	if *lang != "en" && *lang != "es" {
		return 2, l, fmt.Errorf("--lang: en | es")
	}
	if global.NArg() == 0 || errors.Is(err, pflag.ErrHelp) {
		fmt.Println(l.text("usage"))
		fmt.Printf("%s:\n  login, up, connect  %s\n  logout, down    %s\n  status          %s\n  run-connected   %s\n  adopt           %s\n",
			l.text("commands"), l.text("login_help"), l.text("logout_help"), l.text("status_help"), l.text("run_help"), l.text("adopt_help"))
		return 0, l, nil
	}
	const maxSeconds = uint64((1<<63 - 1) / int64(time.Second))
	if *timeout == 0 || *timeout > maxSeconds {
		return 2, l, message("timeout")
	}
	command := global.Arg(0)
	flags := pflag.NewFlagSet(command, pflag.ContinueOnError)
	var user string
	var stdin, asJSON, progressJSON bool
	var retries uint
	var seconds, retryDelay, retryMaxDelay uint64
	switch command {
	case "login", "up", "connect", "run-connected":
		flags.UintVarP(&retries, "retries", "r", 3, l.text("retry_count_help"))
		flags.UintVar(&retries, "r", 3, fmt.Sprintf(l.text("flag_alias"), "--retries"))
		flags.Uint64Var(&retryDelay, "retry-delay", 2, l.text("retry_delay_help"))
		flags.Uint64Var(&retryDelay, "rd", 2, fmt.Sprintf(l.text("flag_alias"), "--retry-delay"))
		flags.Uint64Var(&retryMaxDelay, "retry-max-delay", 60, l.text("retry_max_help"))
		flags.Uint64Var(&retryMaxDelay, "rmd", 60, fmt.Sprintf(l.text("flag_alias"), "--retry-max-delay"))
		flags.BoolVar(&progressJSON, "progress-json", false, l.text("retry_json_help"))
		flags.StringVarP(&user, "user", "u", "", l.text("user_help"))
		flags.BoolVar(&stdin, "password-stdin", false, l.text("stdin_help"))
		if command != "run-connected" {
			flags.Uint64VarP(&seconds, "session-time", "t", 0, l.text("timer_help"))
		}
	case "adopt":
		flags.StringVarP(&user, "user", "u", "", l.text("user_help"))
	case "status":
		flags.BoolVar(&asJSON, "json", false, l.text("json_help"))
	case "logout", "down":
	default:
		return 2, l, fmt.Errorf("unknown command: %s", command)
	}
	flags.Usage = func() {
		fmt.Fprintf(os.Stderr, "%s %s\n", "nauta", command)
		if command == "adopt" {
			fmt.Fprintln(os.Stderr, l.text("adopt_help"))
		}
		flags.PrintDefaults()
	}
	if err := flags.Parse(global.Args()[1:]); err != nil {
		if errors.Is(err, pflag.ErrHelp) {
			return 0, l, nil
		}
		return 2, l, err
	}
	if flags.Changed("session-time") && (seconds == 0 || seconds > maxSeconds) {
		return 2, l, message("timer")
	}
	path, err := sessionPath()
	if err != nil {
		return 1, l, message("storage")
	}
	a := application{store{path}, newPortal(time.Duration(*timeout) * time.Second), l}
	if command == "adopt" {
		if flags.NArg() != 0 || strings.TrimSpace(user) == "" {
			return 2, l, message("user")
		}
		if err := a.adopt(ctx, os.Stdin, user); err != nil {
			return 1, l, err
		}
		fmt.Println(l.text("adopted"))
		return 0, l, nil
	}
	if command == "status" || command == "logout" || command == "down" {
		if flags.NArg() != 0 {
			return 2, l, fmt.Errorf("unexpected arguments: %s", command)
		}
		if command == "status" {
			code, err := a.report(ctx, asJSON)
			return code, l, err
		}
		closed, err := a.disconnect(ctx, nil)
		if err != nil {
			return 1, l, err
		}
		if closed {
			fmt.Println(l.text("ended"))
		} else {
			fmt.Println(l.text("inactive"))
		}
		return 0, l, nil
	}
	reuse := command == "run-connected"
	if reuse {
		if flags.NArg() == 0 || flags.ArgsLenAtDash() != 0 {
			return 2, l, message("command")
		}
	} else if flags.NArg() == 1 && user == "" {
		user = flags.Arg(0)
	} else if flags.NArg() != 0 {
		return 2, l, message("user")
	}
	if retries > maxRetries || retryDelay == 0 || retryDelay > retryMaxDelay || retryMaxDelay > maxSeconds {
		return 2, l, message("retry_options")
	}
	policy := retryPolicy{
		retries: retries, delay: time.Duration(retryDelay) * time.Second,
		maxDelay: time.Duration(retryMaxDelay) * time.Second, progress: retryReporter(l, progressJSON),
	}
	started, err := a.connect(ctx, user, stdin, reuse, policy)
	if err != nil {
		if ctx.Err() != nil && started == nil && !errors.Is(err, message("login_uncertain")) {
			return 130, l, message("canceled")
		}
		return 1, l, err
	}
	if reuse {
		child := exec.CommandContext(ctx, flags.Arg(0), flags.Args()[1:]...)
		child.Stdin, child.Stdout, child.Stderr = os.Stdin, os.Stdout, os.Stderr
		childErr := child.Run()
		if started != nil {
			if _, closeErr := a.disconnect(context.WithoutCancel(ctx), started); closeErr != nil {
				return 1, l, closeErr
			}
		}
		if childErr != nil {
			var exit *exec.ExitError
			if errors.As(childErr, &exit) && exit.ExitCode() >= 0 {
				return exit.ExitCode(), l, nil
			}
			return 1, l, childErr
		}
	} else {
		fmt.Println(l.text("started"))
		if seconds != 0 {
			a.wait(ctx, started, time.Duration(seconds)*time.Second)
			closed, err := a.disconnect(context.WithoutCancel(ctx), started)
			if err != nil {
				return 1, l, err
			}
			if closed {
				fmt.Println(l.text("ended"))
			}
		}
	}
	return 0, l, nil
}

func main() {
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt)
	defer cancel()
	code, l, err := run(ctx, os.Args[1:])
	if err != nil {
		l.writeError(err)
	}
	os.Exit(code)
}

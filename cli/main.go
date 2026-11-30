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

const version = "0.1.0"

type message string

func (m message) Error() string { return string(m) }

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
	return a.connectWithCredentials(ctx, username, password, policy)
}

func (a application) connectWithCredentials(ctx context.Context, username, password string, policy retryPolicy) (*session, error) {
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

func (a application) sessionStatus(ctx context.Context) (status, error) {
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
	return out, err
}

func (a application) report(ctx context.Context, asJSON bool) (int, error) {
	out, err := a.sessionStatus(ctx)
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
			formatted = formatElapsed(*out.Elapsed)
		}
		fmt.Printf(a.lang.text("status"), *out.Username, formatted, left)
	}
	if out.State == "unknown" {
		return 1, nil
	}
	return 0, nil
}

func formatElapsed(elapsed int64) string {
	return fmt.Sprintf("%02d:%02d:%02d", elapsed/3600, elapsed/60%60, elapsed%60)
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

func run(ctx context.Context, argv []string) (int, language, error) {
	global := pflag.NewFlagSet("nauta", pflag.ContinueOnError)
	global.SetInterspersed(false)
	defaultLang := defaultLanguage()
	choices := strings.Join(availableLanguages, "|")
	lang := global.String("lang", string(defaultLang), choices)
	timeout := global.Uint64("timeout", 10, defaultLang.text("timeout_help"))
	showVersion := global.BoolP("version", "v", false, "")
	global.Usage = func() {}
	err := global.Parse(argv)
	if err != nil && !errors.Is(err, pflag.ErrHelp) {
		return 2, defaultLang, err
	}
	l := language(*lang)
	if _, ok := catalogs[l]; !ok {
		return 2, defaultLang, fmt.Errorf(defaultLang.text("invalid_language"), choices)
	}
	if *showVersion {
		fmt.Println(version)
		return 0, l, nil
	}
	if global.NArg() == 0 || errors.Is(err, pflag.ErrHelp) {
		fmt.Println(fmt.Sprintf(l.text("usage"), choices))
		fmt.Printf("%s:\n  login, up, connect  %s\n  logout, down    %s\n  status          %s\n  run-connected   %s\n  adopt           %s\n  tui             %s\n",
			l.text("commands"), l.text("login_help"), l.text("logout_help"), l.text("status_help"), l.text("run_help"), l.text("adopt_help"), l.text("tui_help"))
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
	case "logout", "down", "tui":
	default:
		return 2, l, fmt.Errorf(l.text("unknown_command"), command)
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
	if command == "tui" {
		if flags.NArg() != 0 {
			return 2, l, fmt.Errorf(l.text("unexpected_args"), command)
		}
		err := runTUI(ctx, a)
		if err != nil {
			return 1, l, err
		}
		return 0, l, nil
	}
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
			return 2, l, fmt.Errorf(l.text("unexpected_args"), command)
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

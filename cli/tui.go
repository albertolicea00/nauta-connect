package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"strings"
	"time"
	"unicode"

	"github.com/charmbracelet/bubbles/textinput"
	tea "github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/lipgloss"
	"golang.org/x/term"
)

type tuiTick time.Time
type tuiQuit struct{}

type tuiSnapshot struct {
	status status
	err    error
}

type tuiEvent struct {
	attempt, total uint
	next           time.Time
}

type tuiOperation struct {
	action string
	err    error
}

type terminalUI struct {
	ctx       context.Context
	app       application
	state     status
	sampled   time.Time
	refreshAt time.Time
	loading   bool
	form      bool
	quitting  bool
	busy      string
	notice    string
	username  textinput.Model
	password  textinput.Model
	focus     int
	progress  <-chan tuiEvent
	event     tuiEvent
	cancel    context.CancelFunc
}

func newTerminalUI(ctx context.Context, app application) *terminalUI {
	user := textinput.New()
	user.Prompt = ""
	user.CharLimit = 256
	pass := textinput.New()
	pass.Prompt = ""
	pass.EchoMode = textinput.EchoPassword
	pass.CharLimit = 1024
	return &terminalUI{ctx: ctx, app: app, username: user, password: pass, loading: true}
}

func runTUI(ctx context.Context, app application) error {
	if !term.IsTerminal(int(os.Stdin.Fd())) || !term.IsTerminal(int(os.Stdout.Fd())) {
		return message("tui_terminal")
	}
	_, err := tea.NewProgram(newTerminalUI(ctx, app), tea.WithAltScreen(), tea.WithoutSignalHandler()).Run()
	return err
}

func tickTUI() tea.Cmd {
	return tea.Tick(time.Second, func(now time.Time) tea.Msg { return tuiTick(now) })
}

func (m *terminalUI) snapshot() tea.Cmd {
	ctx, app := m.ctx, m.app
	return func() tea.Msg {
		value, err := app.sessionStatus(ctx)
		return tuiSnapshot{value, err}
	}
}

func (m *terminalUI) Init() tea.Cmd {
	ctx := m.ctx
	return tea.Batch(tickTUI(), m.snapshot(), func() tea.Msg {
		<-ctx.Done()
		return tuiQuit{}
	})
}

func waitForTUIProgress(events <-chan tuiEvent) tea.Cmd {
	return func() tea.Msg {
		if event, ok := <-events; ok {
			return event
		}
		return nil
	}
}

func (m *terminalUI) start(action string) tea.Cmd {
	ctx, cancel := context.WithCancel(m.ctx)
	m.cancel = cancel
	m.busy, m.notice, m.event = action, "", tuiEvent{}
	app, user, pass := m.app, strings.TrimSpace(m.username.Value()), m.password.Value()
	m.password.Reset()
	m.form = false
	if action == "logout" {
		return func() tea.Msg {
			_, err := app.disconnect(ctx, nil)
			return tuiOperation{action, err}
		}
	}
	events := make(chan tuiEvent, 1)
	m.progress = events
	policy := retryPolicy{retries: 3, delay: 2 * time.Second, maxDelay: time.Minute,
		progress: func(attempt, total uint, wait time.Duration) {
			event := tuiEvent{attempt: attempt, total: total}
			if wait != 0 {
				event.next = time.Now().Add(wait)
			}
			select {
			case events <- event:
			case <-ctx.Done():
			}
		},
	}
	return tea.Batch(waitForTUIProgress(events), func() tea.Msg {
		defer close(events)
		_, err := app.connectWithCredentials(ctx, user, pass, policy)
		return tuiOperation{action, err}
	})
}

func (m *terminalUI) requestQuit() tea.Cmd {
	if m.cancel != nil {
		m.quitting = true
		m.cancel()
		return nil
	}
	return tea.Quit
}

func (m *terminalUI) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch msg := msg.(type) {
	case tuiQuit:
		return m, m.requestQuit()
	case tuiTick:
		now := time.Time(msg)
		if !m.loading && m.busy == "" && !m.form && now.After(m.refreshAt) {
			m.loading = true
			return m, tea.Batch(tickTUI(), m.snapshot())
		}
		return m, tickTUI()
	case tuiSnapshot:
		m.loading = false
		m.sampled = time.Now()
		m.refreshAt = m.sampled.Add(10 * time.Second)
		if msg.err != nil {
			m.notice = m.app.lang.errorText(msg.err)
		} else {
			m.state = msg.status
		}
		return m, nil
	case tuiEvent:
		if m.progress != nil {
			m.event = msg
			return m, waitForTUIProgress(m.progress)
		}
		return m, nil
	case tuiOperation:
		m.busy, m.event, m.progress = "", tuiEvent{}, nil
		m.cancel()
		m.cancel = nil
		if m.quitting {
			return m, tea.Quit
		}
		switch {
		case errors.Is(msg.err, context.Canceled):
			m.notice = m.app.lang.text("canceled")
		case msg.err != nil:
			m.notice = m.app.lang.errorText(msg.err)
		case msg.action == "login":
			m.notice = m.app.lang.text("started")
		default:
			m.notice = m.app.lang.text("ended")
		}
		m.loading = true
		return m, m.snapshot()
	case tea.KeyMsg:
		return m, m.key(msg)
	default:
		if m.form {
			return m, m.updateInput(msg)
		}
		return m, nil
	}
}

func (m *terminalUI) key(key tea.KeyMsg) tea.Cmd {
	switch key.String() {
	case "ctrl+c":
		return m.requestQuit()
	case "esc":
		if m.cancel != nil {
			m.cancel()
		}
		m.form = false
		m.password.Reset()
		return nil
	}
	if m.form {
		switch key.String() {
		case "tab", "shift+tab":
			m.focus = 1 - m.focus
			return m.focusInput()
		case "enter":
			if m.focus == 0 {
				m.focus = 1
				return m.focusInput()
			}
			if strings.TrimSpace(m.username.Value()) == "" || m.password.Value() == "" {
				m.notice = m.app.lang.text("tui_credentials")
				return nil
			}
			return m.start("login")
		}
		return m.updateInput(key)
	}
	switch key.String() {
	case "q":
		return m.requestQuit()
	case "r":
		if !m.loading && m.busy == "" {
			m.loading, m.notice = true, ""
			return m.snapshot()
		}
	case "c":
		if !m.loading && m.busy == "" && m.state.State == "inactive" {
			m.form, m.focus, m.notice = true, 0, ""
			return m.focusInput()
		}
	case "d":
		if !m.loading && m.busy == "" && m.state.Username != nil {
			return m.start("logout")
		}
	}
	return nil
}

func (m *terminalUI) focusInput() tea.Cmd {
	if m.focus == 0 {
		m.password.Blur()
		return m.username.Focus()
	}
	m.username.Blur()
	return m.password.Focus()
}

func (m *terminalUI) updateInput(msg tea.Msg) tea.Cmd {
	var cmd tea.Cmd
	if m.focus == 0 {
		m.username, cmd = m.username.Update(msg)
	} else {
		m.password, cmd = m.password.Update(msg)
	}
	return cmd
}

var tuiTitle = lipgloss.NewStyle().Bold(true).Foreground(lipgloss.AdaptiveColor{Light: "25", Dark: "81"})
var tuiMuted = lipgloss.NewStyle().Faint(true)

func (m *terminalUI) View() string {
	l := m.app.lang
	var view strings.Builder
	fmt.Fprintln(&view, tuiTitle.Render("NautaConnect"))
	view.WriteByte('\n')
	if m.form {
		fmt.Fprintf(&view, "%s\n  %s\n\n%s\n  %s\n", l.text("user_help"), m.username.View(),
			strings.TrimSpace(l.text("password")), m.password.View())
	} else {
		switch {
		case m.busy == "logout":
			fmt.Fprintln(&view, l.text("tui_logging_out"))
		case !m.event.next.IsZero():
			wait := max(0, time.Until(m.event.next).Round(time.Second)/time.Second)
			fmt.Fprintf(&view, l.text("tui_wait"), m.event.attempt, m.event.total, wait)
			view.WriteByte('\n')
		case m.event.attempt != 0:
			fmt.Fprintln(&view, fmt.Sprintf(l.text("retry_attempt"), m.event.attempt, m.event.total))
		case m.loading || m.busy != "":
			fmt.Fprintln(&view, l.text("tui_checking"))
		case m.state.State == "":
			fmt.Fprintln(&view, l.text("tui_unavailable"))
		default:
			fmt.Fprintln(&view, l.text(message("tui_"+m.state.State)))
		}
		if m.state.Username != nil {
			user := strings.Map(func(r rune) rune {
				if unicode.IsPrint(r) {
					return r
				}
				return -1
			}, *m.state.Username)
			fmt.Fprintf(&view, "%s  %s\n", l.text("user_help"), user)
		}
		elapsed, left := "—", "—"
		if m.state.Elapsed != nil {
			seconds := *m.state.Elapsed
			if m.state.State == "active" {
				seconds += int64(time.Since(m.sampled).Seconds())
			}
			elapsed = formatElapsed(seconds)
		}
		if m.state.Remaining != nil {
			left = *m.state.Remaining
		}
		fmt.Fprintf(&view, "%s  %s     %s  %s\n", l.text("tui_elapsed"), elapsed, l.text("tui_remaining"), left)
	}
	if m.notice != "" {
		// Portal notices can contain arbitrary text. Keep control characters out of the terminal.
		notice := strings.Map(func(r rune) rune {
			if unicode.IsPrint(r) {
				return r
			}
			return -1
		}, m.notice)
		fmt.Fprintf(&view, "\n%s\n", notice)
	}
	hint := "tui_keys"
	if m.form {
		hint = "tui_form_keys"
	}
	if m.busy != "" {
		hint = "tui_busy_keys"
	}
	fmt.Fprintf(&view, "\n%s\n", tuiMuted.Render(l.text(message(hint))))
	return view.String()
}

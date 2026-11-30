package main

import (
	"context"
	"strings"
	"testing"

	tea "github.com/charmbracelet/bubbletea"
)

func TestTerminalUIMasksAndClearsPassword(t *testing.T) {
	ui := newTerminalUI(context.Background(), application{lang: english})
	ui.Update(tuiSnapshot{status: status{State: "inactive"}})

	ui.Update(tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune("c")})
	if !ui.form {
		t.Fatal("connect did not open login form")
	}
	ui.Update(tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune("tester")})
	ui.Update(tea.KeyMsg{Type: tea.KeyTab})
	ui.Update(tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune("synthetic-secret")})
	if ui.password.Value() == "" || strings.Contains(ui.View(), "synthetic-secret") {
		t.Fatal("password input was empty or visible")
	}
	ui.Update(tea.KeyMsg{Type: tea.KeyEscape})
	if ui.form || ui.password.Value() != "" {
		t.Fatal("cancel did not clear the password and close the form")
	}
}

package main

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"sync/atomic"
	"testing"
)

func TestPortalSessionAcrossClients(t *testing.T) {
	const username = "test+tag@example.invalid"
	var rejectLogout atomic.Bool
	rejectLogout.Store(true)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/":
			http.SetCookie(w, &http.Cookie{Name: "JSESSIONID", Value: "synthetic"})
			fmt.Fprint(w, `<input value="test-csrf" name="CSRFHW"><input name="wlanuserip" value="10.0.0.1"><input name="loggerId" value="logger">`)
		case "//LoginServlet":
			cookie, err := r.Cookie("JSESSIONID")
			if err != nil || cookie.Value != "synthetic" || r.Method != "POST" ||
				r.FormValue("password") != "test+password" || r.FormValue("loggerId") != "logger+"+username {
				t.Error("unexpected login request")
			}
			fmt.Fprint(w, "ATTRIBUTE_UUID=abcdef&amp;CSRFHW=test-csrf")
		case "/EtecsaQueryServlet":
			if r.Method != "POST" || r.FormValue("op") != "getLeftTime" ||
				r.FormValue("ATTRIBUTE_UUID") != "abcdef" {
				t.Error("unexpected time request")
			}
			fmt.Fprint(w, "120:02:03")
		case "/LogoutServlet":
			if r.Method != "GET" || r.URL.Query().Get("username") != username || r.URL.Query().Get("remove") != "1" {
				t.Error("unexpected logout request")
			}
			if rejectLogout.Load() {
				fmt.Fprint(w, "logoutcallback('FAILURE')")
			} else {
				fmt.Fprint(w, "logoutcallback('SUCCESS');")
			}
		default:
			http.NotFound(w, r)
		}
	}))
	defer server.Close()
	ctx := context.Background()
	first := newPortal(0)
	first.origin = server.URL
	current, err := first.login(ctx, username, "test+password")
	if err != nil {
		t.Fatal(err)
	}
	state := store{filepath.Join(t.TempDir(), "session.json")}
	if err := state.withLock(ctx, func(_ *session) error { return state.save(current) }); err != nil {
		t.Fatal(err)
	}
	later := newPortal(0)
	later.origin = server.URL
	app := application{store: state, portal: later}
	reused, err := app.connect(ctx, "", false, true, retryPolicy{})
	if err != nil || reused != nil {
		t.Fatalf("reuse = %v, %v", reused, err)
	}
	if closed, err := app.disconnect(ctx, nil); closed || !errors.Is(err, message("logout_failed")) {
		t.Fatalf("rejected logout = %v, %v", closed, err)
	}
	rejectLogout.Store(false)
	if closed, err := app.disconnect(ctx, nil); !closed || err != nil {
		t.Fatalf("retried logout = %v, %v", closed, err)
	}
	if closed, err := app.disconnect(ctx, nil); closed || err != nil {
		t.Fatalf("idempotent logout = %v, %v", closed, err)
	}
}

func TestLoginRejectionRedactsPassword(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/" {
			fmt.Fprint(w, `<input name="CSRFHW" value="test"><input name="wlanuserip" value="10.0.0.1">`)
		} else {
			fmt.Fprint(w, `<script>alert("Rejected: synthetic");</script>`)
		}
	}))
	defer server.Close()
	p := newPortal(0)
	p.origin = server.URL
	current, err := p.login(context.Background(), "tester", "synthetic")
	var rejected portalRejection
	if current != nil || !errors.As(err, &rejected) || rejected.detail != "Rejected: [redacted]" {
		t.Fatalf("unexpected login result: %v, %v", current, err)
	}
}

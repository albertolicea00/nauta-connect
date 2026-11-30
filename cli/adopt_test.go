package main

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
)

const syntheticBrowserPage = `<form action="https://secure.etecsa.net:8443/EtecsaQueryServlet" method="post">
<input type="hidden" name="op" value="getLeftTime">
<input type="hidden" name="wlanuserip" value="10.10.0.5">
<input type="hidden" name="ATTRIBUTE_UUID" value="test-session">
<input type="hidden" name="CSRFHW" value="test-csrf">
</form>`

func TestAdoptVerifiesAndAllowsLogoutFromAnotherClient(t *testing.T) {
	const username = "browser+tag@example.invalid"
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/EtecsaQueryServlet":
			if r.Method != "POST" || r.FormValue("username") != username ||
				r.FormValue("ATTRIBUTE_UUID") != "test-session" || r.FormValue("op") != "getLeftTime" {
				t.Error("unexpected session verification request")
			}
			fmt.Fprint(w, "02:00:00")
		case "/LogoutServlet":
			if r.Method != "GET" || r.URL.Query().Get("username") != username ||
				r.URL.Query().Get("ATTRIBUTE_UUID") != "test-session" {
				t.Error("unexpected imported-session logout request")
			}
			fmt.Fprint(w, "logoutcallback('SUCCESS')")
		default:
			t.Errorf("unexpected request to %s", r.URL.Path)
			http.NotFound(w, r)
		}
	}))
	defer server.Close()

	ctx := context.Background()
	state := store{filepath.Join(t.TempDir(), "session.json")}
	p := newPortal(0)
	p.origin = server.URL
	app := application{store: state, portal: p}
	if err := app.adopt(ctx, strings.NewReader(syntheticBrowserPage), username); err != nil {
		t.Fatal(err)
	}
	if err := state.withLock(ctx, func(current *session) error {
		if current == nil || !current.Imported || current.Username != username {
			t.Fatal("verified browser session wasn't persisted")
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}
	if err := app.adopt(ctx, strings.NewReader(syntheticBrowserPage), username); !errors.Is(err, message("existing")) {
		t.Fatalf("second import = %v", err)
	}
	later := newPortal(0)
	later.origin = server.URL
	app.portal = later
	if closed, err := app.disconnect(ctx, nil); !closed || err != nil {
		t.Fatalf("imported session logout = %v, %v", closed, err)
	}
}

func TestAdoptRejectsUntrustedFormAndExhaustedSession(t *testing.T) {
	ctx := context.Background()
	state := store{filepath.Join(t.TempDir(), "session.json")}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		fmt.Fprint(w, "00:00:00")
	}))
	defer server.Close()
	p := newPortal(0)
	p.origin = server.URL
	app := application{store: state, portal: p}
	untrusted := strings.Replace(syntheticBrowserPage, portalOrigin, "https://example.invalid", 1)
	if err := app.adopt(ctx, strings.NewReader(untrusted), "tester"); !errors.Is(err, message("adopt_page")) {
		t.Fatalf("untrusted form import = %v", err)
	}
	if err := app.adopt(ctx, strings.NewReader(syntheticBrowserPage), "tester"); !errors.Is(err, message("exhausted")) {
		t.Fatalf("exhausted session import = %v", err)
	}
	if err := state.withLock(ctx, func(current *session) error {
		if current != nil {
			t.Fatal("invalid or exhausted session persisted")
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}
}

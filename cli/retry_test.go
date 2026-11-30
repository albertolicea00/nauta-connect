package main

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"reflect"
	"sync/atomic"
	"testing"
	"time"
)

func TestLoginRetriesPortalProbeAndCapsDelay(t *testing.T) {
	var probes, posts atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/":
			if probes.Add(1) <= 3 {
				http.Error(w, "unavailable", http.StatusServiceUnavailable)
				return
			}
			fmt.Fprint(w, `<input name="CSRFHW" value="test"><input name="wlanuserip" value="10.0.0.1">`)
		case "//LoginServlet":
			posts.Add(1)
			fmt.Fprint(w, "ATTRIBUTE_UUID=abcd")
		default:
			http.NotFound(w, r)
		}
	}))
	defer server.Close()

	p := newPortal(time.Second)
	p.origin = server.URL
	var waits []time.Duration
	var attempts []uint
	policy := retryPolicy{3, time.Millisecond, 2 * time.Millisecond, func(attempt, total uint, wait time.Duration) {
		if total != 4 {
			t.Errorf("total = %d", total)
		}
		if wait == 0 {
			attempts = append(attempts, attempt)
		} else {
			waits = append(waits, wait)
		}
	}}
	current, err := loginWithRetry(context.Background(), policy, func() (*session, error) {
		return p.login(context.Background(), "tester", "synthetic")
	})
	if err != nil || current == nil || probes.Load() != 4 || posts.Load() != 1 {
		t.Fatalf("session = %v; error = %v; probes = %d; posts = %d", current, err, probes.Load(), posts.Load())
	}
	if !reflect.DeepEqual(waits, []time.Duration{time.Millisecond, 2 * time.Millisecond, 2 * time.Millisecond}) ||
		!reflect.DeepEqual(attempts, []uint{1, 2, 3, 4}) {
		t.Fatalf("attempts = %v, waits = %v", attempts, waits)
	}
}

func TestLoginRetryCanBeCanceledDuringWait(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	attempts := 0
	policy := retryPolicy{maxRetries, time.Hour, time.Hour, func(_, _ uint, wait time.Duration) {
		if wait > 0 {
			cancel()
		}
	}}
	_, err := loginWithRetry(ctx, policy, func() (*session, error) {
		attempts++
		return nil, loginProbeError{message("network")}
	})
	if !errors.Is(err, context.Canceled) || attempts != 1 {
		t.Fatalf("error = %v, attempts = %d", err, attempts)
	}
}

func TestLoginDoesNotRetryAnUnconfirmedPost(t *testing.T) {
	var posts atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodPost {
			posts.Add(1)
			http.Error(w, "unavailable", http.StatusServiceUnavailable)
			return
		}
		fmt.Fprint(w, `<input name="CSRFHW" value="test"><input name="wlanuserip" value="10.0.0.1">`)
	}))
	defer server.Close()
	p := newPortal(time.Second)
	p.origin = server.URL
	_, err := loginWithRetry(context.Background(), retryPolicy{retries: 3}, func() (*session, error) {
		return p.login(context.Background(), "tester", "synthetic")
	})
	if !errors.Is(err, message("login_uncertain")) || posts.Load() != 1 {
		t.Fatalf("error = %v, posts = %d", err, posts.Load())
	}
}

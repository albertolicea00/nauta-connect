package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"time"
)

const maxRetries = 999999

type retryPolicy struct {
	retries  uint
	delay    time.Duration
	maxDelay time.Duration
	progress func(attempt, total uint, wait time.Duration)
}

type loginProbeError struct{ error }

func (e loginProbeError) Unwrap() error { return e.error }

func loginWithRetry(ctx context.Context, policy retryPolicy, connect func() (*session, error)) (*session, error) {
	total := policy.retries + 1
	delay := policy.delay
	for attempt := uint(1); ; attempt++ {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		if policy.progress != nil {
			policy.progress(attempt, total, 0)
		}
		current, err := connect()
		var transient loginProbeError
		if attempt == total || !errors.As(err, &transient) {
			return current, err
		}
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		if policy.progress != nil {
			policy.progress(attempt, total, delay)
		}
		timer := time.NewTimer(delay)
		select {
		case <-ctx.Done():
			timer.Stop()
			return nil, ctx.Err()
		case <-timer.C:
		}
		// Cap before doubling to avoid overflowing long configured waits.
		if delay > policy.maxDelay/2 {
			delay = policy.maxDelay
		} else {
			delay *= 2
		}
	}
}

func retryReporter(l language, asJSON bool) func(uint, uint, time.Duration) {
	return func(attempt, total uint, wait time.Duration) {
		now := time.Now()
		var text string
		var next int64
		if wait == 0 {
			text = fmt.Sprintf(l.text("retry_attempt"), attempt, total)
		} else {
			when := now.Add(wait)
			next = when.UnixMilli()
			text = fmt.Sprintf(l.text("retry_wait"), attempt, total, wait, when.Format("15:04:05"))
		}
		if asJSON {
			event := struct {
				Kind        string `json:"kind"`
				Message     string `json:"message"`
				Attempt     uint   `json:"attempt"`
				Total       uint   `json:"total"`
				NextAttempt int64  `json:"next_attempt_unix_ms,omitempty"`
			}{"login_progress", text, attempt, total, next}
			_ = json.NewEncoder(os.Stderr).Encode(event)
			return
		}
		fmt.Fprintln(os.Stderr, text)
	}
}

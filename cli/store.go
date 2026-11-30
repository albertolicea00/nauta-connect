package main

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"time"

	"github.com/gofrs/flock"
)

type store struct{ path string }

func sessionPath() (string, error) {
	base := os.Getenv("XDG_STATE_HOME")
	if runtime.GOOS == "windows" {
		base = os.Getenv("LOCALAPPDATA")
	}
	if base == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return "", err
		}
		base = filepath.Join(home, ".local", "state")
		if runtime.GOOS == "windows" {
			base = filepath.Join(home, "AppData", "Local")
		}
	}
	return filepath.Join(base, "nautaconnect", "session.json"), nil
}

func (s store) withLock(ctx context.Context, fn func(*session) error) error {
	if err := os.MkdirAll(filepath.Dir(s.path), 0700); err != nil {
		return message("storage")
	}
	lock := flock.New(s.path+".lock", flock.SetPermissions(0600))
	wait, cancel := context.WithTimeout(ctx, 35*time.Second)
	defer cancel()
	ok, err := lock.TryLockContext(wait, 100*time.Millisecond)
	if err != nil || !ok {
		return message("storage")
	}
	defer lock.Close()
	data, err := os.ReadFile(s.path)
	if errors.Is(err, os.ErrNotExist) {
		return fn(nil)
	}
	var current session
	if err != nil || json.Unmarshal(data, &current) != nil || current.Token == "" ||
		current.Username == "" || current.CSRF == "" || current.IP == "" || current.Started.IsZero() {
		return message("storage")
	}
	return fn(&current)
}

func (s store) save(current *session) error {
	temp, err := os.CreateTemp(filepath.Dir(s.path), ".session-*")
	if err != nil {
		return message("storage")
	}
	defer os.Remove(temp.Name())
	writeErr := json.NewEncoder(temp).Encode(current)
	if writeErr == nil {
		writeErr = temp.Sync()
	}
	if closeErr := temp.Close(); writeErr != nil || closeErr != nil {
		return message("storage")
	}
	if err := os.Rename(temp.Name(), s.path); err != nil {
		return message("storage")
	}
	return nil
}

func (s store) clear() error {
	if err := os.Remove(s.path); err != nil {
		return message("storage")
	}
	return nil
}

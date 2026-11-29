"""Serialize portal operations across terminals and persist the active session."""

import json
import os
import sqlite3
from contextlib import closing, contextmanager
from pathlib import Path


def state_path():
    if os.name == "nt":
        base = Path(os.environ.get("LOCALAPPDATA") or Path.home() / "AppData" / "Local")
    else:
        base = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state")
    return base / "nautaconnect" / "session.sqlite3"


@contextmanager
def transaction(path):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    fd = os.open(path, os.O_CREAT | os.O_WRONLY, 0o600)
    os.close(fd)
    with closing(sqlite3.connect(path, timeout=35)) as db, db:
        db.execute("BEGIN IMMEDIATE")
        db.execute("CREATE TABLE IF NOT EXISTS session (id INTEGER PRIMARY KEY CHECK (id = 1), data TEXT NOT NULL)")
        yield db


def load(db):
    row = db.execute("SELECT data FROM session WHERE id = 1").fetchone()
    return json.loads(row[0]) if row else None


def save(db, session):
    db.execute("INSERT INTO session VALUES (1, ?)", (json.dumps(session),))


def clear(db):
    db.execute("DELETE FROM session WHERE id = 1")

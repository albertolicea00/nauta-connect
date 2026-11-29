import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

from nautaconnect import session
from nautaconnect.__main__ import main
from nautaconnect.portal import Portal, PortalError


class CliTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "session.sqlite3"
        path = patch.object(session, "state_path", return_value=self.path)
        path.start()
        self.addCleanup(path.stop)

    def invoke(self, *args, password="synthetic"):
        out = io.StringIO()
        with patch.object(sys, "stdin", io.StringIO(password + "\n")), redirect_stdout(out), redirect_stderr(io.StringIO()):
            code = main(list(args))
        return code, out.getvalue()

    def test_login_status_and_logout_in_separate_invocations(self):
        replies = [
            '<input value="csrf" name="CSRFHW"><input name="wlanuserip" value="192.0.2.1">',
            "ATTRIBUTE_UUID=abcdef&amp;CSRFHW=csrf",
            "120:02:03",
            "logoutcallback('SUCCESS');",
        ]
        with patch.object(Portal, "request", side_effect=replies) as request:
            self.assertEqual(self.invoke("up", "tester+tag@example.invalid", "--password-stdin")[0], 0)
            self.assertNotIn(b"synthetic", self.path.read_bytes())
            code, output = self.invoke("status", "--json")
            self.assertEqual(code, 0)
            self.assertEqual(json.loads(output)["remaining"], "120:02:03")
            self.assertEqual(self.invoke("down")[0], 0)
            self.assertIn("username=tester%2Btag%40example.invalid", request.call_args.args[0])
        self.assertEqual(json.loads(self.invoke("status", "--json")[1])["status"], "inactive")
        if os.name != "nt":
            self.assertEqual(self.path.stat().st_mode & 0o777, 0o600)

    def test_rejected_logout_preserves_session_and_reuses_it(self):
        current = {"username": "tester", "CSRFHW": "test", "wlanuserip": "192.0.2.1",
                   "ATTRIBUTE_UUID": "abcd", "started": 0}
        with session.transaction(self.path) as db:
            session.save(db, current)
        with patch.object(Portal, "request", side_effect=["logoutcallback('FAILURE')", "00:01:00"]):
            self.assertEqual(self.invoke("logout")[0], 1)
            self.assertEqual(self.invoke("run-connected", "--", sys.executable, "-c", "raise SystemExit(7)")[0], 7)
        with session.transaction(self.path) as db:
            self.assertEqual(session.load(db), current)

    def test_rejected_login_leaves_no_session(self):
        replies = [
            '<input name="CSRFHW" value="test"><input name="wlanuserip" value="192.0.2.1">',
            '<script>alert("Incorrect password");</script>',
        ]
        with patch.object(Portal, "request", side_effect=replies):
            self.assertEqual(self.invoke("login", "tester", "--password-stdin")[0], 1)
        self.assertEqual(json.loads(self.invoke("status", "--json")[1])["status"], "inactive")

    def test_timer_logs_out_when_balance_runs_out(self):
        replies = [
            '<input name="CSRFHW" value="test"><input name="wlanuserip" value="192.0.2.1">',
            "ATTRIBUTE_UUID=abcd", "00:00:00", "logoutcallback('SUCCESS')",
        ]
        with patch.object(Portal, "request", side_effect=replies), patch("time.sleep"):
            self.assertEqual(self.invoke("up", "tester", "--password-stdin", "-t", "5")[0], 0)
        self.assertEqual(json.loads(self.invoke("status", "--json")[1])["status"], "inactive")

    def test_portal_error_contains_login_reason(self):
        with patch.object(Portal, "request", side_effect=[
            '<input name="CSRFHW" value="test"><input name="wlanuserip" value="192.0.2.1">',
            '<script>alert("Incorrect password");</script>',
        ]):
            with self.assertRaisesRegex(PortalError, "Incorrect password"):
                Portal(1).login("tester", "synthetic")

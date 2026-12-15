"""Exercise vi copy-mode keys through a client on an isolated tmux server."""
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest


TMUX = str(Path.home() / ".local/bin/tmux")
CONFIG = Path(__file__).with_name(".tmux.conf")


class CopyModeTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.socket = str(Path(directory.name) / "tmux.sock")
        self.env = {**os.environ, "TMUX": ""}
        self.tmux("-f", "/dev/null", "new-session", "-d", "-s", "test",
                  "-x", "80", "-y", "24",
                  "i=1; while [ $i -le 200 ]; do printf 'line %03d\\n' $i; i=$((i+1)); done; sleep 300")
        self.addCleanup(lambda: self.tmux("kill-server"))
        config = Path(directory.name) / "copy.conf"
        config.write_text(CONFIG.read_text().split("# TMUX COPY MODE\n", 1)[1]
                          .split("# Scroll fewer lines", 1)[0])
        self.tmux("source-file", str(config))
        process = subprocess.Popen([TMUX, "-S", self.socket, "-C", "attach", "-t", "test"],
                                   env=self.env, stdin=subprocess.PIPE,
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        def close():
            process.stdin.close()
            process.wait(timeout=5)
        self.addCleanup(close)
        self.wait_for(lambda: str(process.pid) in self.tmux("list-clients", "-F", "#{client_pid}"))
        self.client = self.tmux("list-clients", "-F", "#{client_name}")
        self.wait_for(lambda: "line 200" in self.tmux("capture-pane", "-p"))
        self.tmux("copy-mode")
        self.tmux("send-keys", "-X", "history-bottom")

    def tmux(self, *args):
        return subprocess.check_output([TMUX, "-S", self.socket, *args],
                                       env=self.env, text=True, timeout=5).strip()

    def wait_for(self, check):
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            if check():
                return
            time.sleep(0.02)
        self.fail("Timed out waiting for tmux state")

    def key(self, key):
        self.tmux("send-keys", "-K", "-c", self.client, key)

    def position(self):
        return self.tmux("display-message", "-p", "#{scroll_position}:#{copy_cursor_y}")

    def test_gg_waits_then_jumps_and_G_returns(self):
        bottom = self.position()
        self.key("g")
        self.assertEqual(self.position(), bottom)
        self.key("g")
        self.wait_for(lambda: self.position() != bottom)
        self.assertEqual(self.tmux("display-message", "-p", "#{copy_cursor_y}"), "0")
        self.key("G")
        self.wait_for(lambda: self.position() == bottom)

    def test_gg_extends_selection_and_y_copies_it(self):
        self.key("v")
        self.key("g")
        self.key("g")
        self.key("y")
        copied = self.tmux("show-buffer")
        self.assertIn("line 001", copied)
        self.assertIn("line 200", copied)

    def test_escape_and_other_keys_cancel_pending_g(self):
        bottom = self.position()
        for second in ("Escape", "x"):
            self.key("g")
            self.key(second)
            self.assertEqual(self.position(), bottom)
            self.key("k")
            self.wait_for(lambda: self.position() != bottom)
            self.key("G")
            self.wait_for(lambda: self.position() == bottom)


if __name__ == "__main__":
    unittest.main()

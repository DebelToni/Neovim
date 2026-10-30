"""Render canonical theme text options on an owned tmux socket, never live config."""
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).parent


class FailureStatusFormatTest(unittest.TestCase):
    def test_current_and_inactive_formats_colour_only_explicit_failures(self):
        executable = shutil.which("tmux")
        plugin = ROOT / "plugins/catppuccin-tmux/catppuccin.tmux"
        self.assertTrue(plugin.is_file(), "canonical Catppuccin checkout is required")
        with tempfile.TemporaryDirectory() as directory:
            temporary = Path(directory)
            socket = temporary / "tmux.sock"

            def tmux(*args):
                return subprocess.check_output([executable, "-S", str(socket), *args], text=True).strip()

            try:
                tmux("-f", "/dev/null", "new-session", "-d", "-s", "fixture", "sleep 60")
                pane = tmux("display-message", "-p", "#{pane_id}")
                tmux("new-window", "-d", "-t", "fixture", "sleep 60")
                indexes = tmux("list-windows", "-a", "-F", "#{window_id}:#{window_index}")
                for line in (ROOT / ".tmux.conf").read_text().splitlines():
                    if line.startswith("set -g @catppuccin_window_"):
                        tmux(*shlex.split(line))
                wrapper = temporary / "tmux"
                wrapper.write_text("#!/bin/sh\nexec " + shlex.quote(executable) + " -S " + shlex.quote(str(socket)) + ' "$@"\n')
                wrapper.chmod(0o755)
                subprocess.run(["bash", str(plugin)], check=True, timeout=15,
                               env={**os.environ, "PATH": f"{temporary}:{os.environ['PATH']}"}, capture_output=True)
                for option in ["window-status-format", "window-status-current-format"]:
                    format_text = tmux("show-options", "-gqv", option)
                    for state, title, red in [("error", "! Failed", True), ("unknown", "! Unknown", True),
                                              ("running", "! Historic", False), ("idle", "○ Idle", False),
                                              ("none", "Shell", False), ("excluded", "! Hidden", False)]:
                        tmux("set-window-option", "-t", pane, "@pi_title_state", state)
                        tmux("rename-window", "-t", pane, title)
                        rendered = tmux("display-message", "-p", "-t", pane, format_text)
                        self.assertEqual("#[fg=#f38ba8]" in rendered, red, (option, state, rendered))
                        self.assertIn(title, rendered)
                        if red:
                            self.assertIn(f"#[fg=#f38ba8]{title}#[fg=#cdd6f4]", rendered)
                self.assertEqual(tmux("list-windows", "-a", "-F", "#{window_id}:#{window_index}"), indexes)
            finally:
                subprocess.run([executable, "-S", str(socket), "kill-server"], capture_output=True)


if __name__ == "__main__":
    unittest.main()

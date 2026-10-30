"""Exercise the marked-window picker without touching the live tmux server."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


PICKER = Path(__file__).parent / "scripts/window-picker.sh"


class WindowPickerTest(unittest.TestCase):
    def test_questionnaire_group_count_navigation_and_selection(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            tmux = root / "tmux"
            tmux.write_text("""#!/bin/sh
case "$1" in
  list-windows) printf '%%1\\tDemo:1 ● Running\\t● Running\\n%%2\\tDemo:2 ✓ Done\\t✓ Done\\n%%3\\tDemo:3 ○ Idle\\t○ Idle\\n%%4\\tDemo:4 ? Review\\t? Review\\n%%5\\tDemo:5 ? Hidden\\t? Hidden\\texcluded\\n%%6\\tDemo:6 ● Hidden\\t● Hidden\\texcluded\\n%%7\\tDemo:7 ! Error\\t! Error\\terror\\n%%8\\tDemo:8 ! Unknown\\t! Unknown\\tunknown\\n%%9\\tDemo:9 ! Hidden\\t! Hidden\\texcluded\\n%%10\\tDemo:10 ! Stale\\t! Stale\\trunning\\n%%11\\tDemo:11 Shell\\tShell\\tnone\\n%%12\\tDemo:12 ! Legacy\\t! Legacy\\n%%13\\tDemo:13 ○ Failed\\t○ Failed\\terror\\n' ;;
  switch-client) printf '%s\\n' "$3" > "$PICKER_SELECTION" ;;
  *) exit 1 ;;
esac
""")
            fzf = root / "fzf"
            fzf.write_text("""#!/bin/sh
call=0
[ ! -f "$PICKER_CALLS" ] || read -r call < "$PICKER_CALLS"
call=$((call + 1))
printf '%s\\n' "$call" > "$PICKER_CALLS"
printf '%s\\n' "$@" > "$PICKER_ROOT/args$call"
cat > "$PICKER_ROOT/items$call"
if [ "$call" -lt 3 ]; then printf '\\nright\\n'; else printf '\\n\\n%%4\\tDemo:4 ? Review\\n'; fi
""")
            tmux.chmod(0o755)
            fzf.chmod(0o755)
            env = {**os.environ, "PATH": f"{root}:{os.environ['PATH']}",
                   "PICKER_CALLS": str(root / "calls"), "PICKER_ROOT": str(root),
                   "PICKER_SELECTION": str(root / "selection")}
            result = subprocess.run(["sh", str(PICKER)], env=env, capture_output=True, text=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((root / "selection").read_text(), "%4\n")
            self.assertIn("[?]", (root / "args3").read_text())
            self.assertIn("[!]", (root / "args1").read_text())
            self.assertIn("--ansi", (root / "args1").read_text())
            first = (root / "items1").read_text()
            self.assertIn("\x1b[31mDemo:7 ! Error\x1b[0m", first)
            self.assertIn("! Unknown", first)
            self.assertIn("! Legacy", first)
            self.assertIn("Demo:13 ! Failed", first)
            self.assertNotIn("Stale", first)
            self.assertNotIn("Shell", first)
            self.assertIn("! Stale", (root / "items2").read_text())
            self.assertNotIn("Error", (root / "items2").read_text())

            self.assertIn("? Review", (root / "items3").read_text())
            self.assertNotIn("● Running", (root / "items3").read_text())
            self.assertNotIn("Hidden", (root / "items1").read_text())
            self.assertNotIn("Hidden", (root / "items3").read_text())
            self.assertRegex((root / "args3").read_text(), r"4\s+2\s+1\s+1\s+1")

    def test_failure_group_wraps_without_changing_exact_pane_target(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tmux").write_text("""#!/bin/sh
case "$1" in
  list-windows) printf '%%7\\tDemo:7 ! Error\\t! Error\\terror\\n%%8\\tDemo:8 ○ Idle\\t○ Idle\\tidle\\n' ;;
  switch-client) printf '%s\\n' "$3" > "$ROOT/selected" ;;
  *) exit 1 ;;
esac
""")
            (root / "fzf").write_text("""#!/bin/sh
call=0
[ ! -f "$ROOT/calls" ] || read -r call < "$ROOT/calls"
call=$((call + 1)); printf '%s\\n' "$call" > "$ROOT/calls"
printf '%s\\n' "$@" > "$ROOT/args$call"
cat > "$ROOT/items$call"
case "$call" in
  1) printf 'retained query\\nleft\\n' ;;
  2) printf 'retained query\\nright\\n' ;;
  3) printf 'retained query\\n\\n%%7\\tDemo:7 ! Error\\n' ;;
  *) exit 1 ;;
esac
""")
            for name in ["tmux", "fzf"]:
                (root / name).chmod(0o755)
            env = {**os.environ, "PATH": f"{root}:{os.environ['PATH']}", "ROOT": str(root)}
            result = subprocess.run(["sh", str(PICKER)], env=env, capture_output=True, text=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("[○]", (root / "args2").read_text())
            self.assertIn("○ Idle", (root / "items2").read_text())
            self.assertIn("[!]", (root / "args3").read_text())
            self.assertIn("retained query", (root / "args3").read_text())
            self.assertEqual((root / "selected").read_text(), "%7\n")


if __name__ == "__main__":
    unittest.main()

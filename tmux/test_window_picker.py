"""Exercise the marked-window picker without touching the live tmux server."""
import os
from pathlib import Path
import shutil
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
if [ "$call" -lt 4 ]; then printf '\\nright\\n'; else printf '\\n\\n%%1\\tDemo:1 ● Running\\n'; fi
""")
            tmux.chmod(0o755)
            fzf.chmod(0o755)
            env = {**os.environ, "PATH": f"{root}:{os.environ['PATH']}",
                   "PICKER_CALLS": str(root / "calls"), "PICKER_ROOT": str(root),
                   "PICKER_SELECTION": str(root / "selection")}
            result = subprocess.run(["sh", str(PICKER)], env=env, capture_output=True, text=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((root / "selection").read_text(), "%1\n")
            self.assertIn("[?]", (root / "args2").read_text())
            self.assertIn("[!]", (root / "args1").read_text())
            self.assertIn("--ansi", (root / "args1").read_text())
            first = (root / "items1").read_text()
            self.assertIn("\x1b[31mDemo:7 ! Error\x1b[0m", first)
            self.assertIn("! Unknown", first)
            self.assertIn("! Legacy", first)
            self.assertIn("Demo:13 ! Failed", first)
            self.assertNotIn("Stale", first)
            self.assertNotIn("Shell", first)
            self.assertIn("! Stale", (root / "items4").read_text())
            self.assertNotIn("Error", (root / "items4").read_text())

            self.assertIn("? Review", (root / "items2").read_text())
            self.assertNotIn("● Running", (root / "items3").read_text())
            self.assertNotIn("Hidden", (root / "items1").read_text())
            self.assertNotIn("Hidden", (root / "items3").read_text())
            self.assertRegex((root / "args3").read_text(), r"4\s+1\s+1\s+2\s+1\s+3")

    def test_failure_group_wraps_without_changing_exact_pane_target(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tmux").write_text("""#!/bin/sh
case "$1" in
  list-windows) printf '%%7\\tDemo:7 ! Error\\t! Error\\terror\\n%%8\\tDemo:8 ○ Idle\\t○ Idle\\tidle\\n%%9\\tDemo:9 ● Hidden\\t● Hidden\\texcluded\\n' ;;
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
            for call in (1, 2, 3):
                args = (root / f"args{call}").read_text().splitlines()
                header = args[args.index("--header") + 1:args.index("--prompt")]
                self.assertEqual(header[0].split(), ["1", "1", "1"])
                for marker in ("●", "?", "✓"):
                    self.assertNotIn(marker, header[1])
            self.assertIn("[◇ Unlisted]", (root / "args2").read_text())
            self.assertIn("Demo:9 ◇ Hidden", (root / "items2").read_text())
            self.assertNotIn("● Hidden", (root / "items2").read_text())
            self.assertIn("[!]", (root / "args3").read_text())
            self.assertIn("retained query", (root / "args3").read_text())
            self.assertEqual((root / "selected").read_text(), "%7\n")

    def test_sparse_groups_skip_empty_categories_and_refresh(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tmux").write_text("""#!/bin/sh
case "$1" in
  list-windows)
    if [ ! -f "$ROOT/calls" ]; then
      printf '%%1\\tDemo:1 ● Running\\t● Running\\trunning\\n'
    fi
    printf '%%2\\tDemo:2 ✓ Done\\t✓ Done\\tdone\\n%%3\\tDemo:3 ○ Idle\\t○ Idle\\tidle\\n' ;;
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
  1) printf '\\nright\\n' ;;
  2) printf '\\nleft\\n' ;;
  3) printf '\\n\\n%%2\\tDemo:2 ✓ Done\\n' ;;
  *) exit 1 ;;
esac
""")
            for name in ["tmux", "fzf"]:
                (root / name).chmod(0o755)
            env = {**os.environ, "PATH": f"{root}:{os.environ['PATH']}", "ROOT": str(root)}
            result = subprocess.run(["sh", str(PICKER)], env=env, capture_output=True, text=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            for call, marker, count in [(1, "✓", 3), (2, "○", 2), (3, "✓", 2)]:
                args = (root / f"args{call}").read_text().splitlines()
                header = args[args.index("--header") + 1:args.index("--prompt")]
                self.assertEqual(header[0].split(), ["1"] * count)
                self.assertIn(f"[{marker}]", header[1])
                self.assertNotIn("!", header[1])
                self.assertNotIn("?", header[1])
                self.assertTrue((root / f"items{call}").read_text())
            self.assertEqual((root / "selected").read_text(), "%2\n")

    def test_real_fzf_matches_fuzzy_title_without_status_symbol(self):
        fzf = shutil.which("fzf")
        self.assertIsNotNone(fzf, "fzf must be installed to verify picker search")
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tmux").write_text("#!/bin/sh\nprintf '%%1\\tDemo:1 ● Running\\t● Running\\trunning\\n'\n")
            (root / "fzf").write_text("""#!/bin/sh
printf '%s\\0' "$@" > "$ROOT/args"
cat > "$ROOT/items"
exit 130
""")
            for name in ["tmux", "fzf"]:
                (root / name).chmod(0o755)
            env = {**os.environ, "PATH": f"{root}:{os.environ['PATH']}", "ROOT": str(root),
                   "FZF_DEFAULT_OPTS": "", "FZF_DEFAULT_OPTS_FILE": ""}
            result = subprocess.run(["sh", str(PICKER)], env=env, capture_output=True, text=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            args = (root / "args").read_text().rstrip("\0").split("\0")
            for query in ["Running", "rng", "%1"]:
                with self.subTest(query=query):
                    result = subprocess.run(
                        [fzf, *args, "--filter", query], input=(root / "items").read_text(),
                        env=env, capture_output=True, text=True, timeout=5)
                    self.assertEqual(result.returncode, 1 if query == "%1" else 0, result.stderr)
                    if query != "%1":
                        self.assertIn("%1\tDemo:1 ● Running", result.stdout)

    def test_later_between_working_and_idle_with_bluegray_color(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tmux").write_text("""#!/bin/sh
case "$1" in
 list-windows) printf '%%1\\tDemo:1 ● Work\\t● Work\\trunning\\n%%2\\tDemo:2 ◷ Later\\t◷ Later\\tlater\\n%%3\\tDemo:3 ○ Idle\\t○ Idle\\tidle\\n%%4\\tDemo:4 ◷ Failed\\t◷ Failed\\terror\\n%%5\\tDemo:5 ◷ Hidden\\t◷ Hidden\\texcluded\\n' ;;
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
if [ "$call" -lt 4 ]; then printf 'retained\\nright\\n'; else printf 'retained\\n\\n%%3\\tDemo:3 ○ Idle\\n'; fi
""")
            for name in ["tmux", "fzf"]:
                (root / name).chmod(0o755)
            env = {**os.environ, "PATH": f"{root}:{os.environ['PATH']}", "ROOT": str(root)}
            result = subprocess.run(["sh", str(PICKER)], env=env, capture_output=True, text=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            for call, marker in [(1, "!"), (2, "●"), (3, "◷"), (4, "○")]:
                self.assertIn(f"[{marker}]", (root / f"args{call}").read_text())
            later = (root / "items3").read_text()
            self.assertIn("\x1b[38;2;156;175;192mDemo:2 ◷ Later\x1b[0m", later)
            self.assertNotIn("Failed", later)
            self.assertNotIn("Hidden", later)
            self.assertIn("Demo:4 ! Failed", (root / "items1").read_text())
            self.assertIn("retained", (root / "args4").read_text())
            self.assertEqual((root / "selected").read_text(), "%3\n")

    def test_no_marked_windows_exits_without_opening_fzf(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tmux").write_text("#!/bin/sh\nprintf '%%1\\tDemo:1 Shell\\tShell\\tnone\\n'\n")
            (root / "fzf").write_text("#!/bin/sh\ntouch \"$ROOT/fzf-called\"\nexit 1\n")
            for name in ["tmux", "fzf"]:
                (root / name).chmod(0o755)
            env = {**os.environ, "PATH": f"{root}:{os.environ['PATH']}", "ROOT": str(root)}
            result = subprocess.run(["sh", str(PICKER)], env=env, capture_output=True, text=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertFalse((root / "fzf-called").exists())


if __name__ == "__main__":
    unittest.main()

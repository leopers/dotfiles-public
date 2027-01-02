"""Offline tests for the Zsh launcher; tmux is replaced by a recording stub."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

LAUNCHER = Path(__file__).resolve().parents[1] / "shell/workspace.zsh"

@unittest.skipUnless(shutil.which("zsh") and shutil.which("shasum"), "requires Zsh and shasum")
class WorkspaceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.log = self.root / "tmux.jsonl"
        self.env = dict(os.environ, PATH=str(self.bin) + os.pathsep + os.environ["PATH"],
                        WORKSPACE_TEST_LOG=str(self.log))
        self.env.pop("TMUX", None)
        self.env.pop("TMUX_PANE", None)
        stub = self.bin / "tmux"
        stub.write_text("""#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
args = sys.argv[1:]
log = Path(os.environ["WORKSPACE_TEST_LOG"])
with log.open("a") as out:
    out.write(json.dumps(args) + "\\n")
if args[0] == "has-session":
    sys.exit(0 if os.environ.get("TEST_EXISTING") else 1)
if args[0] == "new-session":
    print("%1")
if args[0] == "split-window":
    if os.environ.get("TEST_SPLIT_FAILURE"):
        sys.exit(1)
    print("%2")
""")
        stub.chmod(0o755)
        for name in ("nvim", "codex"):
            exe = self.bin / name
            exe.write_text("#!/bin/sh\nexit 0\n")
            exe.chmod(0o755)
        self.project = self.root / "project with 'spaces'"
        self.project.mkdir()

    def launch(self, path=None, **extra):
        self.log.unlink(missing_ok=True)
        return subprocess.run(
            ["zsh", "-f", "-c", 'source "$1"; dev "$2"', "zsh",
             str(LAUNCHER), str(path or self.project)],
            env=dict(self.env, **extra), capture_output=True, text=True,
        )

    def calls(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()]

    def test_create_and_tag(self):
        result = self.launch()
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.calls()
        self.assertEqual([x[0] for x in calls],
                         ["has-session", "new-session", "split-window", "set-option", "attach-session"])
        self.assertIn(str(self.project), calls[1])
        self.assertEqual(calls[1][-4:], ["env", "NVIM_APPNAME=nvim-dev", str(self.bin / "nvim"), "."])
        self.assertEqual(calls[2][-2:], ["env", str(self.bin / "codex")])
        self.assertEqual(calls[3], ["set-option", "-p", "-t", "%2", "@nvim_dev_codex_root", str(self.project)])
        self.assertEqual(calls[0][-1], calls[-1][-1])

    def test_resume_and_switch_inside_tmux(self):
        result = self.launch(TEST_EXISTING="1", TMUX="test")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([x[0] for x in self.calls()], ["has-session", "switch-client"])

    def test_git_subdirectory_has_same_identity(self):
        if not shutil.which("git"):
            self.skipTest("requires git")
        subprocess.run(["git", "init", "-q", str(self.project)], check=True)
        sub = self.project / "src"
        sub.mkdir()
        self.assertEqual(self.launch().returncode, 0)
        first = self.calls()[0][-1]
        self.assertEqual(self.launch(sub).returncode, 0)
        self.assertEqual(first, self.calls()[0][-1])
        self.assertIn(str(self.project), self.calls()[1])

    def test_duplicate_basename_distinguished(self):
        other = self.root / "elsewhere" / self.project.name
        other.mkdir(parents=True)
        self.assertEqual(self.launch().returncode, 0)
        first = self.calls()[0][-1]
        self.assertEqual(self.launch(other).returncode, 0)
        self.assertNotEqual(first, self.calls()[0][-1])

    def test_split_failure_keeps_editor(self):
        result = self.launch(TEST_SPLIT_FAILURE="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Codex pane could not be opened", result.stderr)
        self.assertEqual([x[0] for x in self.calls()],
                         ["has-session", "new-session", "split-window", "attach-session"])

    def test_nonexistent_directory(self):
        result = self.launch(self.root / "absent")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.log.exists())

if __name__ == "__main__":
    unittest.main()

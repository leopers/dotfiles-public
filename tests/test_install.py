import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[1]

class InstallTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.home=Path(self.temp.name).resolve()
        self.env=dict(os.environ,HOME=str(self.home),XDG_CONFIG_HOME=str(self.home/'config'),XDG_DATA_HOME=str(self.home/'data'))
        self.dest=self.home/'config/nvim-dev/init.lua'
    def tearDown(self):
        self.temp.cleanup()
    def invoke(self,script,*args):
        return subprocess.run([sys.executable,str(ROOT/script),*args],env=self.env,capture_output=True,text=True,check=True)
    def test_preview_is_read_only(self):
        self.invoke('restore-config.py','--editor-only')
        self.assertFalse(self.dest.exists())
    def test_apply_and_backups(self):
        self.invoke('restore-config.py','--apply','--editor-only')
        self.assertEqual(self.dest.read_bytes(),(ROOT/'config/nvim-dev/init.lua').read_bytes())
        self.assertFalse((self.home/'config/tmux/tmux.conf').exists())
        self.assertFalse((self.home/'.zshrc').exists())
        self.dest.write_text('personal configuration')
        with self.assertRaises(subprocess.CalledProcessError):
            self.invoke('restore-config.py','--apply','--editor-only')
        self.assertEqual(self.dest.read_text(),'personal configuration')
        self.invoke('restore-config.py','--apply','--replace','--editor-only')
        self.assertEqual(self.dest.read_bytes(),(ROOT/'config/nvim-dev/init.lua').read_bytes())
        self.assertTrue(any(p.read_text()=='personal configuration' for p in self.dest.parent.glob('init.lua.pre-dotfiles-*')))
    def test_runtime_preview(self):
        self.invoke('restore-runtimes.py')
        self.assertFalse((self.home/'data').exists())
    def test_symlink_refusal(self):
        self.dest.parent.mkdir(parents=True)
        other=self.home/'private';other.write_text('untouched')
        self.dest.symlink_to(other)
        r=subprocess.run([sys.executable,str(ROOT/'restore-config.py'),'--apply','--replace','--editor-only'],env=self.env,capture_output=True,text=True)
        self.assertNotEqual(r.returncode,0)
        self.assertEqual(other.read_text(),'untouched')

if __name__=='__main__':unittest.main()

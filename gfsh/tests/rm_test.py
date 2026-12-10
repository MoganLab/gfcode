"""Isolated operand and failure tests; never touch the desktop trash."""
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'liii/gfsh/builtin'))
from recycle import main


class TrashTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(temp.name)
        self.trash = Path('trash')
        self.trash.mkdir()

    def move(self, path):
        path.rename(self.trash / path.name)

    def test_multiple_and_options(self):
        Path('-a').touch()
        Path('dir').mkdir()
        Path('dir/child').touch()
        self.assertNotEqual(main(['dir'], self.move), 0)
        self.assertEqual(main(['-rf', '--', '-a', 'absent', 'dir'], self.move), 0)
        self.assertTrue(Path('trash/dir/child').is_file())
        self.assertTrue(Path('trash/-a').is_file())

    @unittest.skipIf(os.name == 'nt', 'POSIX executable PATH fixture')
    def test_gfsh_dispatch(self):
        import shutil
        import subprocess
        gf = shutil.which('gf')
        if not gf:
            self.skipTest('gf not installed')
        sentinel = Path.cwd() / 'external-rm-ran'
        shim = Path('rm')
        shim.write_text('#!/bin/sh\ntouch "$SENTINEL"\nexit 77\n')
        shim.chmod(0o755)
        env = dict(os.environ, PATH=str(Path.cwd()) + ':' + os.environ['PATH'],
                   SENTINEL=str(sentinel))
        root = Path(__file__).resolve().parents[2]
        for command in ('rm -f', 'command -p rm -f', 'rm -f | cat', 'echo $(rm -f)'):
            subprocess.run([gf, 'sh', '-c', command], cwd=root, env=env, check=True)
        self.assertFalse(sentinel.exists())

    def test_force_only_suppresses_missing(self):
        Path('file').write_text('original')
        fail = Mock(side_effect=FileNotFoundError('backend unavailable'))
        self.assertEqual(main(['-f', 'missing'], fail), 0)
        self.assertNotEqual(main(['missing'], fail), 0)
        self.assertNotEqual(main(['-f', 'file'], fail), 0)
        self.assertEqual(Path('file').read_text(), 'original')
        fail.assert_called_once()

    @unittest.skipUnless(sys.platform == 'win32' and os.getenv('GITHUB_ACTIONS') == 'true',
                         'only use the real Windows bin on a disposable runner')
    def test_windows_recycle_bin(self):
        import subprocess
        import uuid
        name = 'gfsh-1372-' + uuid.uuid4().hex
        Path(name).write_text(name)
        self.assertEqual(main([name]), 0)
        items = subprocess.check_output([
            'powershell.exe', '-NoProfile', '-NonInteractive', '-Command',
            '(New-Object -ComObject Shell.Application).NameSpace(10).Items() | '
            'ForEach-Object { $_.Name }'], text=True)
        self.assertIn(name, items.splitlines())

    @unittest.skipUnless(sys.platform.startswith('linux') and os.getenv('GFSH_TEST_DESKTOP_TRASH') == '1',
                         'requires a trash-capable mount; enabled on the Ubuntu VM')
    def test_linux_recycle_bin(self):
        # Use a same-volume private data home, not the runner's desktop trash.
        from unittest.mock import patch
        from urllib.parse import unquote
        data = Path.cwd() / 'xdg'
        data.mkdir()
        file = Path.cwd() / 'name with spaces'
        with patch.dict(os.environ, XDG_DATA_HOME=str(data)):
            for content in ('first', 'second'):
                file.write_text(content)
                self.assertEqual(main([str(file)]), 0)
        entries = list((data / 'Trash/files').iterdir())
        self.assertEqual(sorted(x.read_text() for x in entries), ['first', 'second'])
        for entry in entries:
            info = data / 'Trash/info' / (entry.name + '.trashinfo')
            self.assertIn('Path=' + str(file), unquote(info.read_text()).splitlines())

    def test_links(self):
        Path('dir').mkdir()
        try:
            Path('link').symlink_to('dir', target_is_directory=True)
            Path('dangling').symlink_to('absent')
        except OSError as e:
            self.skipTest(str(e))
        self.assertEqual(main(['link', 'dangling'], self.move), 0)
        self.assertTrue(Path('dir').is_dir())
        self.assertTrue(Path('trash/link').is_symlink())
        self.assertTrue(Path('trash/dangling').is_symlink())


if __name__ == '__main__':
    unittest.main()

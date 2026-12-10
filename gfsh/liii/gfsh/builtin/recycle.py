"""gfsh rm worker. Only the OS trash operation is allowed to mutate a path."""
import os
from pathlib import Path
import stat
import subprocess
import sys


def recycle(path):
    if sys.platform == 'darwin':
        subprocess.run(['/usr/bin/trash', '-s', str(path)], check=True)
    elif sys.platform.startswith('linux'):
        # A file: URI prevents GIO from interpreting filename bytes as URI syntax.
        subprocess.run(['/usr/bin/gio', 'trash', '--', path.as_uri()], check=True)
    elif sys.platform == 'win32':
        # Qt's Windows IFileOperation progress sink vetoes a permanent delete
        # in PreDeleteItem. Do not substitute SHFileOperation or Remove-Item.
        from PySide6.QtCore import QFile, qVersion
        if tuple(map(int, qVersion().split('.')[:2])) < (6, 8):
            raise OSError('recycling requires PySide6 with Qt >= 6.8')
        if not QFile(str(path)).moveToTrash():
            raise OSError('Windows Recycle Bin refused the item')
    else:
        raise OSError('no safe trash backend for this platform')


def trash_one(name, recursive, force, move):
    # Check the raw final component before pathlib removes trailing dots.
    tail = os.path.basename(name.rstrip('/\\' if os.name == 'nt' else '/'))
    if not tail or tail in ('.', '..') or '\0' in name:
        raise ValueError('refusing empty, root, dot or dot-dot operand')
    path = Path(name).absolute()  # never resolve a symlink or collapse ..
    if os.name == 'nt' and (path.is_reserved() or ':' in path.as_posix()[2:]
                            or path.drive.startswith('\\\\') or tail.endswith((' ', '.'))):
        raise ValueError('refusing device, network or ambiguous Windows path')
    if path == path.parent:
        raise ValueError('refusing a filesystem root')
    try:
        info = path.lstat()
    except FileNotFoundError:
        if force:
            return
        raise
    if stat.S_ISDIR(info.st_mode) and not recursive:
        raise IsADirectoryError('directory requires -r')
    move(path)


def main(args, move=recycle):
    recursive = force = False
    paths = []
    options = True
    for arg in args:
        if options and arg == '--':
            options = False
        elif options and arg.startswith('-') and arg != '-':
            if any(c not in 'rf' for c in arg[1:]):
                print(f'rm: unsupported option: {arg}', file=sys.stderr)
                return 2
            recursive |= 'r' in arg
            force |= 'f' in arg
        else:
            paths.append(arg)
    if not paths and not force:
        print('rm: missing operand', file=sys.stderr)
        return 1
    status = 0
    for name in paths:
        try:
            trash_one(name, recursive, force, move)
        except (OSError, ImportError, ValueError, subprocess.SubprocessError) as e:
            print(f'rm: {name}: {e}', file=sys.stderr)
            status = 1
    return status


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

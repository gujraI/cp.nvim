#!/usr/bin/env python3
"""Format staged Lua blobs while preserving unstaged changes."""
import os
import shutil
import subprocess
import sys


def git(*args, input=None):
    return subprocess.run(['git', *args], input=input, stdout=subprocess.PIPE, check=True).stdout


def main():
    entries = git('diff', '--cached', '--name-only', '--diff-filter=ACMR', '-z').split(b'\0')
    updates = []
    checked_stylua = False
    for raw_path in entries:
        if not raw_path or not raw_path.endswith(b'.lua'):
            continue
        path = os.fsdecode(raw_path)
        # The generated table is maintained as data rather than formatted source.
        if path == 'lua/cp/primitives/html/entities.lua':
            continue
        if not checked_stylua:
            if not shutil.which('stylua'):
                print('pre-commit: StyLua is required to format staged Lua files; install it and retry.', file=sys.stderr)
                return 1
            checked_stylua = True
        record = git('ls-files', '--stage', '-z', '--', path).split(b'\0', 1)[0]
        header, _ = record.split(b'\t', 1)
        mode, oid, stage = header.split(b' ')
        if stage != b'0' or mode not in (b'100644', b'100755'):
            continue
        original = git('cat-file', 'blob', os.fsdecode(oid))
        result = subprocess.run(
            ['stylua', '--stdin-filepath', path, '-'], input=original, stdout=subprocess.PIPE
        )
        if result.returncode:
            return result.returncode
        if original != result.stdout:
            updates.append((path, mode, original, result.stdout))

    for path, mode, original, formatted in updates:
        oid = git('hash-object', '-w', '--stdin', input=formatted).strip()
        # Only refresh the working file when it contains exactly the staged version.
        try:
            with open(path, 'rb') as file:
                unchanged = file.read() == original
        except FileNotFoundError:
            unchanged = False
        git('update-index', '--cacheinfo', os.fsdecode(mode), os.fsdecode(oid), path)
        if unchanged:
            with open(path, 'wb') as file:
                file.write(formatted)
        print(f'pre-commit: formatted {path}')
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, subprocess.CalledProcessError) as error:
        print(f'pre-commit: {error}', file=sys.stderr)
        sys.exit(1)

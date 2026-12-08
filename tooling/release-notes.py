#!/usr/bin/env python3
"""Print the GitHub release notes for a version from CHANGELOG.md."""
from pathlib import Path
import re
import sys

INSTALL = ('New installation? Download the Bundled ZIP and extract it into the game directory. '
           'Already have UE4SS? Use the smaller mod-only ZIP to keep your loader settings. '
           'See the README for details.')


def notes(version, changelog=Path(__file__).resolve().parent.parent / 'CHANGELOG.md'):
    text = Path(changelog).read_text(encoding='utf-8')
    match = re.search(rf'^## {re.escape(version)}(?: |$).*?\n(.*?)(?=^## |\Z)', text, re.S | re.M)
    if not match or not match.group(1).strip():
        raise SystemExit(f'CHANGELOG.md has no section for {version}')
    return match.group(1).strip() + '\n\n' + INSTALL + '\n'


if __name__ == '__main__':
    sys.stdout.write(notes(sys.argv[1]))

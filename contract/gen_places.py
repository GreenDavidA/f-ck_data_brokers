"""Regenerate the embedded place keys and names in Places.swift from laws.PLACES.

The app offers the CLI's place keys as a picker (D4) without running the
tool. This script is the only writer of the two arrays: run it after an
upstream sync that touches laws.PLACES, then re-run the suites.

Run from the repo root:  python3 contract/gen_places.py
Check only (no write):    python3 contract/gen_places.py --check
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'src'))

from fuck_data_brokers import laws  # noqa: E402

PLACES_SWIFT = ROOT / 'macos' / 'Sources' / 'FDBApp' / 'Places.swift'


def expected_keys_block() -> str:
    return "    static let keys: [String] = [\n" + "".join(
        f'        "{key}",\n' for key in laws.PLACES) + "    ]"


def expected_names_block() -> str:
    lines = [f'        "{key}": "{name}",' for key, (name, _law) in laws.PLACES.items()]
    return "    static let names: [String: String] = [\n" + "\n".join(lines) + "\n    ]"


def regenerate(text: str) -> str:
    text, n = re.subn(r"    static let keys: \[String\] = \[.*?\n    \]",
                      lambda _m: expected_keys_block(), text, count=1, flags=re.S)
    assert n == 1, 'keys block not found in Places.swift'
    text, n = re.subn(r"    static let names: \[String: String\] = \[.*?\n    \]",
                      lambda _m: expected_names_block(), text, count=1, flags=re.S)
    assert n == 1, 'names block not found in Places.swift'
    return text


def main() -> int:
    text = PLACES_SWIFT.read_text(encoding='utf-8')
    updated = regenerate(text)
    if '--check' in sys.argv:
        if updated != text:
            print('Places.swift is stale: run python3 contract/gen_places.py')
            return 1
        print('Places.swift matches laws.PLACES')
        return 0
    PLACES_SWIFT.write_text(updated, encoding='utf-8')
    print(f'regenerated Places.swift from laws.PLACES ({len(laws.PLACES)} places)')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())

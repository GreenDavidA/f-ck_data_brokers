"""Deterministic drift check for a sync, after `git fetch upstream`.

No agent judgment: every check is a byte comparison or a test suite that
already exists. Run from the repo root:

    python3 scripts/check-drift.py

Checks, in order:

1. Isolation — `src/` is byte-identical to upstream/main, and `tests/`
   only adds files. No upstream file is modified, ever.
2. Contract — regenerating contract/commands.json from the CLI source
   gives the committed bytes.
3. Generated data — Places.swift matches laws.PLACES (gen_places --check).
4. Pin suites — the Python tests that pin the app's embedded copies of
   CLI data (places, kinds, screen prompt order, contract shape).
5. Mixed assertions — no XCTest assertion inside a Swift Testing file
   (and no #expect inside an XCTestCase): a failing assertion across
   frameworks silently passes.

Exit code 0 means clean. Anything else names the check that failed.
The check restores any file it regenerated, so it leaves the tree as found.
"""

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def run(arguments, **kwargs):
    return subprocess.run(arguments, cwd=ROOT, capture_output=True, text=True, **kwargs)


def git(*arguments):
    done = run(['git', *arguments])
    if done.returncode:
        raise RuntimeError(f'git {arguments[0]} failed: {done.stderr.strip()}')
    return done.stdout


def check_isolation() -> bool:
    if run(['git', 'rev-parse', '--verify', '--quiet', 'upstream/main']).returncode:
        print('FAIL isolation: no upstream/main ref — run `git fetch upstream` first')
        return False
    src = run(['git', 'diff', '--name-only', 'upstream/main..HEAD', '--', 'src/']).stdout.strip()
    if src:
        print('FAIL isolation: src/ differs from upstream/main:\n' + src)
        return False
    tests = run(['git', 'diff', '--name-status', 'upstream/main..HEAD', '--', 'tests/']).stdout
    bad = [line for line in tests.splitlines() if line and not line.startswith('A\t')]
    if bad:
        print('FAIL isolation: tests/ has a modification or deletion:\n' + '\n'.join(bad))
        return False
    print('PASS isolation: src/ matches upstream/main; tests/ only adds files')
    return True


def check_contract() -> bool:
    committed = run(['git', 'show', 'HEAD:contract/commands.json'])
    if committed.returncode:
        print('FAIL contract: contract/commands.json is not committed')
        return False
    done = run([sys.executable, 'contract/extract.py'])
    if done.returncode:
        print('FAIL contract: extract.py failed:\n' + done.stderr.strip())
        return False
    regenerated = (ROOT / 'contract' / 'commands.json').read_bytes()
    if regenerated != committed.stdout.encode():
        (ROOT / 'contract' / 'commands.json').write_bytes(committed.stdout.encode())
        print('FAIL contract: committed commands.json is stale — run python3 contract/extract.py')
        return False
    print('PASS contract: commands.json matches the CLI source')
    return True


def check_places() -> bool:
    done = run([sys.executable, 'contract/gen_places.py', '--check'])
    print(done.stdout.strip())
    if done.returncode:
        print('FAIL places: Places.swift does not match laws.PLACES')
        return False
    print('PASS places')
    return True


def check_pin_suites() -> bool:
    done = run([sys.executable, '-m', 'unittest',
                'tests.test_macos_places', 'tests.test_macos_kinds',
                'tests.test_macos_screens', 'tests.test_contract'])
    if done.returncode:
        print('FAIL pin suites:\n' + done.stderr.strip().splitlines()[-1] if done.stderr else 'FAIL pin suites')
        return False
    print('PASS pin suites (places, kinds, screens, contract)')
    return True


def check_mixed_assertions() -> bool:
    import re
    bad = []
    for path in sorted((ROOT / 'macos' / 'Tests' / 'FDBAppTests').glob('*.swift')):
        code = '\n'.join(line for line in path.read_text().splitlines()
                         if not line.lstrip().startswith('//'))
        if 'import Testing' in code and re.search(r'\bXCTAssert', code):
            bad.append(f'{path.name}: XCTest assertion in a Swift Testing file')
        if 'import XCTest' in code and '#expect' in code:
            bad.append(f'{path.name}: #expect in an XCTest file')
    if bad:
        print('FAIL mixed assertions:\n' + '\n'.join(bad))
        return False
    print('PASS mixed assertions: Swift Testing and XCTest files stay separate')
    return True


def main() -> int:
    checks = [check_isolation, check_contract, check_places, check_pin_suites,
              check_mixed_assertions]
    results = []
    for check in checks:
        try:
            results.append(check())
        except Exception as problem:  # a broken check is a failed check
            print(f'FAIL {check.__name__}: {problem}')
            results.append(False)
    print('DRIFT CHECK: ' + ('CLEAN' if all(results) else 'DRIFT FOUND'))
    return 0 if all(results) else 1


if __name__ == '__main__':
    raise SystemExit(main())

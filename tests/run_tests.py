"""Run the installable addon suites and verify both release ZIP formats."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / 'WhoWho'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--runner', type=Path,
                    default=ROOT / 'node_modules/fengari-node-cli/src/lua-cli.js')
parser.add_argument('--jobs', type=int, default=os.cpu_count() or 1,
                    help='parallel suites (1 = sequential)')
parser.add_argument('--zip', action='store_true', help='run ZIP checks even with filters')
parser.add_argument('filters', nargs='*', help='run only suites whose file name contains one')
args = parser.parse_args()
runner = args.runner.resolve()
node = shutil.which('node')
if not runner.is_file() or not node:
    parser.error('Node.js and Fengari are required. Run npm ci first.')
if args.jobs < 1:
    parser.error('--jobs must be at least 1')

env = dict(os.environ, WHOWHO_ADDON_ROOT=str(ADDON),
           WHOWHO_PREVIEW_TOC=(ADDON / 'WhoWho.toc').read_text(encoding='utf-8'))
suites = sorted((ROOT / 'tests/addon').glob('*_spec.lua'))
if not suites:
    sys.exit('No addon suites found')
suites.append(ROOT / 'tests/data/address_book.lua')
if args.filters:
    suites = [s for s in suites if any(f in s.name for f in args.filters)]
    if not suites:
        sys.exit('No suites match the filters')
markers = {
    'manual_spec.lua': r'manual address book: [1-9]\d* checks passed',
    'address_book.lua': r'address book: [1-9]\d* checks passed',
    'model_spec.lua': r'RESULT pure-model [1-9]\d* passed 0 failed',
}


def run_suite(path):
    """Run one suite; return (ok, last line, result)."""
    result = subprocess.run([node, str(runner), str(path), '.'], cwd=ROOT, env=env,
                            capture_output=True, encoding='utf-8', errors='replace')
    marker = markers.get(path.name, r'RESULT .+ passed\b.*')
    lines = result.stdout.rstrip().splitlines()
    ok = not (result.returncode != 0 or result.stderr.strip()
              or re.search(r'^FAIL\b', result.stdout, re.MULTILINE)
              or not lines or not re.fullmatch(marker, lines[-1]))
    return ok, (lines[-1] if lines else ''), result


with ThreadPoolExecutor(max_workers=args.jobs) as pool:
    outcomes = list(pool.map(run_suite, suites))  # suite order, not completion order
failed = []
for path, (ok, last, result) in zip(suites, outcomes):
    name = path.relative_to(ROOT)
    if ok:
        print(f'{name}: {last}')
        continue
    sys.stdout.write(result.stdout)
    sys.stderr.write(result.stderr)
    print(f'{name}: suite failed or completion marker was missing', file=sys.stderr)
    failed.append(name)
if failed:
    sys.exit(f'{len(failed)} suite(s) failed')

if not args.filters or args.zip:
    subprocess.run([sys.executable, 'tests/package_test.py'], cwd=ROOT, check=True)
    print(f'{len(suites)} addon suites and release ZIP checks passed.')
else:
    print(f'{len(suites)} addon suites passed (ZIP checks skipped; use --zip).')

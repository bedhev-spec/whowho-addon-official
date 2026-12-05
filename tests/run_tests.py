"""Run the installable addon suites and verify both release ZIP formats."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time


ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / 'WhoWho'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--runner', type=Path,
                    default=ROOT / 'node_modules/fengari-node-cli/src/lua-cli.js')
parser.add_argument('--jobs', type=int, default=os.cpu_count() or 1,
                    help='parallel suites (1 = sequential)')
parser.add_argument('--zip', action='store_true', help='run ZIP checks even with filters')
parser.add_argument('--shard', metavar='K/N',
                    help='run only shard K of N (size-balanced); ZIP checks run in shard 1')
parser.add_argument('--list', action='store_true', help='print the suites to run and exit')
parser.add_argument('filters', nargs='*', help='run only suites whose file name contains one')
args = parser.parse_args()
args.filters = [f for f in args.filters if f]
runner = args.runner.resolve()
node = shutil.which('node')
if not args.list and (not runner.is_file() or not node):
    parser.error('Node.js and Fengari are required. Run npm ci first.')
if args.jobs < 1:
    parser.error('--jobs must be at least 1')
shard = None
if args.shard is not None:
    m = re.fullmatch(r'(\d+)/(\d+)', args.shard)
    shard = (int(m[1]), int(m[2])) if m else None
    if not shard or not 1 <= shard[0] <= shard[1]:
        parser.error('--shard must be K/N with 1 <= K <= N')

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


def split_shards(paths, count):
    """Greedy size split: largest suite first into the lightest shard."""
    bins, totals = [[] for _ in range(count)], [0] * count
    for path in sorted(paths, key=lambda p: (-p.stat().st_size, p.name)):
        i = totals.index(min(totals))
        bins[i].append(path)
        totals[i] += path.stat().st_size
    return [sorted(b) for b in bins], totals


if shard:
    shards, shard_bytes = split_shards(suites, shard[1])
    flat = [p for b in shards for p in b]
    # Self-check: disjoint, complete, and independent of input order.
    assert sorted(flat) == sorted(suites) and len(set(flat)) == len(flat), 'shards must partition the suites'
    assert split_shards(suites[::-1], shard[1])[0] == shards, 'shards must not depend on input order'
    suites = shards[shard[0] - 1]
    if not suites:
        sys.exit(f'Shard {args.shard} has no suites')
if args.list:
    for path in suites:
        print(f'{path.relative_to(ROOT).as_posix()} {path.stat().st_size}')
    print(f'{len(suites)} suites, {sum(p.stat().st_size for p in suites)} bytes')
    sys.exit(0)
markers = {
    'manual_spec.lua': r'manual address book: [1-9]\d* checks passed',
    'address_book.lua': r'address book: [1-9]\d* checks passed',
    'model_spec.lua': r'RESULT pure-model [1-9]\d* passed 0 failed',
}


SUITE_TIMEOUT = 300


def run_suite(path):
    """Run one suite; return (ok, last line, result, seconds)."""
    start = time.monotonic()
    try:
        result = subprocess.run([node, str(runner), str(path), '.'], cwd=ROOT, env=env,
                                capture_output=True, encoding='utf-8', errors='replace',
                                timeout=SUITE_TIMEOUT)
    except subprocess.TimeoutExpired:
        result = subprocess.CompletedProcess([], 1, '', f'timed out after {SUITE_TIMEOUT}s')
    marker = markers.get(path.name, r'RESULT .+ passed\b.*')
    lines = result.stdout.rstrip().splitlines()
    ok = not (result.returncode != 0 or result.stderr.strip()
              or re.search(r'^FAIL\b', result.stdout, re.MULTILINE)
              or not lines or not re.fullmatch(marker, lines[-1]))
    return ok, (lines[-1] if lines else ''), result, time.monotonic() - start


with ThreadPoolExecutor(max_workers=max(1, min(args.jobs, len(suites)))) as pool:
    outcomes = list(pool.map(run_suite, suites))  # suite order, not completion order
failed = []
for path, (ok, last, result, seconds) in zip(suites, outcomes):
    name = path.relative_to(ROOT)
    if ok:
        print(f'{name} ({seconds:.1f} s): {last}')
        continue
    print(f'{name}: suite failed or completion marker was missing', flush=True)
    sys.stdout.write(result.stdout + result.stderr)
    sys.stdout.flush()
    failed.append(name)
if failed:
    sys.exit(f'{len(failed)} suite(s) failed: ' + ', '.join(str(n) for n in failed))

label = f'shard {args.shard}: ' if shard else ''
if (not args.filters or args.zip) and (not shard or shard[0] == 1):
    subprocess.run([sys.executable, 'tests/package_test.py'], cwd=ROOT, check=True)
    print(f'{label}{len(suites)} addon suites and release ZIP checks passed.')
elif shard and shard[0] > 1:
    print(f'{label}{len(suites)} addon suites passed (ZIP checks run in shard 1).')
else:
    print(f'{label}{len(suites)} addon suites passed (ZIP checks skipped; use --zip).')

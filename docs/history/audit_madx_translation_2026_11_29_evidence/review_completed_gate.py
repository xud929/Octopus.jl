"""Summarize the completed gate, retaining broken checks and CUDA exclusions."""
from pathlib import Path
import datetime as dt
import hashlib
import json
import re
import sys

repo = Path('/cfs/ad/dxu/Library/Julia/Octopus')
gate = repo/'docs/history/audit_madx_translation_2026_11_29_evidence'/sys.argv[1]
r = json.loads((gate/'receipt.json').read_text())
assert r['completed'] and r['passed']
raw = (gate/'transcript.txt').read_text()
clean = re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]', '', raw)
lines = clean.splitlines()
summaries = []
for i, line in enumerate(lines[:-1]):
    if not line.startswith('Test Summary:') or '|' not in line:
        continue
    columns = line.split('|', 1)[1].split()
    if not columns or columns[-1] != 'Time':
        continue
    row = lines[i+1]
    if '|' not in row:
        continue
    title, values = row.rsplit('|', 1)
    values = values.split()
    try:
        counts = {name: int(values[j]) for j, name in enumerate(columns[:-1])}
    except (ValueError, IndexError):
        continue
    summaries.append(dict(title=title.strip(), **counts))
broken = [row for row in summaries if row.get('Broken', 0)]
assert not any(row.get('Fail', 0) or row.get('Error', 0) for row in summaries)
scripts = []
for match in re.finditer(r'^\s+((?:profiling|validation)/[^\n:]+\.jl): exit (-?\d+), ([0-9.]+) s$', clean, re.M):
    scripts.append(dict(path=match[1], exit_code=int(match[2]), seconds=float(match[3])))
arm = re.search(r'CUDA arm: (\d+) scripts, (\d+) at a time', clean)
assert arm and len(scripts) == int(arm[1]) and all(s['exit_code'] == 0 for s in scripts)
exclusions = [line.strip() for line in lines if ': excluded -- ' in line]
observations = [line for line in lines if re.search(
    r'LANE SKIP|NO CUDA DEVICE|not exercised|did not run|not run:|\bskip(?:ped)?\b|excluded --', line, re.I)]
summary = dict(recorded_utc=dt.datetime.now(dt.timezone.utc).isoformat(),
    gate_passed=r['passed'], lane=r['lane'], threads=r['threads'],
    elapsed_seconds=r['elapsed_seconds'], inputs_unchanged=r['inputs_unchanged'],
    cuda_arm_executed=r['cuda_arm_executed'], cuda_scripts=scripts,
    cuda_parallelism=int(arm[2]), cuda_exclusions=exclusions,
    broken_or_explicit_skip_summaries=broken,
    existing_broken_and_skip_explanation={
        'Misalignment maps': 'two pre-existing @test_broken inactive misalign_convention refusal checks',
        'Machine description: every registered kind expands through @elements, derived from the registry':
            'one pre-existing @test_skip: line example built by the separate lattice testset, not example params'},
    raw_skip_observations=observations, observed_summary_rows=len(summaries),
    transcript_sha256=hashlib.sha256((gate/'transcript.txt').read_bytes()).hexdigest(),
    unverified_campaign_domains=[
        'full-machine CUDA/MPI acceptance', 'unbounded arbitrary field configurations',
        'PTC models/flags beyond the pinned reference configuration',
        'cavity fringe/radial Bessel extensions and new-map reference-energy changes',
        'new radiation/stochastic physics and other-code translators',
        'native cosc second differentiation and non-Float64 survey',
        'attribution/removal of the measured residual initial ESR preparation allocation'])
output = gate/'reviewed_summary.json'
with output.open('x') as stream:
    json.dump(summary, stream, indent=2, sort_keys=True)
    stream.write('\n')
print(json.dumps({key:value for key,value in summary.items() if key not in ('raw_skip_observations','cuda_scripts')}, indent=2))

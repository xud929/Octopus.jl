"""Read-only final acceptance check and commit-message preparation."""
from pathlib import Path
import hashlib
import json
import sys

repo = Path('/cfs/ad/dxu/Library/Julia/Octopus')
gate = repo/'docs/history/audit_madx_translation_2026_11_29_evidence'/sys.argv[1]
r = json.loads((gate/'receipt.json').read_text())
assert all(r.get(k) is True for k in ('completed', 'passed', 'inputs_unchanged',
    'driver_unchanged', 'cuda_arm_executed', 'pkg_test_reported_pass')), r
assert r['exit_code'] == 0 and r['cuda_preflight_exit_code'] == 0 and not r['cuda_arm_skipped']
f = json.loads((gate/'input_fingerprint.json').read_text())
for row in f['files']:
    p = repo/row['path']
    assert p.is_file() and hashlib.sha256(p.read_bytes()).hexdigest() == row['sha256'], row['path']
message = f'''feat(madx): translate source lattices into native julia

Add the standalone MAD-X parser, explicit untranslated workflow diagnostics,
native Julia emission and source-backed field/reference conversions. Add
PTC-consistent finite-length corrector, RF and crab models with derivations,
metadata and contracts. Bound large host lattice plans while retaining
precision, aliasing, callback order, particle IDs and worker semantics.

Preserve pinned PTC source/emitted comparisons for 51 configurations,
independent survey/Taylor/Twiss/tracking oracles, live random field retunes,
negative controls, scoped neighbour audits and reproducible evidence.
Document incomplete/unstable inputs and remaining preparation allocation.

Gate: {sys.argv[1]}, full Pkg.test at four threads, CUDA active on RTX 4500
Ada, exit 0; elapsed {r['elapsed_seconds']:.3f}s. Fingerprinted inputs and
runner unchanged. Receipt and transcript:
{gate.relative_to(repo)}/receipt.json
{gate.relative_to(repo)}/transcript.txt
Targeted metadata/configuration/backend/device-IR and public-machine checks
are recorded in the indexed campaign reports. No push performed.
'''
Path('/tmp/octopus-madx-final-commit-message.txt').write_text(message)
print(json.dumps(dict(gate=str(gate.relative_to(repo)), passed=r['passed'],
    lane=r['lane'], threads=r['threads'], elapsed_seconds=r['elapsed_seconds'],
    skip_observations=r['skip_observations'], fingerprinted_files=len(f['files'])), indent=2))

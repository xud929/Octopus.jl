# U5 · Migration writer and rank layouts

75a205455ccd4447bd06695b8f302315

Read-only review at `ba3097e725c52963295a4dbda2a5ce83bc36cc9d`, Unix 1798820715–1798820797. `git rev-parse HEAD` and `git status -sb` confirmed a clean detached checkout at both ends. Python 3.13.14, one CPU thread, CUDA hidden.

## Writer checks

I read `validation/api_migration_preservation.jl:180–242,256–309,486–549,744–804` line by line. No writer defect surfaced. `store_arrays` at 197–204 writes each array’s Int64 length and bytes. `physical_state` at 231–236 separately records `local_n=length(b.rep)` and `global_n=b.n_global`. Lines 275 and 297 construct the two beams with global counts `n` and `n+128`. Lines 487–499 and 544–546 enumerate the beams separately at both endpoints on each rank. Repeat payloads at 511–528 have digests and distances only.

I checked the partition rule in `src/beam/Beam.jl:1410–1459`, `src/policies/Policies.jl:988–1007`, `src/tasks/strongstrong/interface.jl:1303` and `src/tasks/strongstrong/slicing.jl:765–769`. For the aligned cases below, substituting the outer chunk boundaries gives `floor((r+1)n/p) − floor(r n/p)` entries on rank `r`. The `n=4,p=8` grid in `test/suite/mpi.jl:121–131` permits zero-length partitions. Compare each component to its own endpoint’s local count.

## Reproduction and contrary controls

Run from the repository root.

```sh
python3 -B - <<'PY'
from pathlib import Path
import json, tarfile, tomllib
d = Path('docs/history')
with tarfile.open(next(d.glob('audit_api_migration_stage0*/corrections*/green_runs_records.tar.gz'))) as t:
    assert not any(m.name.endswith(('.bin','rank1.toml')) for m in t)
    old = [tomllib.load(t.extractfile(m)) for m in t if m.name.endswith('.toml')]
runs = json.loads((d/'deploy_migration_2026_12_30_evidence/records.json').read_text())
for run in runs.values():
    e = run['environment']
    assert (e['rank'], e['ranks']) == (0,1)
    for name,r in run['records'].items():
        for side in ('initial','final'):
            assert r[side+'_hashes'] == [run['raw'][name[:-5]+'_'+side+'_1.bin']]
for records in ([r for r in old if 'initial_hashes' in r],
                [r for v in runs.values() for r in v['records'].values()]):
    unequal = lost = 0
    for r in records:
        n = [b['particles'] for b in r['losses']]
        unequal += len(set(n)) > 1
        lost += n != [b['live'] for b in r['losses']]
        for side in ('initial','final'):
            assert len(r[side+'_hashes']) == len(n)
            assert [b['local_n'] for b in r[side+'_state']] == n
    print(len(records), unequal, lost)
for n,p in ((257,2),(385,2),(4,8)):
    print([(r+1)*n//p-r*n//p for r in range(p)])
PY
```

The stage-0 counts were `48 34 48` and step-9 counts were `16 0 16`. Using the first beam’s size for both would misjudge 34 records. Using survivors would misjudge all 64. The calculated partitions were `[128,129]`, `[192,193]` and `[0,1,0,1,0,1,0,1]`.

The stage-0 archive has no binary endpoints or rank-one TOMLs. Step 9 preserves the file digests and single-rank records. The partition checks are arithmetic predictions. I did not run MPI, CUDA, Julia or the suite under the review assignment. The coordinator owns the live shard and reader tests.

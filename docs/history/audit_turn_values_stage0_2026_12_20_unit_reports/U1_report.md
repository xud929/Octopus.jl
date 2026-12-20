# RV0 · Stage 0 preservation harness review

**Disposition.** Four leads were raised and addressed in the reviewed revision. No remaining blocker identified in scope. The API captures were still running at the time of review.

## Scope and provenance

Read every line of `validation/turn_value_fixtures.jl` (250 lines, SHA-256 `92806ffb70339dba317744e9a4ca56d6d92de42e2ee258f851dbb3431d01a2b7`) and `validation/turn_value_preservation.py` (initial 239 lines and revised 349 lines, final reviewed SHA-256 `6e692e4f2f075604ed6b147533701aea520f28a7f9e61a211b07b4d0329ebfad`). Compared with handoff section 3, design sections 6 and 9, the numerical and ramp instruments, the API comparator, the crab example, the strong-strong testset and CUDA-arm discovery.

Executed Python-only probes against `result/evidence_store/turn_values_stage0_2026_12_20`. Scratch probes under `result/tv0/review/` used in-memory mutations or isolated temporary directories. No Julia launches, network access, project edits or original evidence changes by this reviewer.

## Leads and retests

The first two reproductions use the following setup from the repository root. Each mutation starts from a freshly loaded record.

```python
from pathlib import Path
import turn_value_preservation as t
d = Path("result/evidence_store/turn_values_stage0_2026_12_20/baseline/cpu/api")
p = d / "ws_derived_Float32_artifact_rank0.toml"
a = t.tomllib.loads(p.read_text())
cfg = t.environment(d, "cpu")["config"]
```

### LEAD RV0-1 [Medium, confidence high] validation/turn_value_preservation.py:153
Claim: The initial collector accepted a missing modulation recording and an incorrect case roster.
Mechanism: Checking record counts and backend did not verify identity, recording receipts or the recorded series. The revised collector derives the roster and validates the actual artifact, receipts, execution windows and series at lines 178–280 and 307–312.
Repro: Run `PYTHONPATH=validation python3 -B` with the setup above, then `a["outputs"]["turn_modulation"]=[]` and `t.api_record(p,a,"cpu",cfg)`. The revised collector rejects one dropped recording. The original accepted all eight available weak-strong records in the controlled replay with that mutation.

### LEAD RV0-2 [Low, confidence high] validation/turn_value_preservation.py:158
Claim: The initial exact classification accepted a zero-distance control with an inconsistent endpoint hash.
Mechanism: Numerical distance alone cannot establish bitwise equality. The revised checks at lines 221–229 require a matching hash for each zero distance, finite nonnegative distances and the correct alternating window sequence.
Repro: Run `PYTHONPATH=validation python3 -B` with the setup above, then `a["controls"][0]["digests"][0]="0"*64` and `t.api_record(p,a,"cpu",cfg)`. The revised collector rejects control 1 for disagreeing digest and distance. The original returned a control floor of `0.0`.

### LEAD RV0-3 [Medium, confidence high] test/suite/cuda_validation.jl:152
Claim: The initial worktree lacked the mandatory CUDA-arm README entry.
Mechanism: The tripwire derives scripts from CUDA markers and checks documentation before testing device availability. The updated README includes the RF-only arm and both precisions.
Repro: `sed -n '/^## The gate.s CUDA arm/,/^## /p' validation/README.md | grep -c 'turn_value_fixtures.jl'` returned 0 initially and 1 after correction.

### LEAD RV0-4 [Low, confidence high] validation/turn_value_preservation.py:99
Claim: The original collector accepted the CPU fixture TSV and binaries when all six HDF5 artifacts were absent.
Mechanism: The initial verification trusted TSV series digests and checked only coordinate files. Lines 109–121 now require six nonempty HDF5 files with one matching each fixture.
Repro: `python3 -B result/tv0/review/negative.py` creates an isolated fixture directory containing only the TSV and coordinate files. The original accepted 173 keys. The revision rejects the missing artifacts.

## Clean checks

- `independent.py` read all 24 HDF5 artifacts across two passes and two backends. Recomputed all 34 distinct 128-turn series hashes per run directly from datasets, matched each with its TSV entry and verified CPU/CUDA equality. Both RF strength sequences matched native-precision reconstruction bitwise. All 173 CPU and 152 CUDA fixture entries matched between passes and against the earlier verified fixture captures. The named strong-strong test reported 20 passes and both 64-particle coordinate arrays were finite.
- The same probe independently rehashed 720 ramp states from 160 records, checked split and whole endpoints, window receipts, constant/changing boundary energies and CPU worker counts. The revised collector returned 180 matching ramp entries per backend.
- `api_probe.py` independently checked 34 CPU and 29 CUDA API records available at review time, including 441 internal controls. Solver and scale routes, particle counts, typed initial/final layouts, lost-particle NaN columns, control hashes, distances, recorded windows and eight distinct API offset series agreed. Fifteen available CUDA records showed measured variation. The revised `api_record` accepted all 63 records.
- `negative.py` rejected all nine injected defects on the revised tree. `replay.py` also exercised collection and reference comparison by deliberately reusing the same Float32 API captures on both sides. It rejected independent mutations to the control digest, recording, series and endpoint.

## Limits

The full API baseline and independent repeat captures, final reference comparison and Julia/CUDA gate remained with the coordinator. The simulated replay establishes collector behavior only. The committed collector verifies HDF5 presence and recorded series, while the separate review probe directly rehashed HDF5 contents. Variable CUDA endpoints remain observations requiring evaluation against measured device variation during a migration.

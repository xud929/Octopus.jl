# Turn-value preservation before stage 1a, 2026-12-20

## Result and scope

[Design section 6](../design/turn_values.md#6-migration-and-the-preservation-baseline)
now has a saved reference. The [approved decisions](turn_value_decisions_2026_12_20.md)
precede this capture. Runtime, example and test sources match `ce34c831`.
Use the commit that adds this file to reproduce the capture with its drivers.
No new turn-value API is implemented here.

The former crab example and validation compared against values computed
within a run. The December 3 API migration records predate changes to crab,
RF, radiation, linear-map and RNG code. We reran both instruments with
today's sources. There is no comparison to December 3.

The [exact table](../../validation/reference/turn_values_stage0/exact.tsv)
contains 865 matching entries across two fresh-process passes. These
include coordinate digests, series hashes, strengths and metadata.
The [API table](../../validation/reference/turn_values_stage0/api.tsv)
keeps **all** final digests, including those that varied, and each record's
maximum absolute coordinate differences within and between passes.

| Per pass | CPU | CUDA |
|---|---|---|
| Crab example and RF fixture | 34 series, 6 coordinate sets | 34 series, 6 coordinate sets |
| Strong-strong suite window | 20 assertions, 2 coordinate sets | CPU testset only |
| Ramp | 40 records, 180 states | 40 records, 180 states |
| API | 40 records, 280 controls | 40 records, 280 controls |
| API records with exact endpoints in both passes and controls | 40 | 16 |
| API records with measured variation | 0 | 24 |

Each raw archive includes the per-case logs, execution receipts, control
records and the coordinate data needed for later distance calculations.
For fixtures the execution checks run in Julia and the archive keeps the
HDF5 products, TSV and final coordinates. No time or speedup claim follows
from these runs. The shared host ran instruments concurrently.

## Configuration and measurements

Julia 1.12.4 with the tracked manifest, Python 3.11.5, four default pool
threads, one rank, NVIDIA RTX 4500 Ada Generation, driver 580.119.02 and
CUDA runtime 13.0.0. The standalone command uses `--startup-file=no`,
`--project=.`, `--threads=4` and default bounds checking. The API instrument
reported 64 BLAS threads and one FFTW thread. The CPU runs saw a working
CUDA installation but recorded an inactive device. Check the device at
the tracking consumer. The [audit](audit_turn_values_stage0_2026_12_20.md)
covers the checks and corrections.

- **Crab.** `validation/turn_value_fixtures.jl:168–205` executes
  `examples/crab_cavity_noise.jl` itself with the backend, rule, 128 turns
  and output path selected in memory. Float64, 10,000 particles, Philox
  seed 123456789. White, pink, table and spectral sources each give four
  active columns in each of two cavities. All 32 columns agreed bitwise
  across passes and backends. Compare coordinates within each backend.
- **RF voltage.** The same driver at lines 134–163 tracks 129 protons at
  275 GeV, 12 MV, 400.8 MHz and phase 0.3 with relative white strength
  noise of rms 0.0001, stream 21 and seed 42. The 128 offsets and realised
  strengths agree across CPU and CUDA for each precision. The table keeps
  the strengths in round-trippable text. Measure any change in the order
  of voltage conversion and modulation against these numbers.
- **Strong-strong.** The driver at lines 210–232 runs the complete suite
  block at `test/suite/turn_modulation.jl:4059` with its own setup and an
  appended observation of the local beams. Each pass used seed 5, three
  turns and two 64-particle Float64 beams.
- **Ramp.** `validation/api_migration_ramp_preservation.jl:51–103,136–145`
  ran every scenario with 257 particles, six turns, both precisions and
  both flat and changing profiles. The energy starts at 2.5 GeV and steps
  by 0 or 100 keV. For each of the 20 combinations per backend, one call
  and six one-turn calls agreed bitwise at the endpoint. The CPU policy
  used one logical worker in a pool of four. There were 72 expected
  no-change warnings per arm for flat windows, including the two extra
  checks of the historical two-cavity refusal. No refusal file was produced.
  The table retains the reference energies and the two scale calculations
  so 7a can be checked against the live-energy prediction.
- **API.** `validation/api_migration_preservation.jl:273–307,495–528,745–776`
  ran the weak-strong line and every registered solver with derived and
  explicit scales, Float32 and Float64, bare and artifact output, three
  turns and seven alternating split and whole controls. Beam sizes were
  1,025 and, where present, 1,153. The CPU worker counterfactual moved
  from four to three. CUDA fused launches used 128 threads. Lost particles
  intentionally have NaN coordinates. All eight distinct phase-noise
  sequences agreed across cases and backends, including the retained
  suffix of each split control.

### API repeat distances

These are maxima over records and the six stored coordinates in native
units, suitable for locating changes. Use each record's own controls to
judge it. CPU distances were zero. On CUDA only the Gaussian-PIC, PIC and
spectral solvers varied. Weak-strong and Gaussian endpoints were exact.

| CUDA precision | First run vs controls | Second run vs controls | Between runs |
|---|---:|---:|---:|
| Float32 | 2.215529093518853e-09 | 1.862645149230957e-09 | 9.313225746154785e-10 |
| Float64 | 1.8431436932253575e-18 | 2.029702699858117e-18 | 1.734723475976807e-18 |

**The broader observable comparisons returned exit 1 on both backends.**
Configuration matched in all 80 cases. CPU coordinates matched exactly.
The CPU comparator accepted 33 of 40 records. Seven PIC or Gaussian-PIC
artifacts differed in 12 `/pic_mesh_cells` mean series by at most
2.220446049250313e-16 in absolute value. CPU acceptance requires equality.
The CUDA comparator accepted 38 of 40 records. Every coordinate comparison
met its bound. Five Float32 spectral moment series across the derived and
explicit scale routes exceeded their individual bounds. The largest ratio
to the control variation was 3.4456401065211555 for beam 1's `m020000`
on the derived route, against a factor of 2. The observed difference was
1.0055424578387338e-16.

The [17 series and bounds](turn_values_stage0_2026_12_20_evidence/observables.tsv)
are reproducible with
`python3 -B docs/history/turn_values_stage0_2026_12_20_evidence/observables.py "$root"`
on the captured archive. Both comparisons were additional diagnostics on
two executions of the same runtime. Preserve these findings for 1a. Do
not count them as passes or attribute them to a change in tracking.

For CUDA, the standard rule in `validation/api_migration_compare.py:490–525` requires
exact initial states, scales, losses and other discrete results. A variable
record's coordinate bound is twice the largest absolute control difference
for that record. Each output series uses twice its own maximum over the
whole-window controls. A zero bound requires equality. No threshold was
changed. The exact table deliberately omits variable final coordinates.
Passing its check alone cannot establish preservation of those results.

## Reproduction

Run at the project root. Choose an unused directory. The Python driver
runs the same commands serially. For this capture we ran independent
instruments on separate processes with the same settings and then used
`collect` and `check` on their combined directory. Each instrument finished
before its own second pass.

```bash
root=result/tv-new
python3 -B validation/turn_value_preservation.py run "$root"
python3 -B validation/turn_value_preservation.py check "$root"
python3 -B validation/api_migration_compare.py "$root/baseline/cpu/api" "$root/repeat/cpu/api"
python3 -B validation/api_migration_compare.py "$root/baseline/cuda/api" "$root/repeat/cuda/api" \
    --device-floors "$root/baseline/cuda/api"
```

Keep the committed references frozen when migrating a driver. Validate
the original archive on this revision, then compare compatible outputs
and measure every intended change on the new revision. For a fresh run
the summary can differ in the variable records. Logs, times and absolute
paths in the raw archive vary too.

The original 1,212 files (117,220,917 bytes) are under the git-ignored
`result/evidence_store/turn_values_stage0_2026_12_20/`. Verify these files
against the [per-file manifest](../../validation/reference/turn_values_stage0/SHA256SUMS).

```bash
ref=$PWD/validation/reference/turn_values_stage0
(cd result/evidence_store/turn_values_stage0_2026_12_20 && sha256sum --check --quiet "$ref/SHA256SUMS")
```

## Gate and follow-up

The batch requires the full four-thread gate with active CUDA. Its receipt
belongs to the carrying commit message after the final tree is tested.
The local log is `result/tv0/full.log`. Stage 1a follows the
[approved sequence](../design/turn_values.md#9-staging). The Perlmutter
heartbeat measurement remains separate.

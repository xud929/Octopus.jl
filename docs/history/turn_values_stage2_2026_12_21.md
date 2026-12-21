# Turn values, stage 2

## What changed

[Stage 2](../design/turn_values.md#9-staging) puts white, pink, spectral
and jointly Gaussian draws in the same host plan as tables and programs.
Give each stochastic source a positive `rng_id`. Choose independent lanes,
or reuse one source to share a draw. `delay(v,k)` reads the nominal for
the first k turns, then the value at absolute turn n−k. The
[API examples and migration table](../public_api.md#turn-modulation)
show the replacements for the old cavity keywords, `TurnTable`, spectral
`slot` and the offset recording API. The [neighbour audit](audit_turn_values_stage2_2026_12_21.md)
covers the implementation, negative controls, independent reviews and
corrections.

A dynamic window always writes its source and placement descriptions
when a run artifact is present. `record_turn_values=true` adds matrices
of source outputs and physical inputs from the same register values used
by tracking. A single row cursor covers the two matrices. `read(out,
:turn_values)` checks the version, complete header, ledger and series.
Older `/turn_modulation` data require the reader at `38bba821`. The
approval-only commit `429c24e6` has that same reader. Direct reads of
compatible unrelated products are still supported. The machine format
keeps distinct source identities for separately declared inputs,
including across delayed columns and overlays.

The owner opened this stage on 2026-12-21. The clean checkout, tracking
ref and live GitHub main matched `38bba821dc21852f3991d98f3aada1989361695c`.
The prior tree and log digest matched that commit. No Julia gate, MPI
launcher or GPU compute job remained. The separate paper worktree was
at `800d7465`. [Run 538](https://github.com/xud929/Octopus.jl/actions/runs/50746049177)
passed six Julia 1.12 CPU shards and their accounting join. The
[job times and annotation](turn_values_stage2_2026_12_21_evidence/ci.txt)
include every file and the Node 20 warning. CI has no CUDA device.

## Closed ledger items

* Owner 15(b) and F-67. In complex and dual tracking, the dynamic field
  carries zero derivative while a neighbouring static parameter keeps
  its derivative. The live and table routes use the same binding.
* Owner 15(c–d). The removed cavity keywords refuse even `nothing` and
  name a replacement. A knob and a source can share an expression. Use
  one amplitude source for both planes of a harmonic. Both source table
  precisions survive in provenance.
* Owner 15(e), F-68 and the positive-id part of F-71. An overlap warning
  identifies the actual cells shared between distinct declarations.
  It replaces the 64-slot pink limit. The offline spectral lane defaults
  to 0 and the live lane to 1. Supply the same lane to compare them.
  The spectral documentation and warning order remain on the stage 8
  list. Owner 15(f) keeps the stage 1 adaptor rule. Adaptation receives
  the realised map.
* Owner 15(g), F-61, F-62 and the ramp nominal series. The current
  version identifies each occurrence, beam and field. A complete header
  can have zero rows. A torn header fails before an append can extend
  the ledger. The two modes of `record_turn_values` are checked through
  the file reader. Only the source and physical input series are optional.

## Numerical controls

The previous archives matched their committed per-file manifests. Stage 0
had 1,212 members, stage 1a had 1,707 and each of three stage 1b captures
had 1,212. Running the stage 0 checker on its own revision reproduced
the 865 keys. The newer driver correctly refused its predecessor's
different ramp instrument hash. The matching stage 1b checker reported
the known 24 changes in the live-energy arm. No prior reference was edited.

The new archive has 1,220 members including the RF draw replays.
The new comparison uses Julia 1.12.4, default bounds checks, four default
pool threads and the existing instrument settings. All runs have one
rank. CPU and CUDA are compared with the corresponding backend and
precision. The two passes each use fresh processes and private first
depots. The instruments ran concurrently on the shared host. No timings
from those runs enter the performance result.

**Repeatable values.** The [check](turn_values_stage2_2026_12_21_evidence/check.txt)
reads both captures and the original stage 0 reference. The
[full projection](turn_values_stage2_2026_12_21_evidence/exact.tsv) and
[changes](turn_values_stage2_2026_12_21_evidence/changes.tsv) show 769 of
865 unchanged. The 24 earlier changes are the 7a `weak_derived` live
energy correction. The other 72 are D8 changes. These consist of 20
Float32 API series, 28 Float32 API endpoint digests, 14 Float32 ramp
states with noise and ten RF fixture entries. All initial particle
hashes matched. Variable CUDA endpoints are reported separately.

**Sequences.** An independent [two-tree driver](turn_values_stage2_2026_12_21_evidence/noise_sequences.jl)
compares 10,000 white and pink samples per method, Philox and SplitMix,
and 2,048 spectral samples per amplitude mode, fixed and Rayleigh.
The [old](turn_values_stage2_2026_12_21_evidence/noise-before-sequences.txt)
and [new](turn_values_stage2_2026_12_21_evidence/noise-after-sequences.txt)
Float64 digests are identical in all six comparisons. So are the
[one-thread results](turn_values_stage2_2026_12_21_evidence/noise-serial.txt).
The 128-turn Float64 crab example retained its four final coordinate
hashes per backend, with eight active source series per run. The
three-turn strong-strong suite fixture retained both CPU beams.

**RF voltage.** The [fixture table](turn_values_stage2_2026_12_21_evidence/fixtures.tsv)
compares the 128-turn 12 MV, 400.8 MHz, 275 GeV proton case. The new
calculation forms the modulated voltage before normalisation. Both arms
used seed 42 and id 21. The previous strength slot maps to lane 2.
The independent old draws reproduce the original recorded hashes.
Numbers below are maximum absolute differences. `Δd` is dimensionless
and so is the normalized strength. The last two columns are the path
coordinate in metres and the relative momentum.

| Backend | Type | max abs Δd | Strengths changed | max abs Δstrength | max abs Δz | max abs Δpz |
|---|---|---:|---:|---:|---:|---:|
| CPU | Float32 | 2.654838e-10 | 42/128 | 3.637979e-12 | 4.656613e-10 | 6.984919e-10 |
| CPU | Float64 | 0 | 47/128 | 6.776264e-21 | 4.336809e-19 | 1.301043e-18 |
| CUDA | Float32 | 2.654838e-10 | 42/128 | 3.637979e-12 | 1.164153e-10 | 6.984919e-10 |
| CUDA | Float64 | 0 | 47/128 | 6.776264e-21 | 4.336809e-19 | 8.673617e-19 |

The table rounds to seven significant figures. The TSV retains the full
values. Unused cells in the last six columns of the archived fixture
table carry `NA`. The generator leaves those cells empty.

**Ramps.** The [per-coordinate table](turn_values_stage2_2026_12_21_evidence/ramp.tsv)
retains every changed state. The 14 new differences were confined to
the noisy Float32 two-cavity case. Their largest absolute changes were
1.4901161193847656e-8 m longitudinally and 4.656612873077393e-10 in
relative momentum. The 24 previously measured 7a differences remain
bounded by the observed 3.828007737530226e-8 maximum in y.

### Additional observable comparison

**The [diagnostic comparator](turn_values_stage2_2026_12_21_evidence/comparison.txt) returned 1.** The
[case table](turn_values_stage2_2026_12_21_evidence/cases.tsv) retains
the verdicts and coordinate distances. The [exceptions](turn_values_stage2_2026_12_21_evidence/exceptions.tsv)
give each failed quantity and its bound, including the differences due
to the approved change. [Source distances](turn_values_stage2_2026_12_21_evidence/draws.tsv)
and [control distances](turn_values_stage2_2026_12_21_evidence/api.tsv)
are separate. The original exact CPU criterion and factor of two on
each CUDA control distance are unchanged. There are 40 records per arm
and backend, with beam sizes 1,025 and 1,153 where applicable, three
turns, bare and artifact modes, seven split and whole controls and the
original 128-thread CUDA request. The comparator projects the two
wrapper representations onto the common nominal fields, verifies the
draws separately and compares the other outputs with the original
reader. All compiled projections and common configuration checks agree.

| Comparison | CPU accepted | CUDA accepted | CPU peak endpoint Δ | CUDA peak endpoint Δ |
|---|---:|---:|---:|---:|
| Stage 0 versus itself | 33/40 | 38/40 | 0 | 9.313226e-10 |
| Stage 0 versus stage 2 | 16/40 | 30/40 | 1.600711e-10 | 1.862645e-09 |
| Stage 0 versus stage 2 repeat | 17/40 | 31/40 | 1.600711e-10 | 9.313226e-10 |
| Stage 2 versus itself | 33/40 | 39/40 | 0 | 1.862645e-09 |

The peaks are absolute coordinate differences across the whole arm.
The reader judges each case against its own bound. On both cross-stage
passes the Float32 source difference reached 6.398126009576378e-11.
All 20 Float32 CPU endpoint comparisons and eight Float32 CUDA endpoint
comparisons failed. The CPU artifact differences include `px` and `py`
at loss and moment series. The Float64 draws matched. In Float64 the
only failed quantities were CPU mesh values.

The new same-tree comparisons have ten CPU mesh differences across
seven records, at most 4.440892098500626e-16 against exact equality.
One Float32 CUDA spectral record exceeded its bound on beam 1 moment
`m010100`, 1.988540240431233e-16 against 1.5263178021859094e-16.
The old same-tree comparison also missed CPU mesh and CUDA moment
bounds. All same-tree endpoint comparisons passed. The
[summary](turn_values_stage2_2026_12_21_evidence/summary.txt)
counts exceptions by product, backend and precision.

To separate the Float32 input change from revisions of the host plan,
the [old-phase control](turn_values_stage2_2026_12_21_evidence/old_phase.jl)
uses the same stage 2 fixture and tracking code but inserts the original
Float32 draw and sum as a phase table. All initial hashes matched.
All [36 CPU beam endpoints](turn_values_stage2_2026_12_21_evidence/old-phase-cpu.tsv)
then matched stage 0 bitwise. On [CUDA](turn_values_stage2_2026_12_21_evidence/old-phase-cuda.tsv)
12 of 36 did, and all 36 met the original endpoint bounds, with a largest
absolute change of 9.313225746154785e-10. Each endpoint was checked
against the bound of its own record. The control isolates the phase
change in the reproducible results. It cannot assign an individual
fluctuating mesh or moment value to a particular reduction order.

## Verification

The [targeted checks](turn_values_stage2_2026_12_21_evidence/targeted.txt)
ran both help forms and the metadata validators, the reference-program
check, snapshot regeneration and the knob, element, public configuration
and symplecticity contracts. The static sweep checked 630 parameters.
It did not decide 36 without a perturbation or 30 whose alternatives
were refused. The recording contract reads the actual continued rows in
both storage modes. The [finite differences](turn_values_stage2_2026_12_21_evidence/symplectic.txt)
use the tolerances printed per map, retaining the separate Lorentz inverse
check. The [tracking comparison](turn_values_stage2_2026_12_21_evidence/backend.txt)
ran CPU/CPU and CPU/CUDA at the nominal particle count. It judged 311
instances per precision within the existing G rule. Two BBSCL cases
per precision have only a CPU arm.

The [focused runs](turn_values_stage2_2026_12_21_evidence/focused.txt)
cover the source/placement association, static parameter derivatives,
recompilation, BPM and radiation overlap, both artifact modes, actual
cavity reconstruction and both new public example blocks. The
[registry replay](turn_values_stage2_2026_12_21_evidence/replay.txt)
checks the row-to-file projection across all supported fields and the
numeric construction oracle at both precisions. The exact reference
evaluates the tape in BigFloat and widens the same Float64 source draws.
The [spectra](turn_values_stage2_2026_12_21_evidence/spectra.txt) at 65,536
turns had slopes +0.9839 and +0.0102 against +1 ± 0.15 and 0 ± 0.2.
Pink rms was 0.9054 against [0.8,1.25]. The
[noise validation](turn_values_stage2_2026_12_21_evidence/noise.txt)
passed 273 checks, including the recorded spectral series. The
[harness](turn_values_stage2_2026_12_21_evidence/harness.txt)
ran 128 turns with 512 particles and Rayleigh pink spectral amplitudes.

The first [diagnostic](turn_values_stage2_2026_12_21_evidence/diagnostic.txt)
used `keep_going=true`. Six workers failed. The audit lists the fixes.
The fresh [CUDA-hidden checkpoint](turn_values_stage2_2026_12_21_evidence/hidden.txt)
ran the structural core and 16 selected files at four threads. All
17 workers passed, with 73,716 assertions passed and 139 skipped or
broken entries. Accounting passed 55/55 with 698 testset units
run exactly once. The receipt lists all 13 omitted files and the
121 testsets with skipped or broken entries. CUDA was deliberately
hidden. The `:line` example-parameter skip also remains. The full gate
on the final tree supplies the device results.

## Host refresh and window costs

The [driver](../../profiling/turn_value_refresh.jl) ran on the
[RTX 4500 Ada host](turn_values_stage2_2026_12_21_evidence/production.txt).
The four default Julia threads ran on CPUs 4–7, with memory on NUMA
node 0. The three timing commands ran one at a time. The first job began at 0% GPU
utilisation. The grid launch sample, in the second the noise job
finished, reported 98%. A [second sample](turn_values_stage2_2026_12_21_evidence/grid-start.txt)
49 seconds later, before the first grid result, showed 0% with no GPU
compute process. CPU runs used 10,000 particles, CUDA one million.

The grid ran the CPU rows first. The machine was shared during the
latter part of the grid. An independent Julia job in another checkout
started at 09:11:06 EST. The [affinity sample](turn_values_stage2_2026_12_21_evidence/grid-load.txt)
shows it on cores 32–47 of socket 1. This grid used cores 4–7 of socket
0 and was the only GPU compute process in that sample. The two jobs
used separate cores. Interference through shared resources cannot be
excluded. Neither the timing ranges nor individual signs are thresholds
for the full gate.

After two warmup turns the driver checks the execution receipts. The host clock uses `time_ns`
around row evaluation and segment refresh, with the median of nine
groups of 1,000 calls. Allocation uses the smallest of five groups of
100. The denominator is the median of 36 `turn_timings` entries, with
CUDA synchronized at turn boundaries. The window clock includes the
entire `execute!` call and divides by the number of turns.

### Constant program versus the same static values

The [40 rows](turn_values_stage2_2026_12_21_evidence/production.tsv)
cover 40, 130 and 300 entries with 1, 10 and 50 changing phases where
they fit, plus a seven-entry mixed line and an eight-entry nested line.
The two arms alternate order for six windows of six turns, then six
single turns. Both sets of final coordinates agreed bitwise with their
static controls and both digests matched the
[stage 1b grid](turn_values_stage1b_2026_12_21_evidence/production.tsv).
Every row measured zero bytes for the host refresh. Each range gives
the lowest and highest percentage changes from the corresponding
static medians. A positive value means the program took longer.

| Backend | Type | Maximum host share | Turn | Six-turn window | One-turn window |
|---|---|---:|---:|---:|---:|
| CPU | Float32 | 0.08850% | -13.97% to +5.71% | -6.85% to +6.65% | -13.60% to +6.23% |
| CPU | Float64 | 0.05918% | -13.45% to +11.84% | -13.70% to +13.46% | -4.52% to +13.27% |
| CUDA | Float32 | 0.53641% | -0.52% to +0.77% | +0.27% to +3.05% | -0.12% to +14.27% |
| CUDA | Float64 | 0.02478% | -0.69% to +0.41% | -3.43% to +0.92% | -6.92% to +8.02% |

All 20 production CUDA rows met the strict 1% host target. The mixed
Float32 line had the largest share. The 300-entry Float32 line with ten
active phases shows why the clocks matter. Refresh took 0.0338% of the
turn, while the single-turn call went from 8.521 to 9.737 ms (+14.27%).
Over six-turn calls its median tracked turn went from 6.243 to 6.268 ms
(+0.40%). The host target does not bound setup time. The CPU results
also vary in both directions, with a largest complete-turn increase
of 11.84% on the mixed Float64 line.

### Nonzero noise before and after migration

The [two-tree driver](turn_values_stage2_2026_12_21_evidence/noise_cost.jl)
uses 40 entries and ten cavities with independent phase and relative
amplitude draws. Both versions use seed 42, Philox, the same ids and
lanes 1 and 2. The columns below show the
[earlier runtime](turn_values_stage2_2026_12_21_evidence/noise-before.tsv)
followed by [stage 2](turn_values_stage2_2026_12_21_evidence/noise-after.tsv).
The window includes all setup for a six-turn call. The recorded launch
details for the [first](turn_values_stage2_2026_12_21_evidence/noise-before.txt)
and [second](turn_values_stage2_2026_12_21_evidence/noise-after.txt)
runs include the checkout, affinity and driver. The second run and
production run used the uncommitted implementation on top of
`429c24e6`. The logged diff digest covers tracked edits only.

| Backend | Type | Bytes per 100 | Host ns | Host share | Turn μs | Window μs per turn |
|---|---|---:|---:|---:|---:|---:|
| CPU | Float32 | 0 → 0 | 1113.6 → 1642.6 | 0.0249 → 0.0355% | 4465.4 → 4628.5 | 5373.2 → 5158.2 |
| CPU | Float64 | 0 → 0 | 1220.8 → 1650.7 | 0.0248 → 0.0412% | 4925.1 → 4006.5 | 5451.4 → 4166.6 |
| CUDA | Float32 | 0 → 0 | 1136.7 → 1600.1 | 0.1426 → 0.2001% | 797.3 → 799.5 | 870.2 → 851.7 |
| CUDA | Float64 | 0 → 0 | 2025.0 → 1622.2 | 0.0241 → 0.0197% | 8418.5 → 8227.3 | 8543.4 → 8337.8 |

All four host measurements were allocation-free on both revisions.
The Float64 final hashes matched on each backend. Both Float32 hashes
changed with D8. The CPU host cost increased on both precisions. On
CUDA the Float32 share rose from 0.143% to 0.200% and Float64 fell
from 0.024% to 0.020%. Both are below 1%. These jobs ran sequentially
on separate processes. The variation of CPU and GPU wall times includes
changes outside the measured host work. This one pair of runs cannot
establish a general throughput improvement.

## How to reproduce

Run from the project root. Use a new directory for `new`. The archive
is retained under `result/evidence_store/turn_values_stage2_2026_12_21`
and verified with the committed [manifest](turn_values_stage2_2026_12_21_evidence/SHA256SUMS).
The Julia drivers are run under `--startup-file=no --project=. --threads=4`.
The Python driver launches them serially. The recorded runs used the
same commands in separate processes. Expect the distance report to
exit 1 when any control or migration comparison misses its bound.

```bash
e=docs/history/turn_values_stage2_2026_12_21_evidence
prior=docs/history/turn_values_stage1b_2026_12_21_evidence
old=$PWD/result/evidence_store/turn_values_stage0_2026_12_20
new=result/tv2-fresh
python3 -B validation/turn_value_preservation.py run "$new"
python3 -B validation/turn_value_preservation.py check "$new"
python3 -B validation/turn_value_distances.py "$old" "$new" result/tv2-fresh-report
python3 -B "$e/summarize.py"
julia --startup-file=no --project=. --threads=4 "$prior/targeted.jl"
julia --project=. --threads=4 validation/symplecticity_validation.jl
OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --project=. --threads=4 validation/tracking_backend_consistency.jl
julia --project=. --threads=4 validation/turn_modulation_spectra.jl
julia --project=. --threads=4 validation/crab_cavity_noise_response.jl noise out=result/tv2-noise
OCTOPUS_TURNS=128 OCTOPUS_N_MACRO=512 OCTOPUS_RESULT_DIR=result/tv2-harness \
OCTOPUS_NOISE_RULE=spectral OCTOPUS_SPECTRUM=pink OCTOPUS_SPECTRAL_AMPLITUDES=rayleigh \
julia --project=. --threads=4 test/examples/crab_cavity_noise.jl
for b in cpu cuda
do
    julia --startup-file=no --project=. --threads=4 "$e/old_phase.jl" "$old" \
        backend="$b" precision=32 out="result/tv2-old-$b"
done
for script in "$e/noise_cost.jl" profiling/turn_value_refresh.jl
do
    numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. --threads=4 \
        -L "$prior/affinity.jl" "$script"
done
```

Run `noise_sequences.jl` on both this revision and `429c24e6` with the
same launch flags. Repeat on this revision with `--threads=1`. The old
timing arm runs `noise_cost.jl` by absolute path from the older checkout.
Use one benchmark at a time on the idle measured host. The neighbour
audit describes the pre-correction probes.

The carrying commit gives the full four-thread CUDA gate receipt. Later
stages retain generators and buffering, moving placements and survey,
position-dependent energy, reference programs under MPI and strong-strong
tracking, spectral caching and the zero-frequency change. The separate
Perlmutter measurement remains open.

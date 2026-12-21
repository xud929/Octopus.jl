# Turn values, stage 1a

## Starting state and CI

The owner opened stage 1a on 2026-12-20 with “Start the handoff.”
The [decision record](turn_value_decisions_2026_12_20.md) and
[design](../design/turn_values.md) set the scope. The main checkout,
tracking ref and live remote all resolved to `159011ad2d870831583b293a36cfe3ef7dfb9e3b`.
The tree and SHA-256 of the four-thread CUDA gate log matched the commit.
All 1,212 files of the [stage 0 archive](turn_values_stage0_2026_12_20.md)
verified. The stage 0 collector on a copy matched all 865 repeatable entries.

[GitHub Actions run 536](https://github.com/xud929/Octopus.jl/actions/runs/50676625048)
on that commit ran from 20:34:40 to 21:26:48 UTC on December 20. Julia
1.12 CPU shards 1 through 6 all passed in 51:23, 45:24, 34:03, 51:40,
47:35 and 38:02. The [accounting job](https://github.com/xud929/Octopus.jl/actions/runs/50676625048/job/156389792053)
passed in 16 seconds. Its suite-minutes annotation reported MPI 42.6,
element tracking 23.2, lattice machine 22.0, Float32 rounding 14.0 and
Float64 rounding 15.0 minutes. The join warned that three Node 20 actions
were forced onto Node 24. This CI run covered CPU only.

## Implementation and decisions applied

The [API example](../public_api.md#turn-values-and-reference-programs)
shows a program knob, an independent static knob and a table. The source
layer keeps numeric reads of static knobs, lowers live expressions once
and records the original table precision. An absolute turn starts at zero.
Finite tables preflight the whole window. Named functions provide their own
nominal and remain the caller's responsibility for purity. A user who wants
a machine snapshot must tabulate them. A document-local identity preserves
sharing across expressions and distinguishes independent tables with equal
contents.

One row belongs to one compiled line, including all collision blocks of
one beam in a strong-strong task. The host reads actual fields before any
tracking segment. It uses Float64 for both tracking precisions and preserves
the construction-time conversion order. Runtime entries for immutable maps
take typed cells. A Gaussian uses a handle to the live object. The window
cleanup restores the nominal fields, including in-place slice vectors, after
a normal return or a failure. It does not roll back particles already
tracked on earlier turns.

A reference program uses the supplied energy key, holds its endpoints
and applies [the momentum map](../theory/reference_ramp.md#2-the-boundary-map-on-a-live-beam)
after the line, before task observers. The boundary reads one extra
program value without evaluating any other source ahead. A hook moving
an unrelated static knob still invalidates its compiled consumers. A
different reference program cannot replace the admitted one mid-window.
Only a line with a derived weak-strong scale needs current energy in that
part of its compile key. An accelerating line retains the single-pass
restriction. Per-cavity reference evolution is stage 5.

### Verification

The [neighbour audit](audit_turn_values_stage1a_2026_12_20.md) gives the
source and test map. A failed check on the original runtime reproduced
the stale kick in both Float32 and Float64. The [effectiveness results](turn_values_stage1a_2026_12_20_evidence/contracts.txt)
cover knob resolution, static element parameters and public configuration
on CPU and CUDA. The static sweep decided 630 parameters and reproduced
379 expression twins. Its report explicitly separates unformable
perturbations, refused candidates and weak evidence.

The [ring validation](turn_values_stage1a_2026_12_20_evidence/ramp_physics.txt)
ran `julia --project=. --threads=1 validation/reference_ramp.jl` on the
10,000-turn, 2.5 to 3.5 GeV program. The worst relative tune error was
0.00696 and the bucket-centre error 0.00411, each below 0.01. The maximum
absolute synchronous displacement was 4.165e-12 m and final absolute
momentum deviation 1.064e-15, each below 1e-9. The timings in this physics
run are diagnostic only. Other compilation was active.

### Order controls

[An isolated probe](turn_values_stage1a_2026_12_20_evidence/control_order.jl)
on `159011ad` separates order sensitivity from tracking. It submits
27 identical synthetic mesh settlements in forward and reverse order
through the locked CPU accumulator. The [result](turn_values_stage1a_2026_12_20_evidence/control_order.txt)
shows four changed means and a maximum absolute difference of
4.440892098500626e-16. The lock protects each update without fixing its
arrival order. The same script repeats the spectral CUDA deposit with
fixed inputs and zero clipped charge. All 32 repeats in each precision
differed in the grid. The largest absolute cell differences were
5.722046e-6 in Float32 and 1.0658141036401503e-14 in Float64. This
establishes an order-sensitive operation on each route. It does not
attribute a particular archived outlier to a particular interleaving.
The comparator retains exact CPU equality and each CUDA series' factor
of two. The archived controls and bounds stay unchanged.

### Work assigned to later stages

T3 (buffering), the ramp and generator portions of T5, T6 (two energy
programs), T7 (the new recording format), T12 (per-cavity energy and
Xsuite), T13 (spectral controls), the noise migration part of T14 and
T16 (new correlated sources) remain with the approved later stages.
The coverage and timing grid expand in 1b. The distinct Perlmutter
heartbeat measurement remains open.

## Preservation results

Both passes used the [stage 0 settings](turn_values_stage0_2026_12_20.md#configuration-and-measurements),
including Julia 1.12.4, default bounds checking and four threads. The
[collector](turn_values_stage1a_2026_12_20_evidence/check.txt) verified
865 repeatable keys between the two new passes. Compared with the original
reference, **841 remained identical**. The other 24 were the predicted
coordinate digests for the changing-energy `weak_derived` case, from turn 2
onward. The [distances by state](turn_values_stage1a_2026_12_20_evidence/ramp.tsv)
show a maximum absolute coordinate change of 3.828007737530226e-8 on
each backend. The old `compiled_kbb` column carries the construction-energy
counterfactual for comparison. The instrument asserts that the actual
window's logged value is the live prediction. Initial states, program
energies, both scale predictions, whole versus split endpoints, RF
strengths and legacy noise series passed their exact checks. The
[device table](turn_values_stage1a_2026_12_20_evidence/api.tsv) retains
the variable final digests and control distances.

**The additional observable comparison returned 1.** The
[240 case rows](turn_values_stage1a_2026_12_20_evidence/cases.tsv)
include an extra run of the original code and both new runs against the
original baseline. All configurations and compiled projections matched.
All CPU coordinates matched. All CUDA endpoints met their original
bounds. Only 16 of the 40 CUDA cases in each comparison were exact.
The [49 series exceptions](turn_values_stage1a_2026_12_20_evidence/exceptions.tsv)
remain failures at their original thresholds.

| Arm | CPU accepted | CPU mesh means over bound | CUDA accepted | CUDA moment series over bound |
|---|---:|---:|---:|---:|
| Extra unchanged-code control | 33/40 | 11 | 38/40 | 9 |
| Stage 1a first pass | 34/40 | 13 | 38/40 | 2 |
| Stage 1a repeat | 34/40 | 14 | 40/40 | 0 |

The largest CPU discrepancy was 4.440892098500626e-16. The two first-pass
CUDA exceptions were Float32 spectral beam 1 moments. The derived-scale
`m110000` distance was 1.2491788457966735e-16 against 1.0940661358540768e-16.
The explicit-scale `m000100` distance was 5.541039147410513e-13 against
5.278317464436411e-13. The clean CUDA repeat does not close those failures.
The extra unchanged-code comparison also exceeded the bound for a Float64
PIC moment. There is no deterministic migration signal in these series
and no proof that every deviation is explained. The open ledger row
retains this distinction.

### Reproducing the comparisons

Use a clean checkout of `159011ad` for the original controls, with the
stage 0 archive verified by its own manifest. The additional control uses
`validation/api_migration_preservation.jl` with `precision=both mode=numerics
case=all n=1025 turns=3 repeats=7`, `backend=cpu threads=4` or
`backend=cuda`, and a fresh `out=<control>/<backend>/api`. Run Julia with
`--startup-file=no --project=. --threads=4`. Use the new tree for the
following commands with fresh output directories.

```bash
python3 -B validation/turn_value_preservation.py run "$migrated"
python3 -B validation/turn_value_preservation.py check "$migrated"
ev=docs/history/turn_values_stage1a_2026_12_20_evidence
python3 -B "$ev/compare.py" "$original" "$control" "$migrated" "$report"
```

For this capture independent Julia processes used isolated project
copies and separate first depots. Ramp and noise instruments ran before
removal of a redundant per-element energy field in the strong-scale
receipt. This affected receipt shape alone. The API comparisons use both
reruns after its removal. The later CUDA specialization correction concerns
a changing covariance, absent from these fixtures. The original archive is
untouched. Check the 1,707 raw files kept locally with the
[manifest](turn_values_stage1a_2026_12_20_evidence/SHA256SUMS).

```bash
manifest="$PWD/docs/history/turn_values_stage1a_2026_12_20_evidence/SHA256SUMS"
(cd result/evidence_store/turn_values_stage1a_2026_12_20 && sha256sum --check --quiet "$manifest")
```

## CUDA covariance and specialization

A six-dimensional covariance can move through a point with zero
cross-plane coupling. Giving its kernel a variable coupling tag changed
the first turn even with identical host moments and all six slice vectors
equal. The [two-turn witness](turn_values_stage1a_2026_12_20_evidence/covariance_launch_before.txt)
shows two Float32 x entries changed, and five x and nine y entries in
Float64. Altering only the slice-angle flag did not recover the result.
The [four-way control](turn_values_stage1a_2026_12_20_evidence/covariance_launch.jl)
holds the live object and workspace fixed. Selecting the numeric
construction's moment type on the host restored exact coordinates with
either angle specialization. The [rerun](turn_values_stage1a_2026_12_20_evidence/covariance_launch.txt)
passed 12 assertions on the RTX 4500 Ada. The experiment identifies the
specialization responsible. It does not identify an individual fused
floating-point instruction.

For a bare strong beam and for a frame with one such covariance the
preflight checks both possible kernels before tracking. A single frame
with several independently varying covariances retains a branch per
beam in one kernel. Enumerating all combinations would require up to
two to the number of changing beams in kernel variants. The
[two-beam probe](turn_values_stage1a_2026_12_20_evidence/multiple_covariances.jl)
used four combinations of zero and nonzero coupling. The largest
[distance](turn_values_stage1a_2026_12_20_evidence/multiple_covariances.txt)
from separate numeric CUDA replay was 1.526 units of coordinate scale in
each precision. One unit here is the precision's epsilon times the
larger maximum absolute coordinate at input or replay output. This
comparison uses 32 such units, without an envelope multiplier. It does
not establish bitwise equality in this case.

Run each probe at the repository root with
`julia --project=. --threads=4 --check-bounds=yes` and the linked path.

## Targeted checks and measurements

The [targeted checks](turn_values_stage1a_2026_12_20_evidence/targeted.txt)
include the metadata validators, element help by kind and constructor
(by example for the internal thin strong-beam kernel) and regenerated
snapshot. The tracking backend comparison ran CPU/CPU and CPU/CUDA with
311 instances per precision within the existing G rule. Two rows per
precision have only a CPU arm. No cross-device verdict follows for those
rows. The [four-thread checkpoint with CUDA hidden](turn_values_stage1a_2026_12_20_evidence/hidden.txt)
ran 12 workers and 299 units exactly once, accounting 40/40. Its list of
omitted files and testsets with skips accompanies the result. The
subsequent device specialization, metadata coverage and mixed-segment
changes have separate targeted tests. The full gate on the combined
tree is recorded in the carrying commit.

The [MPI probe](turn_values_stage1a_2026_12_20_evidence/mpi.txt) is the
turn-value block of `test/mpi_seam_check.jl`, first run separately under
MPICH at one and two ranks with two threads per rank. Numeric replay
agreed. Both ranks refused unequal function values and an exception on
one rank before moving any particle. This exercises deterministic sources
in a fixed-energy task.

### D10 on covered kinds

```bash
julia --startup-file=no --project=. --threads=4 profiling/turn_value_refresh.jl
julia --startup-file=no --project=. --threads=4 profiling/turn_value_refresh.jl host
```

The [production table](turn_values_stage1a_2026_12_20_evidence/production.tsv)
compares alternating warm windows on the RTX 4500 Ada at one million
particles and on four CPU workers at 10,000. Both precisions ran a
seven-entry mixed line with six dynamic elements, then 40, 130 and 300
entries with ten thin crab phases. The mixed line includes thin and
finite RF and crab cavities, a Linear6D advance and a three-slice Gaussian.
The host clock measures row fill, validation, realisation and updating
the prepared segment, with `time_ns()` over nine groups of 1,000 turns.
The task clock records complete turns, including synchronization on
CUDA. The reported values are medians. The percentage change in total
time is relative to the plain line. The 1% criterion applies only to
the host share of a CUDA turn. The per-window receipt's
`row_and_realiser_ns_per_turn` has a narrower scope than this benchmark.

* Every paired final state matched bitwise. A constant program makes this
  timing comparison possible. Separate suite cases use changing phases,
  nonzero nominals and split windows to catch a missed refresh.
* Host preparation allocated zero bytes in the least of five groups
  of 100 refreshes on all 16 rows. Compare the earlier 257-particle
  [first probe](turn_values_stage1a_2026_12_20_evidence/smoke_before.tsv)
  with the [slot update](turn_values_stage1a_2026_12_20_evidence/smoke_after.tsv).
  The earlier long CPU line boxed each replacement. A device tuple over
  128 entries also passed through the allocating host fallback. The slot
  now keeps the bare value inline and the converted tuple is updated
  directly.
* All eight CUDA rows met the target. The largest host share was 0.5372%
  on the mixed Float32 line. Complete CUDA turns changed by −0.363% to
  +0.991%. On the 300-entry Float32 line the separate argument conversion
  probe measured 935.71 μs from the raw wrapped argument and 0.245 μs
  from the prepared argument. The mixed row times the fused portion of
  that conversion. The live strong-beam device workspace is still updated
  on each launch. The fast loop prepares its segments once per execution
  window. Short-window setup cost is outside the steady-state clock.
* The Float64 300-entry CPU case was 20.16% slower with the program.
  A [second CPU run](turn_values_stage1a_2026_12_20_evidence/repeat-cpu.tsv)
  gave +14.72% for that case. All eight CPU digests matched the first
  run. Absolute times moved substantially, including plain turns, and
  some rows changed sign. Host refresh in the 300-entry Float64 repeat
  was 221 ns against a 74.63 ms complete turn. The cause of the remaining
  difference in complete-turn timings is open. The stage 1b grid should
  vary the number of active slots, control thread placement and report
  spread before drawing a throughput conclusion.

The prepared finite-cavity and long-line ledger items close for the
covered kinds. The old finite ramp rebuilt the entire line on each step.
Now the numeric PTC replay and mixed-thin tests exercise typed refresh.
The 40, 130 and 300 entry rows and the corrected fast-loop documentation
cover the former tuple-allocation item. The wider conversion and timing
questions remain in the ledger.

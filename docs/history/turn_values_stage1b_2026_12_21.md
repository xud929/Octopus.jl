# Turn values, stage 1b

## Scope and starting point

The owner started this session on December 20 with “Start the hand off”.
[Approval](turn_value_decisions_2026_12_20.md) covers stage 1b only,
including the CPU and CUDA checks, independent review, local commits
and a push after the required gate. The main checkout, tracking ref
and live remote all resolved to `45b829c8473d253ad241fbfaec40ae2dd50c6829`.
The tree and prior gate log matched that commit. The owner's paper
worktree stayed separate. Approval commit `308afd66` has the same sources.

[CPU run 537](https://github.com/xud929/Octopus.jl/actions/runs/50720244549)
passed all six Julia 1.12 shards and the [join](https://github.com/xud929/Octopus.jl/actions/runs/50720244549/job/156537140883)
before source changes. The [job times and annotation](turn_values_stage1b_2026_12_21_evidence/ci.txt)
include MPI 60.8, element tracking 20.7, Float32 rounding 17.3 and
Float64 rounding 21.4 minutes. The join warned about three Node 20
actions running on Node 24. These jobs provide CPU evidence only.

## Coverage

The [API](../public_api.md#turn-values-and-reference-programs) shows how
to drive a gradient and a corrector from one source. The
[neighbour audit](audit_turn_values_stage1b_2026_12_21.md) maps tests
to source changes and records the failures found during review.

* The [registry sweep](turn_values_stage1b_2026_12_21_evidence/targeted.txt)
  finds 246 eligible physical fields on 32 kinds. The new cases add 181
  fields on 25 kinds to the seven kinds covered in stage 1a. In addition
  the sweep checks twelve construction aliases on the solenoid. A line
  supplies structure, and markers and phase-space resets have no own
  physical fields. Missing realisers and unread turn sources still raise
  an error. The sweep starts at the registry even when a method is missing.
* The [negative controls](turn_values_stage1b_2026_12_21_evidence/precheck.txt)
  used separate numeric constructions and a turn source for each builder.
  The two numeric maps differed in every case. The initial runtime
  refused all 72 live constructions in the two precisions. The revised
  [T1 sweep](turn_values_stage1b_2026_12_21_evidence/preview-t1.txt)
  passed 1,049 assertions on an integration checkout. The next 18
  assertions cover shared and independent sources across placement
  overrides and machine snapshots. Numeric construction, task binding,
  refresh and cleanup have zero tolerance here. A mutable beam is compared
  by its physical fields, and a magnet by its selected native map.
* The host computes turn values in Float64. Moving a coefficient across
  zero may change the compiled map even when input tuples stay the same
  length. A fixed configuration selects a finite set of possible native
  layouts. A host tag and fixed storage carry the selected fields. CUDA
  preflight compiles the dispatch over those layouts before the first
  particle moves. The [nine-column table](turn_values_stage1b_2026_12_21_evidence/sweep.txt)
  reproduced the native fields of all 256 numeric maps, using 64 rows
  in each of two bend models and two precisions. On each precision it
  exercised 10 exact and 6 drift-kick layouts. The
  [original](turn_values_stage1b_2026_12_21_evidence/potential-before.txt)
  and [new](turn_values_stage1b_2026_12_21_evidence/potential.txt)
  curved-potential arrays hashed identically over 504 configurations per
  precision, including both signs of zero.
* The [CUDA and CPU integration probes](turn_values_stage1b_2026_12_21_evidence/integrated.txt)
  include static frames and mixed radiation, optics and magnet maps, long
  lines, wrapper walks and the closure check. The
  [binding probes](turn_values_stage1b_2026_12_21_evidence/ap-acc.txt)
  include moving jaws with a task-owned record. The two-accelerator
  control tracks the same physical ring cavity at three locations. At
  the changed kick the exit is 2,593,685,515.553166 eV in Float32 and
  2,593,685,498.4825945 eV in Float64, matching independent numeric
  construction in each precision. The [entry probe](turn_values_stage1b_2026_12_21_evidence/chains.txt)
  contains the two numeric settings. An empty window applies no gain.

The owner held placement and survey variation for stage 4. Harmonic
numbers, shapes, flags, methods and integration choices remain fixed.
The persistent particle-tune variant and the numeric optics object keep
their restrictions. The static knob refusals, the legacy noise interface,
the single-pass model, the reference-program restrictions for MPI and
strong-strong tasks and the separate Perlmutter measurement remain in
place. [Section 9](../design/turn_values.md#9-staging) assigns later work.

## Precision and allocation limits

The [first nested smoke case](turn_values_stage1b_2026_12_21_evidence/first-nested.txt)
failed exact equality on CUDA. The [control](turn_values_stage1b_2026_12_21_evidence/variants.txt)
uses the same 257 particles, four threads and bounds checking. Three
magnets could switch layouts. Their nominal and live host maps were
identical, but a numeric line compiled just one layout at each site.
After six turns the largest absolute difference between CUDA arms was
4.5474735e-13 in Float32 and 2.117582368135751e-22 in Float64. The
largest coordinate-scale distances were 0.968 and 0.662 respectively,
rounded up. One unit is epsilon times the larger maximum absolute
coordinate at input or numeric output. Each CUDA arm passed the existing
G comparison with numeric CPU tracking, `32 * max(envT,1)` units. This
does not establish bitwise device equality or identify a specific
floating-point instruction.

For the **timing** comparison the nested line keeps a fixed skew
coefficient of 0.001 in both arms. This retains the multipole orders
at zero normal strength. The nested smoke test then matched exactly on
both backends at both precisions. The original case remains reproducible
in `variants.jl` and is excluded from exact timing claims.

The [warmed microprobe](turn_values_stage1b_2026_12_21_evidence/all.txt)
read zero bytes in the least of four repeats for all 84 settings. This
does not bound the first calculation of a different design. The
[cold-design probe](turn_values_stage1b_2026_12_21_evidence/designs.txt)
uses 32 new fields between 0.100001 and 0.100033 per row on a 0.21 m
bend with fixed curvature 0.1, three steps and order four. It checks each
against fresh numeric construction. Each new design still needs the
existing 256-bit calculation. The drift-kick route also runs the
survival check. This misses a general zero-allocation goal for a ramp
through previously unseen dipole strengths.

| Type | Model | Median bytes for a new value | Median bytes on a repeat |
|---|---|---:|---:|
| Float32 | exact | 38,712 | 0 |
| Float64 | exact | 39,032 | 0 |
| Float32 | drift-kick | 242,344 | 0 |
| Float64 | drift-kick | 142,424 | 0 |

The first refresh is measured once per new value, each repeat as the
minimum of five. Julia allocation counters are process-wide. The
raw readings keep the outliers. Repeated inputs reuse the bounded design
memo and one previous value per applicable binding. No future source
is evaluated ahead of its turn.

## Preservation

Both original archives verified against their existing manifests
(1,212 files at stage 0, 1,707 at stage 1a). This session made three
two-pass captures. Each used Julia 1.12.4, default bounds checks,
`--startup-file=no --project=. --threads=4`, a separate process per
instrument, the RTX 4500 Ada on CUDA and the same four-thread CPU
configuration. The solver instrument recorded 64 BLAS threads and one
FFTW thread. CPU device status was inactive. Independent processes used
separate first depots. The intermediate and final sources ran in
isolated copies. The final two passes also ran concurrently. Timings in
these archives are not performance measurements.

The [entry](turn_values_stage1b_2026_12_21_evidence/entry.txt),
[intermediate](turn_values_stage1b_2026_12_21_evidence/intermediate.txt)
and [final](turn_values_stage1b_2026_12_21_evidence/verified.txt)
captures produced the same [865 repeatable entries](turn_values_stage1b_2026_12_21_evidence/exact.tsv)
as stage 1a. Compared with stage 0, 841 are identical. The other
[24 coordinate digests](turn_values_stage1b_2026_12_21_evidence/ramp.tsv)
are the already recorded live-energy correction in the changing
`weak_derived` case from turn two. Its largest absolute difference
remains 3.828007737530226e-8. No source, strength, initial-state
or other repeatable digest changed. The CUDA API measurements keep all
24 variable endpoint records per pass in the
[device table](turn_values_stage1b_2026_12_21_evidence/verified-api.tsv).

**The additional observable comparator returned 1 for each capture.**
Each row below compares 40 records per backend to the original stage 0
baseline. Each includes seven alternating split and whole controls.
The original extra run of the unchanged stage 0 code is reused in
all three reports. CPU endpoints matched exactly, and 16 CUDA
endpoints were exact per arm. All CUDA endpoints met the original
twice-control-distance rule. Configurations and compiled projections
were exact. All remaining failures were mesh or moment series. CPU
series require equality and CUDA series retain their own original
bounds. No thresholds were changed.

| Arm | CPU accepted | CPU series over bound | CUDA accepted | CUDA series over bound |
|---|---:|---:|---:|---:|
| Original extra control | 33 | 11 | 38 | 9 |
| Entry | 34 | 8 | 37 | 3 |
| Entry repeat | 34 | 12 | 38 | 2 |
| Before the second review corrections | 34 | 11 | 38 | 3 |
| Intermediate repeat | 35 | 9 | 38 | 2 |
| Stage 1b | 32 | 17 | 38 | 9 |
| Stage 1b repeat | 36 | 10 | 38 | 7 |

The [entry exceptions](turn_values_stage1b_2026_12_21_evidence/entry-exceptions.tsv),
[intermediate exceptions](turn_values_stage1b_2026_12_21_evidence/intermediate-exceptions.tsv)
and [final exceptions](turn_values_stage1b_2026_12_21_evidence/verified-exceptions.tsv)
give every distance and bound. The corresponding `*-cases.tsv` files
include the endpoint verdicts. The largest final CPU difference was
4.440892098500626e-16. The final CUDA exceptions are all beam 1
moments on the Float32 spectral solver. The largest was
1.438437674128204e-13 against 1.0227107822993829e-13 on `m010000`.

### Investigation of the failed series

For each scalar over its bound, the [diagnostic](turn_values_stage1b_2026_12_21_evidence/diagnostic.tsv)
checks the same index across 28 earlier whole windows. These are the
main measurement and three whole-window controls from each of the two
stage 0 passes, the extra unchanged-code run, both stage 1a passes
and both new entry passes. This describes variation without changing
acceptance. All 29 failing CPU values occurred in those samples.
Of 22 failing CUDA values, five occurred exactly, and 21 were within
the sampled range. The remaining value was the explicit-scale
`m110000` on turn three. The initial reference was
1.2709666001483188e-8 and the new value 1.2709664439330688e-8.
Each earlier sample was distinct.

The [independent recomputation](turn_values_stage1b_2026_12_21_evidence/endpoint-moments.tsv)
uses exact rational sums on the saved final coordinates, excluding
lost particles. For that x–px central moment on 952 survivors,
`sum(x*px)/n - sum(x)*sum(px)/n^2` reproduces a difference of
1.562152497166458e-15. The recorded difference was
1.5621525004751805e-15 against 1.016651728384615e-15. This locates
the discrepancy in the final particle states to the precision of
the moment calculation. It does not identify the source of those
particle differences.

The [order probe](turn_values_stage1b_2026_12_21_evidence/order.txt)
repeated the stage 1a experiment. Changing the settlement order
changed a mesh mean by up to 4.440892098500626e-16. Every one of
32 CUDA deposit repeats in each precision changed a grid with zero
clipped charge. The largest cell changes were 9.536743e-6 and
1.0658141036401503e-14. These are plausible sources of variation.
Attribution of individual exceptions remains open in the ledger.

## Other checks

The [targeted run](turn_values_stage1b_2026_12_21_evidence/targeted.txt)
verified the two metadata validators, both help forms on every kind
(using the spec for an internal stored kernel), a regenerated snapshot
and the knob, element, public configuration and symplecticity contracts.
The static element contract decided 630 parameters, 11 with weak evidence.
It could not form perturbations for 36 and could not test 30 whose
candidates were refused. Its 379 knob twins compiled equally and moved
with the knob. These metrics describe a separate static sweep.

The [backend comparison](turn_values_stage1b_2026_12_21_evidence/backend.txt)
ran CPU/CPU and CPU/CUDA. In both Float32 and Float64 it reported
311 instances within G and two additional CPU-only rows per precision.
The [independent finite-difference script](turn_values_stage1b_2026_12_21_evidence/symplectic.txt)
uses the recorded per-case tolerances. The Lorentz pair is
quasi-symplectic. Its inverse residual was 5.421010862427522e-20.
The two [API blocks](turn_values_stage1b_2026_12_21_evidence/api.jl)
also [ran](turn_values_stage1b_2026_12_21_evidence/api.txt).

## D10, host refresh and complete turns

The [driver](../../profiling/turn_value_refresh.jl) ran with four Julia
workers pinned to cores 4–7 and memory bound to NUMA node 0 on the
[measured machine](turn_values_stage1b_2026_12_21_evidence/production.txt).
The RTX 4500 Ada was idle at launch. No other Octopus work ran during
timing. CPU runs used 10,000 particles, CUDA runs one million. The
[before CPU](turn_values_stage1b_2026_12_21_evidence/before-cpu.tsv)
and [before CUDA](turn_values_stage1b_2026_12_21_evidence/before-cuda.tsv)
tables use the starting runtime with the new grid. In both precisions
the grid uses 40, 130 and 300 entries with 1, 10 and 50 active crab
phases, omitting 50 on the shortest line. The
[production table](turn_values_stage1b_2026_12_21_evidence/production.tsv)
adds a seven-entry mixed line including a Gaussian beam, and an
eight-entry line with a nested doublet, corrector, solenoid, thin
sextupole, dispersion and crab kick. The latter has seven active maps.

Each arm warms for two turns with audited execution. Timing alternates
arm order between six windows of six turns, followed by six single
turns. The source holds a constant value so the program and the plain
line can be compared exactly. All 40 pairs remained finite and equal
at both comparison points. The 32 common rows matched both digests on
the earlier runtime. Changing inputs are checked separately by T1 and
the device tests.

The host clock uses `time_ns()` around row evaluation, validation,
realisation and segment refresh. It takes the median of nine groups
of 1,000 calls. The allocation check uses the least of five groups
of 100 calls. All 40 rows measured zero bytes. The host percentage
divides this cost by the median programmed turn in `turn_timings`,
synchronized at turn boundaries on CUDA. The total change compares
the programmed median to the plain median. Two additional wall clocks
include the complete call to `execute!` with setup, divided by the
window length. See [all rows and quartiles](turn_values_stage1b_2026_12_21_evidence/timing-summary.txt)
for the spread. The production TSV retains the individual samples in ns.

| CUDA precision | Maximum host share | Complete turn change | Six-turn window change per turn | One-turn window change |
|---|---:|---:|---:|---:|
| Float32 | 0.53588% | −0.03% to +2.84% | −12.90% to +4.91% | −1.37% to +12.39% |
| Float64 | 0.02425% | −0.18% to +0.69% | −0.22% to +2.11% | −0.22% to +8.41% |

**All 20 production CUDA rows met the strict 1% host target.** The
largest share was the mixed Float32 line. The nested Float32 row had
0.213% host share and +0.51% complete turn change, yet its one-turn
window cost increased by 9.79%. On the 300-entry Float32 row with ten
active phases, converting the raw wrapped argument took 872.85 μs,
the prepared argument 0.320 μs. This separate conversion probe times
the fused argument. On the mixed line the live Gaussian still has its
own launch. The 1% criterion concerns host preparation only. Setup and
the complete-window changes merit separate consideration for short runs.

The 300-entry Float64 CPU row with ten active phases had a +1.22%
complete-turn change before this stage, +1.13% after it. On the latter
run the plain median was 206.44 ms (interquartile range 202.06–210.41 ms)
and the programmed median 208.77 ms (205.44–213.48 ms), with 172 ns of
host refresh. The earlier +20.16% and +14.72% readings in
[stage 1a](turn_values_stage1a_2026_12_20.md) did not recur with pinned
workers. This does not prove placement caused those observations. On
the full CPU grid, the measured complete-turn changes spanned −17.56%
to +5.99%. No general throughput claim follows from the individual signs.

## CUDA-hidden checkpoint

The [four-thread checkpoint](turn_values_stage1b_2026_12_21_evidence/hidden.txt)
on the integrated implementation ran the structural core and 15 selected
files, including both rounding files. All 16 workers finished successfully,
621 units ran exactly once and accounting passed 52/52. The workers
reported 67,960 assertions passed and 108 broken or skipped entries. The
receipt names the 14 omitted files and all 93 testsets with skips or
broken entries. CUDA was hidden on purpose. The pre-existing line
example-parameter skip remains. The checkpoint says nothing about
device execution. The full gate follows on the final tree.

## Reproduction

Run Julia 1.12.4 at the project root. The primary scripts require CUDA.
Use separate first depots for concurrent compilation. Keep one suite
at a time, and leave the machine idle for the timing run. The two
standalone preservation commands use default bounds checking for
coordinate digests. The gate's internal checks use bounds checking.

```bash
e=docs/history/turn_values_stage1b_2026_12_21_evidence
a=docs/history/turn_values_stage1a_2026_12_20_evidence
s=$PWD/result/evidence_store
old=$s/turn_values_stage0_2026_12_20
prior=$s/turn_values_stage1a_2026_12_20
saved=$s/turn_values_stage1b_2026_12_21
root=$PWD
for phase in entry intermediate verified
do
  (cd "$saved/$phase" && sha256sum --check --quiet "$root/$e/$phase-SHA256SUMS")
done
# Run into a new directory. The comparison exits 1 for failed series.
python3 -B validation/turn_value_preservation.py run result/tv1b-new
python3 -B validation/turn_value_preservation.py check result/tv1b-new
cmp result/tv1b-new/summary/exact.tsv "$e/exact.tsv"
python3 -B "$a/compare.py" "$old" "$prior/control" result/tv1b-new result/tv1b-comparison
```

The [stage 0](turn_values_stage0_2026_12_20.md) and
[stage 1a](turn_values_stage1a_2026_12_20.md) records give the original
manifest checks and extra control. The ignored archive has three
subdirectories, `entry` from `308afd66`, `intermediate` from the first
integrated runtime and `verified` from the reviewed sources. To reproduce
the intermediate runtime, use a fresh disposable checkout of the stage
1b commit and `git apply --unidiff-zero -p2 "$e/intermediate.patch"`.
The archive keeps volatile output and full coordinate arrays. To repeat
the diagnostic on the saved data, copy `verified-exceptions.tsv` into
an empty scratch directory and use that directory for the second
argument of `observables.py`. Regenerated raw archive paths, timings
and variable series need not match.

```bash
mkdir -p result/tv1b-diagnostic
cp "$e/verified-exceptions.tsv" result/tv1b-diagnostic/
python3 -B "$e/observables.py" "$saved" result/tv1b-diagnostic
julia --startup-file=no --project=. --threads=4 "$e/targeted.jl"
julia --project=. --threads=4 validation/symplecticity_validation.jl
OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --project=. --threads=4 validation/tracking_backend_consistency.jl
julia --startup-file=no --project=. --threads=4 "$a/control_order.jl"
for probe in api all sweep designs potential limits raw-shape
do
  CUDA_VISIBLE_DEVICES= julia --startup-file=no --project=. --threads=4 --check-bounds=yes "$e/$probe.jl"
done
julia --startup-file=no --project=. --threads=4 --check-bounds=yes "$e/variants.jl"
numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. --threads=4 \
  -L "$e/affinity.jl" profiling/turn_value_refresh.jl
python3 -B "$e/summarize.py"
```

For the pre-change controls, run `precheck.jl` and `chains.jl` from
the evidence directory with `--project=.` in the old `308afd66` checkout.
Repeat the timing command from that checkout using the new driver
by absolute path with arguments `crab host` and `crab device`.
The affinity prelude is specific to the measured Linux host.

The final CUDA-active four-thread full gate, tree id, exclusions, log
hash and worker accounting are recorded in the carrying commit message.

# Turn values, stage 3

## Scope and starting state

The owner opened [stage 3](../design/turn_values.md#9-staging) on
2026-12-21. The clean checkout, tracking ref and live GitHub main all
resolved to `be17e6c3f98cbe0d8d0a34261ef1426ab496ab92`. The stage 2
gate tree and SHA-256 matched. The paper worktree was at `800d7465`.
There was no active local gate, launcher or GPU work at entry.
[CPU run 539](https://github.com/xud929/Octopus.jl/actions/runs/50838308901)
was still running. Its six Julia 1.12 shards and accounting join
subsequently passed. The [job times and minutes per file](turn_values_stage3_2026_12_21_evidence/ci.txt)
include the Node 20 warning. These jobs provide CPU evidence only.

The approval commit is `13d2dd29`. The [independent review and
neighbour audit](audit_turn_values_stage3_2026_12_21.md) describe the
pre-correction failures, changes, test coverage and formulas. This
stage changes host preparation, policy resolution and the task lifetime
of an input. No collision model, element map or tracking tolerance
changed.

## What users can do

Use [a generator](../public_api.md#generators-and-buffering) to drive
a physical input from a recurrence. A custom Julia iterator takes a name
and nominal value. It must keep its evolving state in the value returned
by `iterate`, which must have a stable type and support copying.
`RandomWalk` takes a step rms and `OrnsteinUhlenbeck` takes a stationary
rms and correlation time in turns. Both take a positive explicit
`rng_id` and optional lane. Each first step uses counter turn zero.
Use one declaration for a shared process.

A successful nonempty execution owns its generators across calls. Each
sequence has a working state and delayed history independent of the
segment cache. A recompile or beam change does not reset the sequence.
The task commits the new position after the output tail, together with
the absolute turn. An interruption can leave the beam moved and a
complete prefix of rows in the artifact. A retry needs the original
entrance coordinates. The artifact's `state` group stays reserved.
Snapshotting a generator, seeking through one or continuing it on a
different task is refused. An addressable source still supports
`start_turn`.

Every policy accepts `turn_value_buffer`. Zero evaluates the current
row. Positive K prepares at most K rows at a time, never past the window.
`:auto` shares 64 MiB per process among overlapping automatic windows
and both beams. Use integer division by the total bytes in one row,
bounded by the requested turns with at least one row for a nonempty
window. A concurrent call with insufficient space for a row is refused.
The explicit size is independent of this automatic limit.

The recorder reads the live registers after the turn has tracked and
uses its own output capacity. Each ordinary MPI fill compares a digest,
with a per-turn validation vote and a row fallback on disagreement. The
multi-process policy's storage-aware report also retains its shard rule.
The option contract probes a zero-length corrector, with the independent
kick sum, storage and fill counts required to agree. A nondefault
request without a plan is recorded as inactive.

## Checks on the implementation

All Julia runs used 1.12.4 on the RTX 4500 Ada host. Separate checkouts
and private first depots isolated the implementation and validation runs.
The CPU pool had four threads unless indicated. Data capture and targeted
checks could run concurrently. None of their timings enter the production
measurements.

* [Targeted validation](turn_values_stage3_2026_12_21_evidence/verify01-targeted.txt)
  checked both help forms, element and configuration metadata, 246 eligible
  fields in 32 kinds, the reference program and the generated registry.
  Knob, element, public configuration and symplecticity contracts passed.
  The element sweep checked 630 parameters. It left 36 without an available
  perturbation and 30 whose alternatives were refused. The
  [finite differences](turn_values_stage3_2026_12_21_evidence/verify01-symplectic.txt)
  retain their per-case tolerances and separate Lorentz inverse check.
* [The initial extraction](turn_values_stage3_2026_12_21_evidence/focused01.txt)
  covered 14 blocks with two deliberate CUDA skips. The
  [CUDA-active extraction](turn_values_stage3_2026_12_21_evidence/active.txt)
  passed 5,762 assertions in 19 blocks, including all 4,243 assertions in
  the table of two task types, both precisions, both backends and all four
  buffer settings. The [additional checks](turn_values_stage3_2026_12_21_evidence/extra.txt)
  cover competing tasks, changing segments and two review regressions.
  They ran with CUDA hidden and minimal compilation. Extracts omit all
  unnamed testsets.
* [Thread replay](turn_values_stage3_2026_12_21_evidence/thread.jl)
  ran the same 10,000 particles through 9 and 31 turns. All 16 cases
  gave the same series and coordinate hashes at
  [one](turn_values_stage3_2026_12_21_evidence/verify02-thread1.tsv)
  and [four](turn_values_stage3_2026_12_21_evidence/verify02-thread4.tsv)
  threads. The run checked the recorded worker count, both precisions,
  Philox and SplitMix, and the actual K and fill counts.
* The [two-rank check](turn_values_stage3_2026_12_21_evidence/mpi.txt)
  exercised the turn-value section of `test/mpi_seam_check.jl` alone.
  Each rank returned eight cases and eight refusals. The test compared
  both task kinds across contiguous windows, repositioned a function,
  and interrupted a generator on just one rank. The scratch MPI environment
  warned that its CUDA runtime 13.3 and compiler 13.0 differed. CUDA
  was hidden for this CPU check.
* The [Gaussian](turn_values_stage3_2026_12_21_evidence/verify02-strong_strong_gaussian.txt)
  and [PIC cache](turn_values_stage3_2026_12_21_evidence/verify02-strong_strong_pic_cache.txt)
  checks used 1,000 particles, three slices and two turns, with relative
  tolerance 10⁻¹⁰. Both CPU and CUDA PIC histories were (17,18,1).
  The [moment check](turn_values_stage3_2026_12_21_evidence/verify02-moment_observer.txt)
  measured a maximum relative difference of 1.67×10⁻¹³ over 28 columns
  and 100,000 particles, below 5×10⁻¹².
* The [spectrum check](turn_values_stage3_2026_12_21_evidence/verify01-spectra.txt)
  returned slopes 0.9839 and 0.0102 on 65,536 turns, within 1 ± 0.15 and
  0 ± 0.2, and pink rms 0.9054 within [0.8,1.25]. The independent
  [noise script](turn_values_stage3_2026_12_21_evidence/verify01-noise.txt)
  passed all 273 checks. The [crab harness](turn_values_stage3_2026_12_21_evidence/verify01-harness.txt)
  read back 128 turns with 512 particles and Rayleigh pink spectral amplitudes.
  The [crab](turn_values_stage3_2026_12_21_evidence/verify02-crab_cavity_noise.txt)
  and [machine](turn_values_stage3_2026_12_21_evidence/verify02-weak_strong_machine_description.txt)
  examples each recorded two CUDA turns. The
  [API example](turn_values_stage3_2026_12_21_evidence/verify02-public.txt)
  checked the second window's delayed field against the first window's walk.

The [tracking driver](turn_values_stage3_2026_12_21_evidence/verify01-backend.txt)
ran CPU/CPU and CPU/CUDA at the 10,000-particle comparison point. All
311 compared cases per precision met the rounding policy's G rule.
The two larger BBSCL cases in each precision run on CPU only. Equal
backend checks use their own tolerances and cannot judge G.

The [CUDA-hidden checkpoint](turn_values_stage3_2026_12_21_evidence/hidden.txt)
ran the structural core and 20 selected files at four threads. All
21 workers passed, with 82,310 assertions and 142 skipped or broken
entries. Accounting passed 67/67 with 787 testset units run exactly
once. The receipt lists all 9 omitted files and the 124 testsets with
skipped or broken entries. CUDA was deliberately hidden. The existing
`:line` example-parameter skip remains. The full gate covers the final
tree with CUDA active.

## Preservation

All 1,212 archived stage 0 members and 1,220 stage 2 members matched
their original manifests. The [stage 3 manifest](turn_values_stage3_2026_12_21_evidence/SHA256SUMS)
verified all 1,220 members in
`result/evidence_store/turn_values_stage3_2026_12_21`.
The [launches](turn_values_stage3_2026_12_21_evidence/launches.txt)
ran fresh captures twice on each backend with the stage 2 settings.
The instrument uses default Julia bounds checking, four threads, one
rank, and the same backend and precision on both sides of a comparison.
The API workload uses 1,025 and 1,153 particles where applicable, three
turns, seven whole and split controls, a 128-thread CUDA request, and
40 records per backend and pass. The
[receipt control](turn_values_stage3_2026_12_21_evidence/receipt_check.py)
[rejected seven corruptions on each backend](turn_values_stage3_2026_12_21_evidence/receipt_check.txt).
Only verified additions to the unbuffered receipt are omitted from
the cross-stage configuration comparison.

**All 865 repeatable keys matched stage 2.** The
[collector](turn_values_stage3_2026_12_21_evidence/check.txt) produced
the identical [exact projection](turn_values_stage2_2026_12_21_evidence/exact.tsv)
and the same [96 differences from stage 0](turn_values_stage2_2026_12_21_evidence/changes.tsv).
These are the 24 earlier changes in 7a and the 72 D8 changes. No new
entry changed. The [RF and crab comparisons](turn_values_stage3_2026_12_21_evidence/stage2/fixtures.tsv)
include the CPU two-beam fixture. No [ramp state](turn_values_stage3_2026_12_21_evidence/stage2/ramp.tsv)
changed. All [recorded draws](turn_values_stage3_2026_12_21_evidence/stage2/draws.tsv)
agreed. Every initial particle hash, compiled projection and common
configuration matched. The [API endpoint table](turn_values_stage3_2026_12_21_evidence/api.tsv)
retains both passes and control distances. Twenty-four CUDA records showed
repeat variation. Their endpoints are judged against the original control
rule and are excluded from the repeatable keys.

**Both additional observable comparisons returned 1.** The
[stage 2 comparison](turn_values_stage3_2026_12_21_evidence/stage2-comparison.txt)
holds CPU observables to exact equality and individual CUDA quantities
to twice the larger of their two measured control spreads. No
stage 2 to stage 3 endpoint missed its bound. The table counts accepted
[whole records](turn_values_stage3_2026_12_21_evidence/stage2/cases.tsv)
out of 40 on each backend, including the diagnostics.

| Comparison | CPU | CUDA | Largest CPU endpoint difference | Largest CUDA endpoint difference |
|---|---:|---:|---:|---:|
| Stage 2 against its repeat | 33 | 39 | 0 | 1.862645×10⁻⁹ |
| Stage 2 against stage 3 | 34 | 37 | 0 | 1.862645×10⁻⁹ |
| Stage 2 against stage 3 repeat | 35 | 39 | 0 | 1.862645×10⁻⁹ |
| Stage 3 against its repeat | 33 | 37 | 0 | 9.313226×10⁻¹⁰ |

The [exceptions](turn_values_stage3_2026_12_21_evidence/stage2/exceptions.tsv)
are confined to CPU mesh diagnostics and CUDA moments. CPU mesh values
differed by at most 4.440892098500626×10⁻¹⁶. The two cross-stage passes
had 14 and 10 such differences. The stage 3 repeat had 16. The first
cross-stage CUDA pass exceeded three moment bounds. The Float32 Gaussian
PIC and PIC differences were 3.4611×10⁻¹⁷ and 6.6781×10⁻¹⁵ against
1.5586×10⁻¹⁷ and 5.7785×10⁻¹⁵. The Float64 spectral beam 2 moment
`m010001` differed by 1.6543612251060553×10⁻²⁴ with a zero measured
floor. The same quantity differed by the same amount across stage 3
repetitions. The second cross-stage pass missed one Float32 spectral
moment. Leave individual causes open. Repeat variation alone cannot
identify the reduction order of a particular sample.

The [historical comparison](turn_values_stage3_2026_12_21_evidence/stage0-comparison.txt)
additionally sees the earlier [changed draws](turn_values_stage3_2026_12_21_evidence/stage0/draws.tsv)
and their endpoint effects. Its
[exceptions](turn_values_stage3_2026_12_21_evidence/stage0/exceptions.tsv),
[case table](turn_values_stage3_2026_12_21_evidence/stage0/cases.tsv),
[RF and crab fixtures](turn_values_stage3_2026_12_21_evidence/stage0/fixtures.tsv)
and [ramp states](turn_values_stage3_2026_12_21_evidence/stage0/ramp.tsv)
retain the original criteria. Unused fixture cells are marked `NA` in the
archived TSVs and left empty by the driver. Run
`python3 -B "$e/summarize.py" "$e"` to regenerate the
[per-product counts](turn_values_stage3_2026_12_21_evidence/summary.txt).
The separate comparison remains open in the ledger. Its exit status
does not change the result of the package test gate.

## Host and end-to-end costs

### Constant program against a static line

[The refresh driver](../../profiling/turn_value_refresh.jl) ran at
`13d2dd29` and with the integrated source. The four default threads were
pinned to CPUs 4–7 with memory on NUMA node 0. See the
[baseline settings](turn_values_stage3_2026_12_21_evidence/baseline.txt)
and [stage 3 settings](turn_values_stage3_2026_12_21_evidence/grid.txt).
During baseline acquisition another job started on
[cores 16–29](turn_values_stage3_2026_12_21_evidence/baseline-load.txt).
The two jobs shared a machine. No other GPU job was present in that sample.
The later measurements ran separately from validation and the suites.
The timings cannot establish a causal change in throughput.

The [baseline](turn_values_stage3_2026_12_21_evidence/baseline.tsv) and
[stage 3 grid](turn_values_stage3_2026_12_21_evidence/grid.tsv) cover
10,000 CPU and one million CUDA particles in each precision. The lines
have 40, 130 or 300 entries with 1, 10 or 50 active phases where they fit.
A seven-entry mixed line and eight-entry nested line complete the grid.
Each compares a constant program at zero lookahead to the equivalent
static values. The host clock covers evaluation and segment refresh,
taking the median of nine groups of 1,000 calls. Allocation is the
minimum over five groups of 100. The tracking clock uses 36 synchronised
turns. The separate window clock includes setup and the entire call.
Six repetitions alternate the order of the two arms.

All 40 regular and 40 single-turn coordinate digests matched between
revisions. Both measured zero allocation for 100 warm refreshes in
every case. The table reports the maximum host fraction on each revision
and the range of changes against the static arm within stage 3. The
six-turn column uses the median of the stored window samples, rounded
to nanoseconds. The other columns use the driver's medians.

| Backend and type | Peak host before | Peak host after | Tracked turn | Six-turn call | One-turn call |
|---|---:|---:|---:|---:|---:|
| CPU Float32 | 0.1665% | 0.0799% | −4.27 to +4.77% | −4.22 to +8.60% | −4.74 to +6.58% |
| CPU Float64 | 0.1072% | 0.1750% | −14.28 to +9.39% | −27.67 to +18.47% | −2.71 to +8.46% |
| CUDA Float32 | 0.6158% | 0.5378% | −5.73 to +1.16% | −14.30 to +3.20% | −31.53 to +8.84% |
| CUDA Float64 | 0.0309% | 0.0280% | −0.50 to +1.03% | +0.04 to +2.41% | −5.57 to +7.20% |

All 20 CUDA cases met the strict 1% host target. The mixed line had
the largest host share on both devices in each precision. The CPU
Float64 maximum host cost went from 2.49 to 3.91 μs. Short windows
continue to pay setup costs that the host fraction does not include.

### A shared walk and delayed Ornstein–Uhlenbeck process

[The generator driver](turn_values_stage3_2026_12_21_evidence/generator_cost.jl)
uses ten cavities among 40 entries. All ten read the same phase,
a walk plus a two-turn delayed drift and a fixed offset. Both processes
use Philox at seed 42. The [launch](turn_values_stage3_2026_12_21_evidence/generator.txt)
uses the same affinity and particle counts as the grid. After three
warmup turns it samples 1,000 refreshes per timing and 100 per allocation
measurement. Every sample starts with zero fills. It checks the resulting
fill count and generator positions. The independent complete calls
alternate arm order for six repetitions each at nine turns and one turn.

The [first experiment](turn_values_stage3_2026_12_21_evidence/generator_first.jl)
warmed up inside one 10,500-turn window.
[Its automatic sample](turn_values_stage3_2026_12_21_evidence/generator_first.tsv)
measured reads of prepared rows only. In particular, 178 ns on CUDA
Float32 excluded the fill. That result was set aside. The
[corrected samples](turn_values_stage3_2026_12_21_evidence/generator.tsv)
start a fresh window for each timed group and include all refills.
Allocation during setup and the cost of copying committed iterator state
belong to the complete call. The host microbenchmark measures warm
refresh after setup. Every 100-refresh sample minimum was zero bytes.

Each cell below gives K in order 0, 1, 7, automatic. The two right
columns are wall time per turn, including setup. Coordinates matched
exactly for every K within each backend and precision.

| Backend and type | Host ns per turn | Nine-turn call, μs | One-turn call, μs |
|---|---:|---:|---:|
| CPU Float32 | 471 / 487 / 780 / 777 | 2652 / 2141 / 2697 / 2469 | 4797 / 4826 / 4695 / 4759 |
| CPU Float64 | 514 / 539 / 524 / 535 | 1950 / 1954 / 1951 / 2596 | 5004 / 5029 / 5077 / 5005 |
| CUDA Float32 | 462 / 494 / 480 / 476 | 876 / 863 / 878 / 857 | 1042 / 1076 / 1143 / 1183 |
| CUDA Float64 | 494 / 529 / 614 / 780 | 8370 / 8367 / 8357 / 8367 | 8781 / 8718 / 8715 / 8736 |

The host measurements span 462–780 ns on CUDA. Their ratios to the
nine-turn calls' median tracked turns are at most 0.0611%. This is
a comparison of clocks at different window lengths. The raw samples
show variation within individual arms and no consistent advantage for
a positive setting. The default stays zero. Use
`python3 -B "$e/timing.py" "$e"` for the [summary](turn_values_stage3_2026_12_21_evidence/timing.txt).

## Reproduction

Run the following at the project root. Use a fresh output directory for
each capture and keep the backend, precision, bounds checks and thread
count fixed. The archived runs used the collector's commands in separate
processes with private first depots. The comparison scripts use Python
3.11 and leave the reference files unchanged.

```bash
e=docs/history/turn_values_stage3_2026_12_21_evidence
prior=docs/history/turn_values_stage1b_2026_12_21_evidence
old=result/evidence_store/turn_values_stage2_2026_12_21
new=result/tv3-new
python3 -B validation/turn_value_preservation.py run "$new"
python3 -B validation/turn_value_preservation.py check "$new"
cmp "$old/summary/exact.tsv" "$new/summary/exact.tsv"
python3 -B "$e/receipt_check.py" "$new"
python3 -B validation/turn_value_distances.py "$old" "$new" result/tv3-vs-2
python3 -B validation/turn_value_distances.py result/evidence_store/turn_values_stage0_2026_12_20 "$new" result/tv3-vs-0
julia --startup-file=no --project=. --threads=4 "$prior/targeted.jl"
for n in 1 4
do
    julia --startup-file=no --project=. --threads="$n" "$e/thread.jl" > "result/tv3-threads-$n.tsv"
done
for f in tracking strong_strong_gaussian strong_strong_pic_cache moment_observer
do
    OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --startup-file=no --project=. --threads=4 "validation/${f}_backend_consistency.jl"
done
julia --startup-file=no --project=. --threads=4 validation/symplecticity_validation.jl
julia --startup-file=no --project=. --threads=4 validation/turn_modulation_spectra.jl
julia --startup-file=no --project=. --threads=4 validation/crab_cavity_noise_response.jl noise out=result/tv3-new-noise
OCTOPUS_TURNS=128 OCTOPUS_N_MACRO=512 OCTOPUS_RESULT_DIR=result/tv3-new-harness \
OCTOPUS_NOISE_RULE=spectral OCTOPUS_SPECTRUM=pink OCTOPUS_SPECTRAL_AMPLITUDES=rayleigh \
julia --startup-file=no --project=. --threads=4 test/examples/crab_cavity_noise.jl
julia --startup-file=no --project=. --threads=4 examples/crab_cavity_noise.jl
julia --startup-file=no --project=. --threads=4 examples/weak_strong_machine_description.jl
for f in "$e/generator_cost.jl" profiling/turn_value_refresh.jl
do
    numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. --threads=4 -L "$prior/affinity.jl" "$f"
done
```

Use `13d2dd29` and the same profiling command for the baseline grid.
Run one suite at a time. The commit carrying the next handoff reports
the CUDA-active four-thread full gate on the final batch tree.

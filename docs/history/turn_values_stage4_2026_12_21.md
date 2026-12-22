# Turn values, stage 4

## Starting state and scope

The owner started [stage 4](../design/turn_values.md#9-staging) on
2026-12-21. The clean checkout and tracking and live main refs agreed
at `c0dd63448a8ddbf982a3a8863400b045000ea536`. The separate paper worktree
was clean at `800d7465`. No local gate, MPI launcher or GPU compute job
was running. The tree and log digest in the carrying commit matched.
All 1,220 archived stage 3 members and 1,212 stage 0 members verified.
[CPU run 540](https://github.com/xud929/Octopus.jl/actions/runs/50872164144)
passed six Julia 1.12 shards and the accounting join. The
[join notice](turn_values_stage4_2026_12_21_evidence/ci.txt)
records minutes per file and the Node 20 warning. It covers no CUDA
tests. Commit `4383edad` records approval.

Users can now [move an element or a whole assembly](../public_api.md#turn-values-and-reference-programs)
from an expression in the same row as the magnet strengths or cavity
phase. See the [public example](turn_values_stage4_2026_12_21_evidence/public.jl)
and the [executed labels and values](turn_values_stage4_2026_12_21_evidence/verify04-green.txt).
The [independent review and neighbour audit](audit_turn_values_stage4_2026_12_21.md)
covers the wider interfaces from stages 1 through 4. The flat energy
model stays in force. Per-cavity references, new ramp routes, spectral
caching, generator restart and Perlmutter measurements remain separate.

## Placement and survey decisions

A body can change strength, a placement can move, and a girder can move
around both. The three share the plan's current row. The new placement
cell holds two faces and a design roll. It does not own the enclosed
map. A bind can still replace an aperture's record or an RF cavity's
path-length share. A Gaussian still owns its live moment and slice
storage. A zero error bypasses the corresponding face, even for a
particle without a real longitudinal momentum. The flags have fixed
types over the window, so a change through zero does not switch
kernel types. Existing magnet and Gaussian variants keep their own
selection rules.

The [arc survey](../theory/arc_survey_and_velocity_slip.md) and
[floor plan](../theory/floor_plan_survey.md) have different consumers.

* The shared arc traversal in `src/tasks/Tasks.jl` reads the merged
  length of each placement or the arc of an existing runtime. It
  descends assemblies. Lines derive their length and collision markers
  contribute zero. The stored L of a bend is the arc. A rectangular
  bend given a chord converts it at construction. A patch's spatial
  displacement does not enter this sum.
* For kick positions sᵢ at the centres of the ring cavities, take
  Δsᵢ = sᵢ − sᵢ₋₁ and Δs₁ = C − sₙ + s₁. The terms telescope to C,
  including a zero-voltage cavity. The revolution frequency β₀c/C
  times harmonic h gives k = 2πhβ₀/C in inverse metres. The RF bind
  must start from an unresolved harmonic each time C changes. Reusing
  a previously resolved finite k skips that calculation.
* Entry arc positions locate apertures, line observers and collisions.
  Weak-strong luminosity uses the centre of the strong beam. A pair
  of collision lines has two independent coordinates. Probe and
  luminosity positions are attributes of the product group. The loss
  writer also takes an aperture-position vector. A single set of
  positions cannot describe a moving survey through a window.
* The floor step uses L and curvature h, plus the design roll. A patch
  contributes its translations, three angles and rotation convention.
  Fields such as b0 and body alignment errors do not bend the design
  frame. For rigid assemblies the reference lies at the entrance
  under MAD-X or at the arc centre under Bmad. A moving design roll
  requires recomputing the relevant composed frames. The plan caches
  unrolled local steps and the enclosing roll paths. It reuses the
  floor-plan fold, including the partial arc to the centre. A fixed
  design keeps its precomputed frames.

### What the existing rebind costs

[The control driver](turn_values_stage4_2026_12_21_evidence/survey.jl)
alternates two already constructed numeric geometries. It measures
the existing host operations before admitting more live inputs. One
entry contains a girder with a bend and a drift. The bend changes from
(L, h) = (1, 0.125) to (1.5, 0.25) in metres and inverse metres.
The first RF kick is at zero, the second at 2 or 2.5 m. On the
40-entry line the circumference goes from 36 to 36.5 m. The first
share stays 34 m, the second changes by 0.5 m. The aperture, probe
and weak-strong positions move by 0.5 m and the appended collision
marker tracks C. The benchmark checks those identities and k exactly
in each type, and records both sets of frame hashes.

[Measured medians](turn_values_stage4_2026_12_21_evidence/survey.tsv)
are microseconds per call. Each clock used nine samples of fifty calls,
alternating geometries within each sample. Allocation is the minimum
over five groups of twenty calls. The full line bind includes the arc
measurement's work, the aperture walk, reference chain and binding
summary. The separate metadata clock covers the four position consumers
above. Neither includes file I/O, construction, tracking or a solver.
The frame clock concerns just the two-member girder. The columns
overlap and should not be added into a total turn cost.

| Precision | Entries | RF survey | Line bind | Bytes per line bind | Girder | Positions |
|---|---:|---:|---:|---:|---:|---:|
| Float32 | 40 | 40.64 | 71.96 | 278752 | 3.10 | 29.37 |
| Float32 | 130 | 47.70 | 277.08 | 483760 | 3.46 | 89.75 |
| Float32 | 300 | 91.66 | 717.14 | 1955832 | 4.35 | 278.16 |
| Float64 | 40 | 51.38 | 86.69 | 384352 | 3.18 | 37.17 |
| Float64 | 130 | 47.81 | 271.67 | 551408 | 3.72 | 75.25 |
| Float64 | 300 | 97.48 | 545.26 | 2111672 | 2.92 | 315.02 |

Keep length, curvature, bend angle and spatial patch changes refused
by name pending the owner's decision. The one-percent CUDA refresh
target does not decide this question. One option is to keep these
quantities fixed within a window and use explicit numeric lattices
between runs, with separate outputs for distinct geometries. Another
is to develop a typed per-turn survey with an ordered prefix sum,
unresolved RF inputs, refreshed magnet designs and per-turn positions
in a versioned artifact. Measure that implementation separately.
Curvature changes at fixed arc could be considered independently of
length changes since only the latter move the arc coordinates. The
measurements cover the existing full bind. An incremental design would need its own measurements.

## Verification

Julia 1.12.4 ran with four default threads on the RTX 4500 Ada host,
except for the single-thread control. The development captures used
separate checkouts and private first depots. They ran concurrently,
so their timings are not performance results. The
[recorded settings and contract results](turn_values_stage4_2026_12_21_evidence/verify04-targeted.txt)
include both element help forms, element and configuration metadata,
the reference-program probe and a byte-identical registry snapshot.
The field boundary identified 477 eligible declared inputs in 34
kinds, including 231 placement fields. T1 also checks constructor
aliases. The knob, element parameter, public configuration and
symplecticity contracts passed. The parameter-effectiveness check
verified 630 parameters. It could not perturb 36 and found no
admissible alternative for 30. Those 66 remain unverified by that
contract. [Finite differences](turn_values_stage4_2026_12_21_evidence/verify04-symplectic.txt)
retain their individual tolerances and a separate Lorentz inverse check.

The [first extraction](turn_values_stage4_2026_12_21_evidence/active01.txt)
used a new bitwise trajectory assertion on CUDA. Four comparisons
failed, at nominal and after three turns in both precisions.
A static zero transform disappears from a kernel, while a live one
can switch on later. The two specialised kernels can contract products
differently. The [device replay](turn_values_stage4_2026_12_21_evidence/precision.jl)
checks the adapted numeric maps bitwise at each turn. It measures
a trajectory difference by coordinate as max|live − static| divided
by eps(T) × max|static|. The allowance is the existing G base
constant 32 without envelope enlargement. This diagnostic compares
two kernels on one device. It does not measure error against the
exact physical map.

[All 20 checks](turn_values_stage4_2026_12_21_evidence/precision.txt)
passed. The nominal maximum was 0.764 in each precision. The moving
maxima were 1.528 in Float32 and 3.055 in Float64. Omitting motion
deliberately gave 1.48×10⁶ and 7.94×10¹⁴. CPU trajectories and the
body and frame inputs retain exact comparisons. No existing acceptance
threshold changed. The CPU and CUDA coordinates of a comparison are
never pooled.

[Thread replay](turn_values_stage4_2026_12_21_evidence/thread.jl)
compared 10,000 particles across two windows of 9 and 31 turns on
[one worker](turn_values_stage4_2026_12_21_evidence/thread1.tsv)
and [four](turn_values_stage4_2026_12_21_evidence/thread4.tsv).
Both digests matched on all 16 combinations of precision, counter
method and buffer. The driver checks the actual workers, fills,
seed and method. The [two-rank run](turn_values_stage4_2026_12_21_evidence/mpi.txt)
checked eight cases and twelve refusals per rank. The CPU-only
scratch environment warned that the CUDA runtime package was 13.3
and its compiler package 13.0. CUDA was hidden. The interrupted cases
warned about the expected two complete rows of nine requested.

* The [Gaussian](turn_values_stage4_2026_12_21_evidence/verify04-strong_strong_gaussian.txt)
  and [PIC](turn_values_stage4_2026_12_21_evidence/verify04-strong_strong_pic_cache.txt)
  comparisons used 1,000 particles, three slices and two turns. Both
  used relative tolerance 10⁻¹⁰. The PIC cache histories were (17,18,1)
  on both backends. The [observer check](turn_values_stage4_2026_12_21_evidence/verify04-moment_observer.txt)
  measured maximum relative error 1.67×10⁻¹³ against 5×10⁻¹² over
  28 columns and 100,000 particles.
* The [spectra](turn_values_stage4_2026_12_21_evidence/verify04-spectra.txt)
  over 65,536 turns gave white and pink slopes 0.9839 and 0.0102
  against 1 ± 0.15 and 0 ± 0.2. Pink rms was 0.9054 in [0.8,1.25].
  The [noise driver](turn_values_stage4_2026_12_21_evidence/verify04-noise.txt)
  passed 273 checks. The [CPU harness](turn_values_stage4_2026_12_21_evidence/verify04-harness.txt)
  recorded 128 turns on 512 particles with Rayleigh pink spectral
  amplitudes. The [crab example](turn_values_stage4_2026_12_21_evidence/verify04-crab_cavity_noise.txt)
  and [machine example](turn_values_stage4_2026_12_21_evidence/verify04-weak_strong_machine_description.txt)
  each recorded two CUDA turns.

The [final extraction](turn_values_stage4_2026_12_21_evidence/active04.txt)
ran 32 blocks with 7,563 assertions on the integrated source with CUDA
active. T1 contributed 2,345 assertions and the buffer block 4,247.
The mixed-frame allocation pin, schedule, recompile and replay
controls ran alongside the wrapper walks. These extracts omit
unselected testsets. The
[tracking driver](turn_values_stage4_2026_12_21_evidence/verify04-backend.txt)
reported 311 instances per precision within G on CPU/CPU and CPU/CUDA
at the 10,000-particle setting, with two additional CPU-only entries
per precision. CPU/CPU uses its own tolerance. G uses 32 × max(envT,1)
ulps of the coordinate scale. The package gate has separate exact
reference checks and reports its exclusions in the carrying commit.

The [CUDA-hidden checkpoint](turn_values_stage4_2026_12_21_evidence/hidden.txt)
ran the structural core and 22 selected files at four threads. All
23 workers passed, with 83,391 assertions and 147 skipped or broken
entries. Accounting passed 73/73 with 822 testset units run exactly
once. The receipt lists all 7 omitted files and the 129 testsets with
skipped or broken entries. CUDA was deliberately hidden. The existing
`:line` example-parameter skip remains. The full gate covers the final
tree with CUDA active.

## Preservation

[Both passes](turn_values_stage4_2026_12_21_evidence/launches.txt)
used the stage 3 instruments with four threads, default bounds checking
and one rank, holding backend and precision fixed within each comparison.
The API fixture used both precisions, a request of 1,025 macroparticles
(1,153 on the other beam), three turns and seven whole and split
controls. The ramp used 257 particles and six turns. Every element of
the [1,220-member manifest](turn_values_stage4_2026_12_21_evidence/SHA256SUMS)
verified in `result/evidence_store/turn_values_stage4_2026_12_21`.
The [receipt controls](turn_values_stage4_2026_12_21_evidence/receipt_check.txt)
rejected seven corruptions per backend.

All [865 repeatable entries](turn_values_stage4_2026_12_21_evidence/check.txt)
matched stage 3 byte for byte. The [projection](turn_values_stage2_2026_12_21_evidence/exact.tsv)
and [96 historical changes](turn_values_stage2_2026_12_21_evidence/changes.tsv)
are unchanged from the stage 2 migration. We compared initial
particles, source and launch configuration and compiled projections
before comparing outputs. The [draws](turn_values_stage4_2026_12_21_evidence/stage3/draws.tsv)
and [fixtures](turn_values_stage4_2026_12_21_evidence/stage3/fixtures.tsv)
agree. The [ramp difference file](turn_values_stage4_2026_12_21_evidence/stage3/ramp.tsv)
has no data rows. The [two API passes](turn_values_stage4_2026_12_21_evidence/api.tsv)
show repeat variation in 24 CUDA cases. Those endpoints are judged
against their measured controls, outside the bitwise set.

**The additional [stage 3 comparison](turn_values_stage4_2026_12_21_evidence/stage3-comparison.txt)
returned 1.** All [coordinate endpoints](turn_values_stage4_2026_12_21_evidence/stage3/cases.tsv)
met their criteria. Including diagnostics gives the following whole
record counts out of 40 per backend. CPU requires equality. CUDA uses
twice the larger measured control spread of the two compared quantities.

| Compared runs | CPU | CUDA | Maximum CPU endpoint gap | Maximum CUDA endpoint gap |
|---|---:|---:|---:|---:|
| Stage 3 and its repeat | 33 | 37 | 0 | 9.313226×10⁻¹⁰ |
| Stage 3 and stage 4 | 33 | 37 | 0 | 1.862645×10⁻⁹ |
| Stage 3 and stage 4 repeat | 34 | 40 | 0 | 1.862645×10⁻⁹ |
| Stage 4 and its repeat | 33 | 39 | 0 | 9.313226×10⁻¹⁰ |

[Individual exceptions](turn_values_stage4_2026_12_21_evidence/stage3/exceptions.tsv)
are CPU mesh diagnostics and CUDA moments. CPU mesh means differed by
at most 4.440892098500626×10⁻¹⁶. The two cross-stage passes had 16 and
14 exceptions. The first CUDA cross-stage pass missed four moment
bounds. The largest was 2.2320128664802218×10⁻¹⁵ against
1.5670804091221305×10⁻¹⁵ on Gaussian PIC beam 2 in Float32. The second
pass missed none. The stage 4 repeat missed one PIC moment bound,
4.0257107594173077×10⁻¹³ against 3.9634821710462023×10⁻¹³.
A zero measured spread remains a zero bound.

The [cross-check](turn_values_stage4_2026_12_21_evidence/check_outputs.txt)
looked up every failed comparison in the same-revision controls.
All seven CPU records with cross-stage exceptions also missed a
bound in a control, as did one of the three CUDA records. All three
CUDA records had differing endpoint hashes between the two current
passes. Their distances still met their endpoint bounds. These
are comparisons by record. They do not prove that the same quantity
differed for the same reason.

An [earlier capture](turn_values_stage4_2026_12_21_evidence/intermediate/summary.txt)
before removing the frame allocations also reproduced all repeatable
keys. Its unchanged-revision CUDA comparison had three additional
[mesh exceptions](turn_values_stage4_2026_12_21_evidence/intermediate/stage3/exceptions.tsv)
on the explicit Float32 PIC artifact. The largest was 2.0624820473713612×10⁻⁷
on the maximum y ratio, against zero. Its
[manifest](turn_values_stage4_2026_12_21_evidence/intermediate/SHA256SUMS)
describes `result/evidence_store/turn_values_stage4_2026_12_21_preallocation`.
These observations implicate repeat variability in the control
itself. They cannot identify the cause of each individual excursion.

The separate [historical comparison](turn_values_stage4_2026_12_21_evidence/stage0-comparison.txt)
also returned 1. The [historical cases](turn_values_stage4_2026_12_21_evidence/stage0/cases.tsv)
include the earlier Float32 draw and endpoint differences. See the
[per-product maxima](turn_values_stage4_2026_12_21_evidence/summary.txt)
and [unchanged per-quantity criteria](turn_values_stage4_2026_12_21_evidence/stage0/exceptions.tsv).
The open diagnostic row remains in the ledger. Neither diagnostic
comparison is the package test gate.

## Host and complete-window costs

The Linux [affinity check](turn_values_stage1b_2026_12_21_evidence/affinity.jl)
verified the four default workers on CPUs 4–7 with memory bound to NUMA
node 0. Runs started separately from our other work. Other jobs began
during the [first control](turn_values_stage4_2026_12_21_evidence/baseline-load.txt),
the [repeat control](turn_values_stage4_2026_12_21_evidence/repeat-load.txt)
and the [final grid](turn_values_stage4_2026_12_21_evidence/grid-load.txt).
Those samples show other CPU work away from our bound cores and no
second GPU client. These timings are descriptive. Neither the load
samples nor the six repetitions establish a causal change in throughput.

### Original grid

The [driver](../../profiling/turn_value_refresh.jl) compares a static
line and a constant program. The production sizes are 10,000 CPU and
one million CUDA particles. The grid uses 40, 130 or 300 entries with
1, 10 or 50 live inputs where they fit, plus mixed and nested lines.
The host clock includes row evaluation and segment refresh and takes
the median of nine groups of 1,000 calls. Allocation takes the least
of five groups of 100. Six repetitions alternate arm order. The
tracking clock includes synchronization and samples 36 turns.
Complete windows include setup. Launch conversion is separately timed
on the original and prepared arguments.

Both digests on each of the 40 points matched across the
[first control](turn_values_stage4_2026_12_21_evidence/first.tsv),
[second control](turn_values_stage4_2026_12_21_evidence/baseline.tsv)
and [integrated runs](turn_values_stage4_2026_12_21_evidence/grid.tsv).
All measured zero allocation per 100 warm refreshes. The first
two columns below use the maximum host fraction, including the
second control as the before value. Each other column gives the
range of program cost relative to the static arm within stage 4.

| Backend | Peak host before | Peak host after | Tracked turn | Six-turn call | Single-turn call |
|---|---:|---:|---:|---:|---:|
| CPU Float32 | 0.0749% | 0.0949% | −18.27 to +8.06% | −16.02 to +13.74% | −4.05 to +11.99% |
| CPU Float64 | 0.1101% | 0.1089% | −17.06 to +16.26% | −30.98 to +53.78% | −13.63 to +16.15% |
| CUDA Float32 | 0.6092% | 0.6589% | −0.13 to +0.71% | +0.03 to +2.64% | −8.48 to +52.22% |
| CUDA Float64 | 0.0297% | 0.0254% | +0.01 to +2.04% | −1.28 to +1.50% | +0.06 to +5.88% |

All 20 CUDA grid cases met the strict host target of less than 1%.
The 52.22% single-turn difference was on the 300-entry Float32 line
with one live phase. Both arms have samples near 8 ms and 17 ms.
The first control on the old code also measured a 52.55% difference.
The second did not. Leave the cost of short calls open. The
[generator cost check](turn_values_stage4_2026_12_21_evidence/generator.tsv)
includes refills. All four settings produced identical coordinates
within each backend, precision and window size. The host fraction
against the nine-turn CUDA windows was at most 0.063%.

### Moving placements

The [placement driver](turn_values_stage4_2026_12_21_evidence/placement_cost.jl)
compares ten displaced and rolled thin quadrupoles among 40 entries
and, separately, a rolled bend on nested girders. It checks the
consumed source, placement count, backend and numeric map, including
the frames. An early version of this driver wrongly required every
face to be active. The corrected projection omits only a disabled
face. The [measured windows](turn_values_stage4_2026_12_21_evidence/placements.tsv)
use the original grid's sizes, alternating order and clocks.

| CUDA case | Host μs | Host share of six-turn tracking | Converted raw / prepared ns | Six-turn call | Single-turn call |
|---|---:|---:|---:|---:|---:|
| Float32, ten | 1.648 | 0.0331% | 63101 / 24 | +6.23% | +7.58% |
| Float32, nested | 0.845 | 0.2378% | 39 / 7 | +15.02% | +32.91% |
| Float64, ten | 2.320 | 0.0170% | 77422 / 35 | +0.51% | +1.42% |
| Float64, nested | 0.846 | 0.0147% | 75 / 12 | +1.34% | +2.06% |

All eight production CUDA placement rows, counting both window lengths,
met the host target. The Float32 nested six-turn call took 370 μs per
turn against 322 μs static. The tracked medians were 355 and 304 μs.
The host refresh alone cannot explain this difference. The new kernel
accepts a changing frame, including an inactive one. The relative
contributions of code generation, occupancy and other launch effects
remain unmeasured. The CPU host range was 0.922–2.258 μs. CPU
trajectories matched exactly. Device trajectory differences in these
timing cases reached 9.82×10⁻¹¹ in Float32 and 1.33×10⁻¹⁹ in Float64.
These are observed maxima, rounded up. The production timing cases
have no separate exact or G verdict. The shorter device comparison
above has its own inputs and cannot judge these.

The [allocation experiment](turn_values_stage4_2026_12_21_evidence/compare_costs.py)
keeps unlike kernel results distinct. Each arm's digest matched
itself before and after the allocation changes on 257 particles.
The [before](turn_values_stage4_2026_12_21_evidence/allocation-before.tsv)
and [after](turn_values_stage4_2026_12_21_evidence/allocation-after.tsv)
samples show 6,560 and 8,800 bytes per refresh on the ten-lens
line in Float32 and Float64, and 3,808 and 5,856 bytes on the
nested line, all reduced to zero. The first fix validated each
face tuple at a literal index. The second dispatched a mixed
plan on the entire binding. The [dispatch control](turn_values_stage4_2026_12_21_evidence/dispatch.txt)
measured 184,000 and 321,600 bytes over 100 refreshes when only
the type of the realiser was left abstract, zero with an abstract
binding vector. The [final samples](turn_values_stage4_2026_12_21_evidence/costs.txt)
show the same zero minimum in the production windows' warm host check.

## Reproduction

The [evidence guide](turn_values_stage4_2026_12_21_evidence/README.md)
describes the negative controls, source revisions and output files.
Use a new destination for each capture. Verify the prior archives
against their manifests before comparing. Work from the project root
on a Julia 1.12 GPU machine. Python comparison scripts use Python 3.11.

```bash
e=docs/history/turn_values_stage4_2026_12_21_evidence
old=result/evidence_store/turn_values_stage3_2026_12_21
new=result/tv4-new
python3 -B "$e/parallel.py" "$new"
python3 -B validation/turn_value_preservation.py check "$new"
cmp "$old/summary/exact.tsv" "$new/summary/exact.tsv"
cmp "$old/summary/changes.tsv" "$new/summary/changes.tsv"
python3 -B docs/history/turn_values_stage3_2026_12_21_evidence/receipt_check.py "$new"
python3 -B validation/turn_value_distances.py "$old" "$new" result/tv4-vs-3
python3 -B validation/turn_value_distances.py result/evidence_store/turn_values_stage0_2026_12_20 "$new" result/tv4-vs-0
python3 -B "$e/summarize.py" "$e"
python3 -B "$e/check_outputs.py"
julia --startup-file=no --project=. --threads=4 "$e/targeted.jl"
julia --startup-file=no --project=. --threads=4 --check-bounds=yes "$e/precision.jl"
for n in 1 4
do
    julia --startup-file=no --project=. --threads="$n" "$e/thread.jl" > "result/tv4-replay-$n.tsv"
done
for f in tracking strong_strong_gaussian strong_strong_pic_cache moment_observer
do
    OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --startup-file=no --project=. --threads=4 "validation/${f}_backend_consistency.jl"
done
julia --startup-file=no --project=. --threads=4 validation/symplecticity_validation.jl
julia --startup-file=no --project=. --threads=4 validation/turn_modulation_spectra.jl
julia --startup-file=no --project=. --threads=4 validation/crab_cavity_noise_response.jl noise out=result/tv4-new-noise
OCTOPUS_TURNS=128 OCTOPUS_N_MACRO=512 OCTOPUS_RESULT_DIR=result/tv4-new-harness \
OCTOPUS_NOISE_RULE=spectral OCTOPUS_SPECTRUM=pink OCTOPUS_SPECTRAL_AMPLITUDES=rayleigh \
julia --startup-file=no --project=. --threads=4 test/examples/crab_cavity_noise.jl
julia --startup-file=no --project=. --threads=4 examples/crab_cavity_noise.jl
julia --startup-file=no --project=. --threads=4 examples/weak_strong_machine_description.jl
```

For timing, run each driver separately on an idle host. Use
`4383edad` for the survey and baseline, with the stage 4 survey
script addressed by its absolute path from the earlier checkout.
The post-change runs use the integrated source.

```bash
prior=docs/history/turn_values_stage1b_2026_12_21_evidence
gen=docs/history/turn_values_stage3_2026_12_21_evidence
for f in "$e/placement_cost.jl" "$gen/generator_cost.jl" profiling/turn_value_refresh.jl
do
    numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. --threads=4 -L "$prior/affinity.jl" "$f"
done
python3 -B "$e/compare_costs.py"
python3 -B "$gen/timing.py" "$e"
```

Run one suite at a time. The handoff commit carries the four-thread
CUDA-active full gate receipt for the batch.

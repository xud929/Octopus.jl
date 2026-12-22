# Turn values, stage 5

## The ring reference

The owner started stage 5 on 2026-12-21 (approval
recorded in commit `0ed87248`). Local, tracking and live main agreed on
`37ebe39f`. The separate paper checkout was clean on `800d7465`.
No suite, MPI launcher or GPU compute job was running at entry.
The previous tree and local gate log hash matched the commit. All
1,220 stage 4 archive members and the historical baseline verified.
The [CPU run](https://github.com/xud929/Octopus.jl/actions/runs/50965214114)
finished during the work. All six shards and the join passed. Its
[receipt](turn_values_stage5_2026_12_22_evidence/ci.txt) covers 997 units exactly once. The suite digest
matched the checkout and all 30 files have timings. This was CPU only.

A TrackingTask can now follow an entrance program through one or more
thin accelerating cavities. Its [reference profile](../theory/programmed_ring.md)
is constructed in placement order. Reusing one spec across energy
steps is supported. The program supplies the entrance energy each
turn. The actual voltages or normalised strengths and phases determine
local gains. The gains must close onto the next programmed entrance
before any segment tracks. The last station leaves the particles in
their exit units. Ordinary RF stations retain their existing kick
conventions. Programs without accelerating stations retain the
prescribed external boundary step. The [public example](turn_values_stage5_2026_12_22_evidence/public.jl)
finished at [2.5002 GeV](turn_values_stage5_2026_12_22_evidence/public.txt). Geometry restrictions remain.

The [audit](audit_turn_values_stage5_2026_12_22.md) covers the shared host and device paths,
precisions and error handling. The accelerating ring, transfer line
and flat program use distinct timing rules. In particular the finite
PTC elements keep their existing integrated momentum-kick models.
A declared energy must match the preceding exit. A bare voltage uses
that reference directly. The local speed determines the finite map's
wave number. Harmonic thin RF uses the full turn's piecewise flight
time. A reused Gaussian in the numerical test changes its derived
kick by the ratio 2.5/2.56 on the first turn. Its luminosity scale
is unchanged. The test reads both physical occurrences, on both turns,
and compares against fresh construction using the recorded inputs.

## External and internal controls

The [generator](../../validation/generate_programmed_ring.py) used
[Xtrack 0.112.0](turn_values_stage5_2026_12_22_evidence/ring.txt), Xpart 0.23.18, Xobjects 0.6.10 and NumPy
2.4.6 under Python 3.11.5. In the installed Xtrack sources,
`beam_elements/elements_src/track_rf.h` reads the absolute charge and
sine of relative phase minus the time term. The default longitudinal
kick preserves physical transverse momenta.
`particles/local_particle_custom_api.h` scales zeta with the reference
beta and the normalised transverse momenta with the inverse momentum.
The [small control](turn_values_stage5_2026_12_22_evidence/xcontrol.py) probes the signs at three delays.
The [largest gain discrepancy](turn_values_stage5_2026_12_22_evidence/xcontrol.txt) was 5.52e−7 eV or less
at 2.5 GeV. The largest time-coordinate difference after changing the
reference was below 1.74e−18 m. The normalised horizontal momentum
matched exactly. This initial probe used its own explicit proton mass.
The full test takes the Octopus value 938272089.43 eV.

The full comparison uses the 70 and 40 MV stations at 1.3 GHz and
400 MHz, phases 0.25 and −0.375 radians, with a 1.25 m exact drift
between them. The first kick sits at the entrance and the second at
the exit so the wrap distance is zero. Xtrack uses signed voltage,
relative phase π/2 minus the Octopus phase and ReferenceEnergyIncrease
after each cavity. The 36 [reference rows](../../validation/reference/programmed_ring.tsv)
span both charge signs at fixed mass, three turns, two centres and
three particles. Two independent generations agreed byte for byte.
Compare all six coordinates at every centre. The absolute tolerance
is max(32 eps(Float64), 0.01 × 128 eps(T)) in metres or normalised
momentum. The first term allows the unit-scale subtraction in Xtrack.
The second uses the signal scale in this six-kick fixture.

The [CUDA-active extraction](turn_values_stage5_2026_12_22_evidence/active.txt) passed 811 assertions
in 19 selected blocks. It includes the full 36-row comparison at
each backend and precision. Largest absolute differences over the
six coordinates and both signs are below. The largest Float32
difference was in delta and the largest Float64 difference in z.
The log prints each coordinate separately. No exact equality with
Xtrack is claimed.

| Precision | CPU | CUDA | Bound |
|---|---:|---:|---:|
| Float32 | 9.432e−9 | 6.638e−9 | 1.526e−7 |
| Float64 | 7.1645e−16 | 7.0951e−16 | 7.106e−15 |

Two deliberate failed turns warned about a complete prefix of one
row for three requested. The extraction excludes every unselected
testset. It includes the masked CUDA placement test, the existing
single-pass determinant and velocity-slip tests, the four buffer
settings and the exit record after a failed loss write.

The steering control places a kick of 0.001 between 60 and 40 MeV
gains on two turns. The two intermediate momenta enter the final
normalised px separately. [The original source](turn_values_stage5_2026_12_22_evidence/red.txt) stopped
at the single-pass check. [The local model](turn_values_stage5_2026_12_22_evidence/after.txt) returned
0.0019239361518827542 and delta zero. It also returned equal exit
momenta in all four [program keys](turn_values_stage5_2026_12_22_evidence/core2.txt). The
[boundary control](turn_values_stage5_2026_12_22_evidence/reference_ramp_validation.txt) retained the
10,000-turn F16 check. Its largest relative tune difference was
0.00696 against 0.01, with synchronous maximum |z| 4.165e−12 m and
final |delta| 1.064e−15 against 1e−9 each.

The [thread driver](turn_values_stage5_2026_12_22_evidence/thread.jl) used 10,000 particles, two windows
of nine and 31 turns, two counter methods and K in 0, 1, 7 and auto.
All 16 pairs of series and coordinate hashes agreed between
[one](turn_values_stage5_2026_12_22_evidence/thread1.tsv) and [four](turn_values_stage5_2026_12_22_evidence/thread4.tsv) workers. The first
instrument counted a delayed read as an additional independent stream
and [failed](turn_values_stage5_2026_12_22_evidence/thread-control.txt). The corrected test checks the
distinct stream IDs, delay, actual seed and method and the fills.

## Preservation

The two [captures](turn_values_stage5_2026_12_22_evidence/launches.txt) use the stage 4 launch procedure
on Julia 1.12.4 with four threads, default bounds checking and the
same RTX 4500 Ada. Each comparison keeps backend, arithmetic types,
initial coordinates, sources and draws fixed. Both capture archives
and their manifests are described in the [reproduction guide](turn_values_stage5_2026_12_22_evidence/README.md).
Separate stage 4 runs of the [CPU](turn_values_stage5_2026_12_22_evidence/ramp-cpu.txt) and
[CUDA](turn_values_stage5_2026_12_22_evidence/ramp-cuda.txt) ramp control each matched all 20 archived
case lines. The instrument uses 257 particles and six turns with
whole and split windows. The API study requests 1,025 and 1,153
particles, three turns and seven within-process repeats.

The [first comparison](turn_values_stage5_2026_12_22_evidence/first/check.txt) stopped at a changed
Float64 CUDA endpoint. A new guard on the sign of the physical
energy computed beta0 times pt. That product also appears in the
denominator used for conversion. On [recapture](turn_values_stage5_2026_12_22_evidence/first/guard-diffs.txt)
127 of 865 deterministic keys changed, all on CUDA. Of these, 109
were ramp records, 16 API endpoints and two RF coordinates. The
equivalent guard comparing pt with −1/beta0 avoids sharing that
product. The [20-case rerun](turn_values_stage5_2026_12_22_evidence/ratio.txt) matched the control.
Contraction of the reused product is a plausible explanation.
We did not inspect the generated instructions. The second revision
also fixed a stale luminosity on an empty CUDA turn. No preservation
case uses an empty beam.

All [865 repeatable keys](turn_values_stage5_2026_12_22_evidence/check.txt) on the second revision matched
stage 4, including the unchanged 96 historical differences in the
[stage 2 projection](turn_values_stage2_2026_12_21_evidence/changes.tsv).
The [record checks](turn_values_stage5_2026_12_22_evidence/receipt_check.txt) rejected seven altered
settings per backend. The [current captures](turn_values_stage5_2026_12_22_evidence/api.tsv) had 24
CUDA records with variable endpoints. The cross-stage
[coordinate comparisons](turn_values_stage5_2026_12_22_evidence/stage4/cases.tsv) all met their criteria,
including the repeated controls. CPU endpoints were identical.
CUDA uses twice the greater measured spread. The largest cross-stage
absolute CUDA coordinate difference was 2.0300e−9. A variable
endpoint is never counted as bitwise agreement.

Both additional comparisons [with stage 4](turn_values_stage5_2026_12_22_evidence/stage4-comparison.txt)
and [with stage 0](turn_values_stage5_2026_12_22_evidence/stage0-comparison.txt) returned 1. Against
stage 4, the two cross-stage passes had 29 CPU mesh differences in
eight records and four CUDA moment differences in four records.
CPU reached 4.44e−16. The largest CUDA difference was 9.888e−13
against 6.554e−13 on an explicit Float32 spectral run. The repeat
on that revision also missed two CUDA moment bounds. A measured
zero spread remains a zero bound. [Individual exceptions](turn_values_stage5_2026_12_22_evidence/stage4/exceptions.tsv)
and [the summary](turn_values_stage5_2026_12_22_evidence/summary.txt) retain the distinctions. The
[historical comparison](turn_values_stage5_2026_12_22_evidence/stage0/cases.tsv) also includes the
earlier Float32 changes. The diagnostic discrepancies remain open.
No threshold changed.

## Performance

The [station driver](turn_values_stage5_2026_12_22_evidence/timing.jl) compares the same two accelerating
stations at fixed voltage and at the same voltage read from a shared
program. The entrance energy increases by 1 MeV each turn. Both arms
track the same coordinates exactly on their own backend. These are
costs of the new mode under two equivalent input spellings. Stage 4
could not run that mode. The [samples](turn_values_stage5_2026_12_22_evidence/timing.tsv) include the
complete-call and conversion clocks. Times below are median
microseconds per turn. Host refresh includes the row and segment
updates. The last column compares whole six-turn calls.

| Backend and type | Host | Host share | Fixed | Program | Complete call change |
|---|---:|---:|---:|---:|---:|
| CPU Float32 | 0.266 | 0.0384% | 696.1 | 692.4 | −0.62% |
| CPU Float64 | 0.289 | 0.0194% | 1435.0 | 1487.4 | +5.21% |
| CUDA Float32 | 0.453 | 0.4300% | 105.34 | 105.43 | −1.52% |
| CUDA Float64 | 0.307 | 0.0150% | 2044.53 | 2046.53 | −0.41% |

The minimum allocation for 100 warm refreshes was zero at each
point. The CUDA host target is below 1% of a million-particle
tracked turn. Complete calls and short windows are separate metrics.

The [40-point grid](turn_values_stage5_2026_12_22_evidence/grid.tsv) used the [existing driver](../../profiling/turn_value_refresh.jl).
It compares a static line to a constant program. Every long and short
hash matched both the [fresh control](turn_values_stage5_2026_12_22_evidence/baseline.tsv) at 37ebe39f and
the [published stage 4 grid](turn_values_stage4_2026_12_21_evidence/grid.tsv).
All allocations in the warm host check were zero. The
[grid calculation](turn_values_stage5_2026_12_22_evidence/cost-new.txt) shows no CUDA host miss. Percent
ranges below compare the program with the static arm in this stage.

| Backend and type | Peak host share | Tracked turn | Six-turn call | Single call |
|---|---:|---:|---:|---:|
| CPU Float32 | 0.102% | −24.55 to +7.65 | −33.29 to +58.52 | −6.92 to +9.09 |
| CPU Float64 | 0.095% | −10.40 to +10.86 | −11.42 to +22.13 | −6.08 to +24.91 |
| CUDA Float32 | 0.598% | +0.02 to +1.03 | −1.05 to +2.54 | −18.32 to +47.97 |
| CUDA Float64 | 0.029% | −0.98 to +0.28 | −1.94 to +1.54 | −6.35 to +2.19 |

The largest CUDA short-call increase was a 300-entry Float32 line
with 50 live phases. Both sets of six samples span roughly 9–18 ms.
The stage 4 high of 52.22% was at one phase on the same line size.
The data do not isolate a cause or support a throughput claim.

The first control started on a quiet machine. Other work began on the
[bound cores](turn_values_stage5_2026_12_22_evidence/baseline-load.txt) during it. Use that control for
the hashes. The published stage 4 grid measured maximum CUDA host
fractions of 0.659% and 0.0254% respectively. The new timing runs
used CPUs 4–7 on node 0 with no competing GPU client in the load samples.
The CPU checkpoint ran separately on node 1. See the
[ring](turn_values_stage5_2026_12_22_evidence/timing-load.txt) and [grid](turn_values_stage5_2026_12_22_evidence/grid-load.txt) load records.

## Verification and exclusions

[Metadata and contracts](turn_values_stage5_2026_12_22_evidence/targeted.txt) covered both help forms,
34 kinds and 477 eligible fields, the generated registry and the
reference option. The configuration, knob, element parameter and
symplecticity contracts passed. The element contract decided 630
parameters. It could not perturb 36 and had no accepted candidate
for 30. Those 66 remain undecided. The [finite difference checks](turn_values_stage5_2026_12_22_evidence/symplecticity_validation.txt)
report per-case thresholds and the separate Lorentz inverse test.
The [tracking comparisons](turn_values_stage5_2026_12_22_evidence/tracking.txt) ran 311 instances in
each precision within G, with two CPU-only cases in each. G uses
32 times max(envT, 1) ulps of the coordinate scale. The
[Gaussian](turn_values_stage5_2026_12_22_evidence/strong_strong_gaussian.txt) and [PIC](turn_values_stage5_2026_12_22_evidence/strong_strong_pic_cache.txt)
checks ran 1,000 particles for two turns at relative tolerance 1e−10.
The [observer comparison](turn_values_stage5_2026_12_22_evidence/moment_observer.txt) ran 100,000
particles and 28 columns at 5e−12 relative tolerance. These runs
used separate Julia depots. Their timings are diagnostic only.

The [first hidden checkpoint](turn_values_stage5_2026_12_22_evidence/hidden.txt) ran 710 units, 79,314
assertions and 127 skipped or broken checks in 16 files. It omitted
14 files. The MPI launcher test passed 2,925 assertions. It ran one,
two and four ranks, the expected default three-rank refusal, two
and three balanced ranks and both PIC contracts. The
[second hidden checkpoint](turn_values_stage5_2026_12_22_evidence/hidden2.txt) ran the final sources,
including the new empty-beam regression. Its 12 files ran 551 units,
69,223 assertions and 142 skipped or broken entries. It omitted
18 files. The receipts list these omissions and individual testsets
with skips. Both ran with CUDA deliberately hidden and include the
existing line example skip where the lattice file ran.

The four-thread CUDA-active package gate on the batch's final
tree is reported by the carrying handoff commit. Its result is
separate from the diagnostic comparisons above. No new MPI ramp
or strong-strong program, spectral synthesis, generator restart or
Perlmutter study was run.

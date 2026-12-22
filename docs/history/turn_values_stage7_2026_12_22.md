# Turn values, stage 7

A StrongStrongTask can take two independent entrance programs. The
[example](../public_api.md#turn-values-and-reference-programs) uses
an external step for a proton beam and an accelerating station for
an electron beam. The collision sees the proton entrance energy and
the electron exit energy. Each solver uses the energy at its own
marker, including when two markers share a solver.

The [neighbour audit](audit_turn_values_stage7_2026_12_22.md) records
the independent reviews, negative controls and corrections. The
[reproduction guide](turn_values_stage7_2026_12_22_evidence/README.md)
gives the commands and distinguishes the intermediate measurements
from the final ones.

## Entry

On 2026-12-22 the owner said “Start the hand off.” Under the
[standing approval](turn_value_decisions_2026_12_20.md) this started
stage 7 without changing its scope. Approval commit d591557f records
the checks. Local, tracking and live main agreed at
714f4e0df7bf6db4e528ba6d710fb9454a784f57. Both worktrees were clean,
paper-cpc at 800d7465. There was no active launcher, suite or CUDA
client. The recorded four-thread CUDA gate, tree and log hash matched
the carrying commit. The previous archive verified all 1,220 entries
and the historical one all 1,212.

[GitHub Actions run 543](https://github.com/xud929/Octopus.jl/actions/runs/51083209891)
covered that revision on CPU. All six shards and the
[join](https://github.com/xud929/Octopus.jl/actions/runs/51083209891/job/157803917229)
succeeded. The [receipt](turn_values_stage7_2026_12_22_evidence/ci.txt)
contains the full SHA, the suite digest, the 30 file times and the Node
version warning. The checkout reproduced the digest and 1,008 units.

## What changes at the collision

The [original T6 test](turn_values_stage7_2026_12_22_evidence/refusal.txt)
failed at the constructor. It now compares both beams with new
numeric tasks at every turn. The [reference profile](../theory/programmed_ring.md#two-live-beams)
and [boundary map](../theory/reference_ramp.md#2-the-boundary-map-on-a-live-beam)
apply per beam. The program for each line is a ReferenceParticle
whose energy is a TurnProgram knob. Set either entry to nothing to
leave that line unprogrammed. Numeric or static program inputs, an
incompatible current beam, and an incompatible saved design are
refused. An unprogrammed accelerating line still takes one pass.
The single-beam option keeps its existing spelling.

A bare collision reads the current reference. At an interaction point
the task uses the actual upstream gains for each line. The physical
scale in the receiving beam's coordinate type is the product of both
charges, that beam's classical radius and rest energy and the other
population, divided by the local total energy. A supplied scale,
including zero, wins independently in each direction. The immutable
solver remains reusable. The configuration report defers a moving
scale. Read the collision receipt for the marker, turn, local energies
and applied physical scales. Gaussian-PIC stores its overrides on the
embedded PIC solver. Even on the unprogrammed path the receipt now
shows these scales, which previously read as missing. The solver
configuration still distinguishes explicit from derived values.

The [single-pass measurement](turn_values_stage7_2026_12_22_evidence/acc-check.txt)
isolates the intentional change after a 100 MV gain. The original
2.5 GeV proton kick exceeded a numeric control at the 2.6 GeV exit
by 4%. In Float64 it changed from −1.1519716375060338e−8 to
−1.1076650360634941e−8 m. The largest absolute px change was
4.519e−7 or less in each precision. The Float32 comparison uses
the compiled chain exit of 2600000032.674453 eV, rounded to the
beam's type for the scale. Beam 2 and the separate weak-strong
control were unchanged. That single-pass weak-strong control still
measures a factor 1.04. This stage did not change weak-strong maps.

## Replay and recording

The [device replay](turn_values_stage7_2026_12_22_evidence/route02.log)
passed 2,560 assertions in the development run. Each turn crossed
two markers in different positions relative to the two beams'
accelerating stations. The comparison rebuilt each collision with
explicit scales, tracking each beam's stations independently.
The suite derives the CUDA routes from the solver registry and
checks the actual schedules and PIC algorithm flags. It also runs
the CPU-only grid-free spectral method and source-slice PIC route.
Physical scales are exact in both precisions. The coordinate tests
use bitwise agreement on CPU and on CUDA Gaussian collisions. On
atomic CUDA grid routes they use 128 precision units times the
larger maximum absolute coordinate, per column, to allow for
different accumulation orders in four collisions. This comparison
does not set a bound for other beams. The separate preservation
check uses its original measured spreads.

Each plan contributes its own labelled reference input at line index
zero. Shared draws retain a single source column. The beam-reference
table has a row per beam per execution. No new file format is required.
Both plans validate the next turn before motion. A failed call can
retain a tracked prefix, but its committed cursor, both references
and the generators remain at the entrance. Restore both beams'
coordinates before retrying. The tests cover zero turns, split
windows, generator exhaustion, continued files and serial retuning
with zero, one, seven and automatic lookahead.

## Distributed runs

The [paired launcher](turn_values_stage7_2026_12_22_evidence/paired.tsv)
used Julia 1.12.4, MPI.jl 0.20.29, MPICH_jll 5.0.1+0 and two threads
per CPU rank. The 129 and 130 slots ran three turns followed by one.
Over one, two and four aligned ranks and three balanced ranks, the
largest relative differences in a coordinate vector compared with
one rank were 6.129e−8 in Float32 and 1.546e−16 in Float64.
The limits were 32 eps(Float32) and 1e−12. Each divided rank
also recorded nine refusals. The [first control](turn_values_stage7_2026_12_22_evidence/m01.txt)
assumed that a ring cavity would reproduce the transfer-line rounding
at zero arc. The [revised control](turn_values_stage7_2026_12_22_evidence/m02.txt)
separates the programmed station from the numeric collision.

The [first rank](turn_values_stage7_2026_12_22_evidence/solvers-mpi4/solver0.tsv)
and [second rank](turn_values_stage7_2026_12_22_evidence/solvers-mpi4/solver1.tsv)
each checked 20 points across both precisions with 257 and 258
global slots, one dead particle, two turns and three slices. All
coordinates agreed exactly with the explicit control at matched
cache settings. Hashes also agreed with the pre-optimisation run
on [rank zero](turn_values_stage7_2026_12_22_evidence/solvers-mpi3/solver0.tsv)
and [rank one](turn_values_stage7_2026_12_22_evidence/solvers-mpi3/solver1.tsv).
The [log](turn_values_stage7_2026_12_22_evidence/solvers-mpi4/log.txt)
has 16 spectral wall warnings. The largest reported clipped fraction
was 9.075e−8 or less. These comparisons measure replay of the same
solver, with the same clipping.

An initial launch lost the child diagnostic. The
[repeat](turn_values_stage7_2026_12_22_evidence/solver-initial-rank0.txt)
identified the first Float32 Gaussian-PIC case. A new solver task
every turn also discarded the previous mesh. Transferring the
workspace history to the explicit task gave exact agreement.
Dropping it changed a coordinate by up to 4.366e−11. The
[uncached control](turn_values_stage7_2026_12_22_evidence/solvers-mpi4/solver0.tsv)
also agreed. No cache policy changed.

## Preservation

The [collector](turn_values_stage7_2026_12_22_evidence/check.txt) verified
all 865 repeatable keys. The exact table and the 96 previously recorded
changes against stage 0 match stage 6. All 1,220 entries of the new
[manifest](turn_values_stage7_2026_12_22_evidence/SHA256SUMS) verified in
result/evidence_store/turn_values_stage7_2026_12_22. The
[launch log](turn_values_stage7_2026_12_22_evidence/launches.txt) records
the two passes on each backend and the separate first depots. The
[settings controls](turn_values_stage7_2026_12_22_evidence/receipt_check.txt)
refused the seven altered settings per backend.

The [stage 6 comparison](turn_values_stage7_2026_12_22_evidence/stage6/cases.tsv)
contains 320 records, with 40 cases per backend in each of four
comparisons. All the compiled projections matched. CPU coordinates
agreed exactly. On CUDA, [24 of 40 endpoints](turn_values_stage7_2026_12_22_evidence/api.tsv)
varied between the two current passes. Both cross-stage passes met
every coordinate criterion. The largest coordinate difference was
9.314e−10 or less with the original bound of twice the greater
measured spread. Repeated coordinates and variable ones have
separate judgments.

Both [stage 6](turn_values_stage7_2026_12_22_evidence/stage6-comparison.txt)
and [historical](turn_values_stage7_2026_12_22_evidence/stage0-comparison.txt)
distance readers returned 1. The
[raw stage 6 exceptions](turn_values_stage7_2026_12_22_evidence/stage6/exceptions.tsv)
include the deliberate change in 32 Gaussian-PIC comparisons, counted
both as configuration and as recorded scales. The
[scale check](turn_values_stage7_2026_12_22_evidence/final-kicks.tsv)
holds each corrected value to the matched PIC receipt and the formula
rounded at every operation in the coordinate type, or to the explicit
scale. It inspected three turns in each record. Supplying stage 6 as
the new capture [failed at the first missing scale](turn_values_stage7_2026_12_22_evidence/kicknegative.log).

The two migration passes separately missed 29 CPU mesh bounds across
seven records and eight CUDA moment bounds across two. The largest
CPU difference was 4.441e−16 or less against zero. One Float32
spectral moment differed by 8.603e−14 against 6.175e−14. The
[summary](turn_values_stage7_2026_12_22_evidence/summary.txt) also shows
12 CPU mesh misses and no CUDA miss on stage 6 alone, 15 CPU mesh
misses and one CUDA moment miss on stage 7 alone. The
[historical exceptions](turn_values_stage7_2026_12_22_evidence/stage0/exceptions.tsv)
retain the earlier Float32 differences. No diagnostic threshold
changed. These investigations remain on the [ledger](../todo.md).

## Verification

The [configuration and contract run](turn_values_stage7_2026_12_22_evidence/targeted.txt)
used the RTX 4500 Ada and four default workers. It checked both
element help forms, 34 kinds, 477 eligible fields, the generated
registry, knob effectiveness, public configuration and symplecticity.
The parameter contract decided 630, found no perturbation for 36 and
could not get an accepted candidate for 30. Those 66 are unverified.
The [finite-difference results](turn_values_stage7_2026_12_22_evidence/symplectic.txt)
give each map's tolerance. The [one-thread](turn_values_stage7_2026_12_22_evidence/thread1.tsv)
and [four-thread](turn_values_stage7_2026_12_22_evidence/thread4.tsv)
controls matched each other and the earlier digests on all 16 rows.
The [F16 study](turn_values_stage7_2026_12_22_evidence/reference_ramp_validation.txt)
ran 10,000 turns. The maximum relative tune difference was 0.00696
and the largest relative bucket-centre discrepancy 0.00411, both
below 0.01.

The [CUDA-active extraction](turn_values_stage7_2026_12_22_evidence/active.txt)
passed 823 assertions in 20 blocks. The station test checked the
existing Xtrack reference for both charges. Peak absolute discrepancies
were 9.432e−9 or less against 1.526e−7 in Float32 and 7.165e−16 or
less against 7.106e−15 in Float64. The
[tracking driver](turn_values_stage7_2026_12_22_evidence/tracking.txt)
ran 311 cases in each precision under the existing G rule of
32 times max(envT, 1) ulps of coordinate scale. Two cases per
precision were CPU only. The [Gaussian](turn_values_stage7_2026_12_22_evidence/strong_strong_gaussian.txt)
and [cached PIC](turn_values_stage7_2026_12_22_evidence/strong_strong_pic_cache.txt)
backend controls used 1,000 particles and two turns with relative
tolerance 1e−10. The [observer control](turn_values_stage7_2026_12_22_evidence/moment_observer.txt)
checked 28 columns on 100,000 particles at 5e−12.

The [initial CPU checkpoint](turn_values_stage7_2026_12_22_evidence/hidden-initial.txt)
caught the empty-shard alias, with five MPI units left unrun.
The [second checkpoint](turn_values_stage7_2026_12_22_evidence/hidden-second.txt)
ran all 744 selected units. The MPI launcher passed 3,045 assertions,
but the later solver precision test found four premature communicator
receipts. The [correction](turn_values_stage7_2026_12_22_evidence/mpi-order.diff)
restored the shared type refusal before policy activation. It leaves
storage admission inside the communicator. This is the only source
change since the final capture, timing, replay and backend controls.
The [extracted check](turn_values_stage7_2026_12_22_evidence/ordercheck.txt)
then passed 16 solver, five closure and 20 entrance assertions.
Both earlier [first](turn_values_stage7_2026_12_22_evidence/hidden-omissions.txt)
and [second](turn_values_stage7_2026_12_22_evidence/hidden2-omissions.txt)
omission lists are retained.

After that correction the [CPU-only rerun](turn_values_stage7_2026_12_22_evidence/checkpoint.txt)
ran core, MPI, task selection, reference preparation and strong-strong.
It passed 41,198 assertions and covered all 277 selected units once.
The receipt lists 64 skips or broken entries and the other suite
files omitted by selection. The carrying handoff commit reports the
four-thread CUDA-active package gate on the final tree.

## Cost

The [grid driver](../../profiling/turn_value_refresh.jl) ran with
Julia 1.12.4 on cores 4–7 of node zero, four workers, 10,000 CPU
particles or one million CUDA particles. All 40 cases matched the
[fresh baseline](turn_values_stage7_2026_12_22_evidence/baseline.tsv)
and stage 6 on the long and short hashes. Every point reported
zero bytes for 100 warm refreshes. See the [raw clocks](turn_values_stage7_2026_12_22_evidence/grid.tsv),
[comparison](turn_values_stage7_2026_12_22_evidence/cost.txt) and
[extrema](turn_values_stage7_2026_12_22_evidence/clocks.txt).
The host share is the median time to prepare one row and refresh
its maps divided by the live turn time. The other columns give the
change between equivalent static and live arms, with a positive
value indicating a longer time for the live arm. The 1% target
applies only to host refresh at production CUDA size.

| Backend and type | Maximum host share | Tracked turn | Six-turn call | Single-turn call |
|---|---:|---:|---:|---:|
| CPU Float32 | 0.105% | −19.39 to +7.77% | −8.53 to +7.68% | −5.05 to +4.42% |
| CPU Float64 | 0.118% | −10.76 to +16.90% | −12.28 to +26.62% | −0.68 to +14.33% |
| CUDA Float32 | 0.583% | −0.51 to +0.65% | +0.06 to +2.95% | −28.02 to +6.31% |
| CUDA Float64 | 0.029% | −0.56 to +0.31% | −1.83 to +0.61% | −2.69 to +3.71% |

The largest CPU six-turn increase was on the 40-entry Float64 line
with ten varying inputs. The live samples ranged from 2.11 to 11.27 ms
per turn. The baseline comparison on that point was −16.34%.
The 130-entry Float64 line with one varying input showed a more
consistent separation in this run, 83.67–88.40 ms plain versus
96.08–99.24 ms live, with a tracked-turn change of +16.90% against
+1.22% in the baseline. The CUDA single-call minimum came on the
300-entry Float32 line with ten varying inputs, where the baseline
gave +46.88%. The grid measures the existing single-beam path. The
short samples do not isolate a cause for the swings. The CPU-only
suite used the other NUMA node during some measurements. Independent
probes ran in separate depots. See the [baseline](turn_values_stage7_2026_12_22_evidence/baseline-load.txt),
[station](turn_values_stage7_2026_12_22_evidence/timing-load.txt),
[grid](turn_values_stage7_2026_12_22_evidence/grid-load.txt) and
[paired](turn_values_stage7_2026_12_22_evidence/pair-cost-load.txt) load samples.

The [station control](turn_values_stage7_2026_12_22_evidence/timing.tsv)
matched both stage 6 hashes in every case. With one million particles
the CUDA host shares were 0.316% in Float32 and 0.0181% in Float64.
Four workers refreshed each profile without allocating.

The new [paired clock](turn_values_stage7_2026_12_22_evidence/pair-cost.jl)
uses one Gaussian collision per turn on both beams at the same sizes
per beam. The plain and constant-program arms produce identical
coordinates. An early [host probe](turn_values_stage7_2026_12_22_evidence/host.log)
measured 244,864 and 270,464 bytes per 100 refreshes with bounds
checking. The [component probe](turn_values_stage7_2026_12_22_evidence/profile01.log)
found no allocation in the isolated typed solver replacement. One
[dispatch variant](turn_values_stage7_2026_12_22_evidence/profile02.log)
made the allocation larger. Omitting the serial task argument at
the dynamic call reduced it [in part](turn_values_stage7_2026_12_22_evidence/profile03.log).
Carrying the concrete plans, references and typed overrides together
brought it to [64 bytes per 100](turn_values_stage7_2026_12_22_evidence/profile04.log)
in that probe. The final [production measurement](turn_values_stage7_2026_12_22_evidence/pair-cost.tsv)
includes both rows, the local scales and the solver replacement. It
measured zero bytes for 100 warm refreshes in all four cases.

| Backend and type | Host per pair | Host share | Turn change | Four-turn call change | Additional bytes per call |
|---|---:|---:|---:|---:|---:|
| CPU Float32 | 335 ns | 0.00639% | +21.43% | +10.26% | 32,096 |
| CPU Float64 | 306 ns | 0.00903% | −30.96% | −14.82% | 32,032 |
| CUDA Float32 | 367 ns | 0.0265% | −1.39% | +1.55% | 32,352 |
| CUDA Float64 | 342 ns | 0.00321% | +0.40% | +1.16% | 32,400 |

The per-call column includes admission, two flat-program warnings,
the turn loop and completion. There were eight measured calls per arm
in alternating order. CPU Float32 live times spanned 3.97–26.56 ms
per turn, against 3.94–8.81 ms plain. A median difference with this
spread cannot establish a speed change. This clock isolates the
constant-program case. A changing external reference also launches
momentum rescaling, and multiple stations add work to the host.

## Ledger closure

The row “The reference ramp's follow-ups” closes here. The
[original follow-ups](https://github.com/xud929/Octopus.jl/blob/d591557f326089bf6f392f0521913b1ea81ac5f9/docs/todo.md#L78)
were selective refresh, divided tracking and paired live references.
The first two were completed in earlier stages. This stage completes
the third and retains the single-pass guard without a program.

Spectral caching, the DC convention, multi-channel spectral noise,
the beam-swap measurement and the wider closing audit belong to
stage 8. The survey decision and generator checkpoint restart remain
separate.

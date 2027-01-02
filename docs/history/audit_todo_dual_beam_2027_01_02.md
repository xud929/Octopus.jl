# Dual coordinates through a Beam

A `Beam` may now carry ForwardDiff duals. Its coordinates keep their
derivatives exactly as a bare `Phase6DRep` does. The beam's own numbers
and its reference stay plain. A derivative that they would lose is
refused before any particle moves, and the message says how to keep it.
This closes OCT-DUAL-BEAM from the
[factor finding](audit_todo_dual_cavities_2027_01_01.md#beam-factors).
Ordinary numbers track as before, bit for bit.

## Scope and traceability

The base was `d8c79fe5ce14f9935020f13f0721a1052988b1d3`. A candidate patch
existed, reviewed only by its author. Two independent readers attacked it
in separate clones, and one read the repaired text again. The coordinator
replayed their leads and changed the patch. Line numbers refer to the
committed tree.

| Requirement | Source and coverage |
|---|---|
| The factors of a strong beam | `src/tasks/Tasks.jl:1501–1517`, `src/tasks/turn_plan.jl:119–120` and `src/elements/strong_beam.jl:3186` |
| The exit energy a Beam stores | `src/tasks/Tasks.jl:1360–1366` and `3328–3346`, `src/tasks/turn_plan.jl:110` and `587` |
| The energy at a collision | `src/tasks/strongstrong/interface.jl:5291–5301` |
| One conversion to a plain number | `_plain_number` at `src/elements/lattice_magnets.jl:2506` |
| Ordinary numbers and the stored reference | [U3](audit_todo_dual_beam_2027_01_02_unit_reports/U3_report.md), 974 matched cases on two trees |
| Derivatives, remedies and neighbours | [U4](audit_todo_dual_beam_2027_01_02_unit_reports/U4_report.md) and its [second pass](audit_todo_dual_beam_2027_01_02_unit_reports/U4_second_pass.md) |

## What was wrong

Three conversions sat one behind the other, and only the first was
visible. `execute!(task, beam)` reads the beam's scalars as the
coordinate type rounds them, with `Float64(T(x))`. This has no method
for a dual `T`, so every dual beam stopped there, even with no strong
beam and no reference. Behind it came the
[reference chain](audit_todo_dual_chain_2027_01_02.md), and then the
exit energy of an accelerating cavity, which was converted again after
tracking.

## Which partials may be dropped

**The factors, always zero.** `Beam.npart` and every number of
`ReferenceParticle{Float64}` are `Float64` fields. Reading one in a dual
type adds zero partials and nothing else. U4 tried every construction
route, a live program and dual factors of the strong beam, and found no
other source. The conversion still checks. A partial that did appear
would be refused.

**The exit energy, never.** `beam.reference` stores it as `Float64`. The
momenta behind the cavity are normalised to it, and strong beams and
collisions read it. The refusal looks at the strength, phase, `gamma0`
and `beta0` of the cavity. It first runs while the line compiles. U3
compared each completed dual run with numeric steps of the same seed. No
seed that moves the exit energy got through.

**The seed decides, not the point (U4-3).** A cavity switched off with a
seeded phase is refused too, although its exit cannot move there. A live
strength can be zero at its nominal and not on the turn, and at the crest
only the first derivative vanishes. The message therefore names the
inputs that carry a derivative and claims no more.

**A collision cannot be reached with one.** With zero partials the energy
at `interface.jl:5300` is read and equals the numeric run's, static and
live. With an active partial the compile refuses the line first, for
either beam, so the refusal there is a second guard. The
[probe](todo_dual_beam_2027_01_02_evidence/strong_strong.txt) shows
which statement stops each case.

## The remedy lost what the refusal protects

**U3-1, U3-2 and U4-1, confirmed, moderate.** The candidate's message
advised the bare coordinates, or a beam with no reference. With a
physics-form strong beam in the line both are refused in turn, and their
messages advise an explicit `kbb`. A plain `kbb` at the exit energy gives
the right values and the wrong derivative.

| Strength 0.01, one particle | d(px) |
|---|---:|
| Central difference through the referenced beam | 6.3168e-3 |
| Plain `kbb` at the exit energy | -1.4833e-5 |
| `kbb` formed with the cavity's `gamma1` | 6.3168e-3 |

A strong–strong task printed the same message and ended the same way. The
first repair asked for a kick scale formed with `gamma1`.

**S1 and S2 of the second pass, confirmed, minor to moderate.** That text
still misled a literal reader twice. Beside a voltage it did not ask for
the charge, which is 1 when left out, so a ring cavity behind an electron
station kicked with the wrong sign. With a seeded entrance reference the
kick before the cavity moves as well, and the text spoke only of what is
behind it.

The message now keeps the rule, and a [public section](../public_api.md#derivatives-through-a-beam)
has the formulas. Every cavity declares its reference, and every strong
beam and collision takes a kick scale formed with the gamma at its place.
The section also covers U4-2, which reference goes with a strength or a
voltage and which keywords make a beam's reference, and S3 to S5, turn
values and offsets, a scale for each beam, and the one solver type and
slicings that take duals. The test follows it for both tasks, with a seeded
strength and a seeded `gamma0`. Its controls are the plain scale and the
missing charge.

**S7 and S8 of a third look, confirmed, minor.** U4 wrote lines from the
section alone and found its formulas right, in both tasks and for two
beams of different energy, mass and charge. It lacked one sentence. A
seeded `mc2` or `charge` also enters the kick through the classical radius
and the charge. The section now says so, and that the luminosity needs
`npart`.

**U4-4 and S6, confirmed, minor.** The candidate promised that a beam
tracks whatever bare coordinates track. The section lists what a
referenced beam refuses. It also names two losses that no check can see,
a plain kick scale and a new beam built around coordinates that have
passed a seeded station.

## Other changes

- `_chain_plain` and the candidate's `_fixed_number` had one contract.
  They are now `_plain_number`. The line survey uses it as well. The
  predicate `_chain_active` was left where it is.
- The entry testset of the chain record injected a reference. It now runs
  every line through a real `Beam` too, with equal messages and
  coordinates. U4 did the same for all five testsets of that record, 307
  runs without a difference.
- The `review.jl` of that record calls `_chain_plain`, so replay it at
  `d8c79fe5`.

Not changed: the refusal does not name the cavity or its line (U3-5). The
refusals of the chain say `e0 = gamma0*mc2` without the charge and nothing
of a strong beam (S9). Their text belongs to the rule below, so the handoff
passes this on.

## The chain rule is being replaced

The [agreement rule](audit_todo_dual_chain_2027_01_02.md#roundoff-and-agreement)
of the previous round has since been broken by another reviewer, and the
attended session replaces it before the push. Nothing here edits it.
Nothing here relies on it forgiving a partial either. A
[mutant](todo_dual_beam_2027_01_02_evidence/mutant_strict.jl) that demands
equal partials passes all seven testsets named below. It fails 43 checks
of the chain record's own testset.

## Controls

Seven [testsets](todo_dual_beam_2027_01_02_evidence/testsets.txt), six new
and one extended, pass 332 assertions. All of them fail on the base, from
`Float64(::Dual)`. Four mutants of the repair fail as well. They drop an
active partial, judge only the outer level, refuse after tracking, and
keep the construction energy. U3 tried two more, the exit of the first
station and the live exit of the nominal map. Older tests in
`reference_preparation.jl` catch both. The new ones do not, because they
compare a dual run with a numeric one. New limits are 16 eps for values, 1e-10 for
first derivatives against central differences and 1e-9 in the
strong–strong case. No existing tolerance changed.

The [fingerprint](todo_dual_beam_2027_01_02_evidence/fingerprint.jl)
writes the bits of the factors, coordinates, references and kick scales
of 12 lines through four carriers in both precisions. Its 306 lines are
[identical](todo_dual_beam_2027_01_02_evidence/numeric.txt) on both trees.
U3 matched 870 further line cases, 90 with a program and 14
strong–strong ones. A live turn allocates the same bytes. One compiled
image read 192 B more for a whole `execute!`, and a fresh image of the same
source did not.

## Neighbours

All of these behave the same on the base with bare coordinates. None
drops a partial without an error. The [replay](todo_dual_beam_2027_01_02_evidence/neighbours.txt)
prints each.

### Observers and records

**Confirmed, minor.** Dual coordinates stop in `Float64(::Dual)` after the
particles have moved, at a BPM (`BPMObserver.jl:289`), a `MomentObserver`
(`BeamObservers.jl:1387`), a `CoordinateSnapshotObserver` (`:1133`), the
luminosity row of a strong beam with a `RunArtifact` (`Tasks.jl:2430`) and
the loss rows of an aperture with one (`RunArtifact.jl:3462`).
OCT-DUAL-OBSERVERS keeps them.

### Torn coordinate records

**U4-5, confirmed, minor to moderate.** `write_beam_coordinates` writes the
particle count before it converts the coordinates (`Beam.jl:2400`). A
failed call leaves four bytes in the file. The next good record is then
read four bytes off, and `read_beam_coordinates` returns numbers such as
7.8e-97 without an error. OCT-COORDINATE-RECORD keeps it.

### Collisions of two beams

**Confirmed, minor.** The default equal-area slicing stores `one(T)` in a
`Float64` vector (`slicing.jl:270`). PIC stops in `plan_fft!`
(`interface.jl:1402`) and the spectral solver at `spectral.jl:819`. By then
the elements before the collision have moved the particles. An untyped Gaussian solver does not take a
dual `kbb1`. The Gaussian solver tracks duals with the other slicings.
OCT-DUAL-STRONG-STRONG keeps these.

### Duals without partials

**U3-3, confirmed, minor.** `ForwardDiff.Dual(0.01)` has no partial slots.
Two bare rings stop in an `UndefVarError` from the chain rules. One ring on
a referenced beam now gets there too, where the base gave a `MethodError`.
OCT-DUAL-EMPTY keeps it for after the rule is replaced.

### Plain inputs

`Beam` refuses a dual `npart`, `charge`, `mc2` or `E0` in a bare
`MethodError`, even with zero partials. OCT-DUAL-REFERENCE-INPUT now
covers these too.

## Reproduction

Use Julia 1.12 from the root of the tree under test, with ForwardDiff
1.5 in a second environment as in the
[previous review](audit_todo_dual_cavities_2027_01_01.md#reproduction).

```bash
e=docs/history/todo_dual_beam_2027_01_02_evidence
export CUDA_VISIBLE_DEVICES="" JULIA_LOAD_PATH="$PWD:$env:@stdlib"
run() { julia --startup-file=no --project=. --threads=4 "$@"; }
run $e/verify.jl
run $e/review.jl leads
run $e/review.jl neighbours
for probe in reproduce fingerprint strong_strong; do run $e/$probe.jl; done
t="Beam reference: the remedy for a seeded accelerating cavity keeps the kick of a strong beam and of a collision behind it"
run test/run_extracted_testsets.jl "$t"
OCTOPUS_EXTRACT_PRELUDE=$PWD/$e/mutant_strict.jl run test/run_extracted_testsets.jl "$t"
```

Run `fingerprint.jl` on the base as well and compare. The
[leads](todo_dual_beam_2027_01_02_evidence/leads.txt) are printed for both
trees.

## Checks and limits

Everything ran on the CPU with four threads and Julia 1.12.4.

- `Pkg.test` with `only=` ran twelve suite files on this source. They are
  `turn_modulation`, `beam_reference`, `reference_preparation`,
  `strong_beam_scales`, `strong_strong`, `ptc_elements`, `task_selection`,
  `elements_tracking`, `lattice_machine`, `artifact_observers`,
  `element_constructors` and `lattice_identity`. All 728 testset units
  passed. Every testset that needs CUDA was skipped, and 17 suite files
  did not run.
- The core sweeps failed in that run and the run ended red. Its frozen
  tree came from `git diff`, which leaves out new files, and the index
  already named this record. The core sweeps and `beam_reference` were run
  again on the complete tree, frozen from the Git index. The commit
  message gives the result. An earlier run of the same files on the
  candidate passed 753 units with the core sweeps.
- `validate_element_metadata()` and both `element_help` forms pass for
  the four cavity kinds, the registry snapshot is unchanged and the
  symplecticity contract passes.
- `validation/tracking_backend_consistency.jl` passed its CPU legs on
  this source, with 311 bitwise instances in each precision. Its CUDA
  legs were skipped. They and the full four-thread gate with CUDA
  active are owed before the push.
- U3 and U4 read the candidate. U4 also read both repairs. The sentences
  on S7 and S8 came after that and change no code.
- Station fields drawn from a generator were not tried with duals.
- MPI was not run.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Dual coordinates in beam factors | Closed | Execute the same dual Phase6DRep directly and through Beam on a one-cavity task. Check the scalar factor conversion, a referenced and a coordinate-only beam, and a numeric control. Preserve derivatives or refuse before tracking with a working remedy. | [U4-2](audit_todo_dual_cavities_2027_01_01.md#beam-factors) OCT-DUAL-BEAM |

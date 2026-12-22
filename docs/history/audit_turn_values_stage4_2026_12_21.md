# Neighbour audit of turn values, stages 1–4

## Scope

Octopus compiles a description of an accelerator into particle maps. One
task tracks through a line, optionally against rigid Gaussian beams.
Another tracks two lines separated into blocks by collisions. Both can
lower expressions into a host row shared by the tracking maps and the
recorder. This review asks whether adding placement motion preserves
that agreement, particularly across changes of frame, task boundary,
schedule, launch route and precision.

[Scope declared before the review](turn_values_stage4_2026_12_21_evidence/scope.md).
The comparison starts at `4383edad`, with the runtime of `e6feb995`.
The coordinator reviewed the stage 4 changes, traced the interfaces
below through stages 1–3 and ran the measurements. Three independent
source reviews covered [geometry](audit_turn_values_stage4_2026_12_21_unit_reports/U1_report.md),
[bindings and records](audit_turn_values_stage4_2026_12_21_unit_reports/U2_report.md)
and [execution](audit_turn_values_stage4_2026_12_21_unit_reports/U3_report.md).
Their file inventories, revision notes and proposed reproductions
describe the work in progress. The coordinator's checks and dispositions
below supersede their predictions. Line numbers in the ledger refer
to this stage unless qualified.

This is a targeted neighbour review. The collision algorithms, noise
models and numerical tolerances were unchanged. We did not derive
their dynamics again. The other energy models, MPI and strong-strong
reference programs, generator restart, changes to spectral synthesis
and a Perlmutter study are separate work. No external Bmad comparison
was attempted. The placement reference is the framework's established
numeric construction, with the existing MAD-X and PTC checks retained.

## Coverage and traceability

Paths below start at `src/`. U1, U2 and U3 identify the independent
reads. The coordinator checked the changed lines, the stated callers
and the tests or measurements in the last column.

| Design | Implementation and neighbours | Executing checks |
|---|---|---|
| D1, D3–5. One effective placement | U1 and U2. `knowledge/Knowledge.jl` at the mutation guard, typed input storage and `compile_runtime`. `elements/beam_line.jl` at the merged entry, physical line compile and override widening. `lattice/composition.jl` at 44, `lattice/toml.jl` at 1384. | Registry-derived construction replay of both precisions, five roll spellings and a typed nested line before and after TOML. The same family is placed four times with one override. The boundary check runs on both task kinds. |
| D4–6. One turn's map | U1. `elements/misalignment.jl` at 291, 599 and 754, `ref_tilt.jl` at 54 and 104, `floor_plan.jl` at 70, 207 and 249. `tasks/turn_placement.jl` at 22, 54, 70 and 202. | Curved parent, partial arc, rotated member, zero and nonzero errors, both conventions, long CPU assembly, signed zero on a marker and a bare nominal pass. Explicit static warning checks for three magnets. |
| D2, D6, D8–9, D12–13. Shared register and state | U2. `knobs/turn_values.jl` at 347 and 393, `tasks/turn_buffer.jl` at 37, 119, 218, 252 and 339. `tasks/turn_plan.jl` at 46, 158, 242 and 299. | T3 compares the full trajectory and series for K of 0, 1, 7 and automatic. The shifted walk and delayed sequence reuse one source per step. Retuning and interrupted prefixes exercise the distinct lifetimes of the working state and the committed position. |
| D5, D10, D16. Launch and typed cells | U3. `elements/turn_modulated.jl` at 68 and 154. `tasks/turn_segments.jl` at 12, 87 and 178, `track/phase6d_track.jl` at 232, 808, 955 and 1003, `track/strong_beam_track.jl` at 682–730. | New CPU and CUDA trials through zero, fused and lifted launches, isolated and fused luminosity, a changed live mask and a nonempty beam after an empty one. The two rounding files and tracking driver check unchanged implementations. |
| D6, D11, D14. Admission and recording | U2 and U3. `tasks/Tasks.jl` at the window and general loop, admission and isolation helpers. `tasks/strongstrong/interface.jl` at 4483 and the paired turn loop. `tasks/turn_record.jl` at 3, 49, 76, 222 and `tasks/RunArtifact.jl` at 2699, 2920, 2983 and 5178. | Invalid first replay on both task kinds, a later interruption on one rank, typed placement labels, reserved state and generator position, a user action that changes a static term. Existing append and corruption checks run alongside the new tests. |
| D5. Quantities derived from geometry | Coordinator. `tasks/Tasks.jl` at the aperture and arc walkers, weak-strong channels, line bind and survey rebind. `tasks/BeamObservers.jl` at 289, `tasks/strongstrong/interface.jl` at 858 and 894, `tasks/RunArtifact.jl` at 2705, 3087, 3555, 4011 and 4427. | Alternating numeric lengths and curvatures, independent RF identities, weak and paired positions. The [stage record](turn_values_stage4_2026_12_21.md) includes the input list, consumer limits and host costs. |
| D16. Distributed refusal | Coordinator and U3. `tasks/Tasks.jl` at the compile agreement, both task compiles, `tasks/turn_buffer.jl` at 204 and `tasks/turn_plan.jl` at the digest and rank vote. | `test/mpi_seam_check.jl` compares the numerical replay, checks the recorded communicator, rows, fills, valid prefixes and individual rank refusals. The suite's MPI parent joins the shards and checks coordinates against one rank. |

## Formula and state checks

For a local step with displacement d and rotation R, a point carried
by an incoming frame (V,W) has position V + Wd and its axes become WR.
A roll Q about the local longitudinal axis therefore replaces the step
by (Qd, QRQᵀ). Enclosing rolls multiply in traversal order. On a
straight step d is axial and R is the identity, so the body's own roll
does not affect its survey contribution. A partial bend uses its actual
partial arc length. The entrance reference has zero preceding arc.
The centre reference uses half the sum of the member arcs.

The error axes under MAD-X start in the unrolled frame. Expressing them
in the rolled axes gives QᵀWQ and Qᵀd. Subtracting the identity
commutes with that conjugation, so the existing small-angle expression
for W − I can be used directly. Under Bmad the error is already in
the rolled axes. With zero displacement and rotation the change of
frame is exactly the identity. Skipping it also preserves signed zero
and avoids a longitudinal momentum check on the disabled face.
The [theory note](../theory/misalignment_and_patch_maps.md) covers
the drift onto the displaced plane and the origin of the exit map.
The numerical replay compares the two rotations and displacements
separately. It tests the realisation and ordering of these operations.
It cannot detect an error shared by both static and dynamic tracking.

The source is evaluated once before the body and placement read their
registers. With delay k a ring of k+1 samples separates positions n and
n−k for positive k. The recording cursor advances only for tracked
turns. A recompile after a hook replaces the tape and preserves the
prepared source columns. If the hook changes an operand, only the
post-action expression should be judged.

## Findings and corrections

The [review evidence](turn_values_stage4_2026_12_21_evidence/README.md)
lists the working revisions and commands. U1–U3 sometimes identified
the same issue independently. The entries below group those reports.
Where the evidence showed a narrower issue it is stated separately.

### Geometry and binding

* **U1-1, U1-3 and U2-4, moderate.** A live roll on a Float32 child of
  an aligned girder was always being rounded through Float32. For a
  displaced parent this put the exit translation along s at
  −2.0956358×10⁻¹¹ m instead of +2.935635×10⁻²⁰ m for a π/2 roll.
  The typed constructor does narrow. A member override, direct
  assignment, flexible spec and typed line keep the value supplied.
  An initial correction for line keywords still failed six of ten
  construction and snapshot checks. The typed constructor now records
  that conversion and a later replacement clears it. Both controls
  passed, four and ten assertions respectively. The registry replay
  checks the static and changing forms. The CUDA split key also retains
  the immutable frame recipe. A separate control with zero nominal
  pitch previously gave two equal keys for the two alignment conventions.
  Their keys now differ and stay stable through a refresh.
* **U1-2, U2-1 and U3-2, moderate.** Building a body under warning
  deferral is correct only when a realiser will issue the warning on
  the actual inputs. Placement alone had hidden the solenoid,
  hard-edge integral and bend step messages. A static body now keeps
  its initial warnings. Each control went from zero messages to one.
* **U2-2, major.** The assembly boundary guard omitted a dissolved
  root with no structural child. Adding a parent offset after building
  the task was silently ignored, for a number and for a source. The
  guard now includes that root. Both task kinds require a rebuild.
  Existing leaf overrides still use the live occurrence dictionary.
* **U1-4, U2-5 and U2-3, minor.** A kept empty assembly had advanced
  no index. Two occurrences followed by a populated assembly produced
  three identical `beam1/G@1.x_offset` labels. They now get indices
  1, 2 and 3. A separate test found a `reference_program` label on
  a cavity with no program. A moving placement alone no longer makes
  a static cavity request a body realiser. The reference chain
  identifies body requests independently of placement cells.
* **U2-6, moderate.** Widening an overridden pitch for the exact
  reference called the ordinary knob resolver on TURN. It raised the
  no-turn error. Keeping live operands deferred in the override walk
  preserves the pitch at turn 2, 0.0002 radians in the control.
* **U3-1, major.** After a hook moved a static Gaussian offset, the
  isolated luminosity route completed two turns and kept only the first
  row. The hidden-beam admission now runs on the replacement line too.
  The second turn is refused, the completed prefix remains and the
  task cursor stays at the window entrance. Use fused CPU luminosity
  with a wrapped beam and an artifact.

### Validation and execution

* **U3-3 and U3-4, major and moderate.** The empty-beam CUDA path did
  no preflight. Its cached plan let a subsequent task action change
  px by 10⁻⁶ before the wrapped kernel refused 1,024 threads. The
  measured kernel used 212 registers and admitted at most 256 threads.
  Distinguishing empty plans leaves px at zero. The global preflight
  also used one cache entry across both loss masks. Both kernels
  measured the same 256-thread ceiling here. The demonstrated issue
  was the missing second check. Both the task and kernel caches
  now include the mask type.
* **U3-5, major.** With an invalid first offset, replay removed turns
  [0,1] from an existing luminosity channel. The new first-row check
  precedes replay. The channel remained [0,1], and both task types
  retained the single previous execution and its two recorded rows
  in the no-action test. A setup failure after first-row preparation
  must also release the plan. The outer cleanup restores nominal
  handles on that path. The refusing-observer control passed on both
  revisions checked. The intermediate U2-8 concern is closed by that
  evidence. A prepared artifact may retain its ledger entry on a later
  bind failure, per the existing artifact protocol.
* **U2-7 and U3-7, moderate.** An intermediate correction tested a
  stale zero beta before a scheduled retune made it one. For a program
  with task actions the effective expression is now validated after
  the action and any static recompile. The first replay commit waits
  for that check. The programmed action regression covers both the
  first and second turns at all four buffer settings. Arbitrary user
  actions can themselves change coordinates. No rollback of user code
  is implied.
* **U2-9, moderate.** The first schedule control gave two consultations
  and zero hits. Removing the extra admission lookup alone still gave
  two and zero. The selected segment called the public scheduled runner
  again. The segment now executes the selected hook, retaining its
  receipt. Paired CUDA tracking retains the actual preflighted plan per
  block. The one-turn witness now gives one call and one hit.
* **U3-6, distributed boundary.** A Float32 overflow in the nominal
  frame can fail on just one rank when declarations differ. The
  original single-beam compile preceded activation. In the paired
  task it preceded the first common window vote. Both now agree on
  local compilation success. We tested mismatched nominal inputs
  on two ranks after the change. We did not launch a deliberately
  hanging job or measure a hang on the original source.
* **Additional MPI finding, major.** The first two-rank run accepted
  a divergent generator at turn 2 on both ranks. The two rows
  [0.2, 0.0001, 0.00002] and [−0.2, 0.0001, −0.00002] produced the
  same comparison value. The sign changes affected the phase and
  offset together. The vote now uses a word from the standard SHA
  checksum over only the populated register bytes. The fixed-size
  vote and the fallback that locates the first disagreeing row remain.
  The independent row control distinguishes the input pair. The
  two-rank rerun checked eight cases and twelve refusals per rank,
  including the valid two-row prefixes on disagreement, error and
  interruption. A digest comparison cannot prove that callbacks are pure.

## Results, limits and follow-up

See the [stage record](turn_values_stage4_2026_12_21.md) for the test
report, unchanged contract tolerances, two-backend measurements,
same-revision controls, file-by-file exceptions and reproduction
commands. Host numeric construction and device-ready frames agreed
in the tested cases. The first trajectory assertion incorrectly
assumed two differently specialised CUDA kernels would also be
bitwise identical. Its correction, the negative control omitting
motion and the measured distances are given in the record. The
initial timing probe assumed the outer roll of a moving assembly
was active even when its input was zero. That assumption was
removed before measuring either arm.

The wider review did not find a second advancement of a shared
iterator or a lost aperture id on the exercised paths. The schedule
test measures stateful in-line decisions on both task types. It
does not make arbitrary user hooks reversible. Use the caller's
original entrance coordinates when retrying an interrupted
execution. The device preflight measures specialisations reachable
on this GPU. The precision study cannot bound unrelated large
lattices. The CUDA-hidden checkpoint and the full gate have
separate scope. This pass adds no linter, external Bmad reference,
solver comparison study or new physics acceptance tolerance.

The [hidden checkpoint](turn_values_stage4_2026_12_21_evidence/hidden.txt)
ran 822 units across 23 files with CUDA deliberately hidden. Its MPI
child completed at one, two and four ranks and at two and three
balanced ranks. The default three-rank launch returned the expected
shard-rule refusal. Both PIC consistency checks and the 2,925
assertions of the launch test passed. See the
[launch receipt](turn_values_stage4_2026_12_21_evidence/hidden-mpi.txt).

The [open ledger](../todo.md) carries the survey cost decision,
the short-call and nested-frame costs, and the unresolved mesh
and moment differences under their original criteria. The versions
and negative-control inputs in the evidence directory retain the
earlier failures alongside the final results.

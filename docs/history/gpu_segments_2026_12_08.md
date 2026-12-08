# Plan step 8: GPU line segments and `measure_execution`, and the owner's answers to plan step 7's questions (2026-12-08)

**Status (2026-12-08): done; the full gate in section 6 (red twice on a driver's bit-for-bit mean, fixed, then green).** Plan step 8 of the owner's decisions of 2026-12-04/05
([record](owner_decisions_2026_12_05.md), decision 3; the `../todo.md` rows "GPU line segments and the execution
measurement" and "Large CUDA fused tuple exceeds kernel parameter memory"), carried out under the handoff the
owner approved with changes on 2026-12-08 in one interview (`../HANDOFF.md`, section 8), and beside it, sharing
its review and gate, the work of the owner's answers to plan step 7's fourteen question groups
([record](thick_magnets_sad_fringe_2026_12_07.md), section 7) and three rows the owner placed in the batch: the
`_lattice_bend` abort, the rounding-class kernel rewrites, and the Green cache's field-structure study. Three
answers differed from the session's recommendation (section 1). Midway the owner set a direction for rounding:
few-ulp divergences are not to absorb much effort, but a disagreement that signals a design issue must be found
(section 4); the next session is a triage of them (`../todo.md`).

Probes, logs, unit reports, patches and the reviewers' leads are kept untracked under `result/plan8_2026_12_08/`
(copies of every report and lead file in its `units/`) and `/tmp/claude-octopus-plan8/` (the owner's usefulness
rule of 2026-09-15); the split class's table and its `--write` log, and the two studies' summaries, are committed in
[`gpu_segments_2026_12_08_evidence/`](gpu_segments_2026_12_08_evidence/). Every number below is quoted from a
unit's report, a reviewer's leads or a coordinator's log there.

## 1. The interview and CI run 518

The handoff's state was verified as recorded with no difference (`main` level with `origin/main` at `7def736`,
the tree clean, the worktrees the main checkout and `paper-cpc`, no job). CI run 518 (id 47987848822) on
`7def736`: green, six shards and the accounting job, 40 min 11 s. The owner approved the handoff with changes and
answered every question in one interview (`../HANDOFF.md`, section 8; the `../todo.md` row "Plan step 7's
questions for the owner"): the case L residual accepted; a mixed Float32/Float64 beam pair refused; the one-type
rule on the beam-facing quantities only; the smaller strong-strong items kept, R2-13's message naming the flag;
the dispersion's (i) to (iii) accepted, the SVD margin a later row; the PTC cavities' strength beside a ramp
refused zero included, the prepared ramp route a later row; a cavity's declared reference held to the beam's;
SAD's soft edge carried and its y^4 term kept, a per-key effectiveness baseline; the line rule accepted; the
rounding-class items kept. Plan step 8 written and implemented in this session (no review pause); the bitwise
clause a measured class if CUDA splits cannot be bitwise; the setup as written; the push after the green gate;
the answers' work beside plan step 8. Three answers differ from the session's recommendation: `/pic_mesh_cells`
split per direction now, the late slope measured now, the registry examples made physically sensible now. The
owner also placed three rows in the batch (the `_lattice_bend` abort, the kernel rewrites, the Green-cache field
study), and asked mid-session for an estimate of the remaining plan and for a plan of the rounding triage
(section 4).

## 2. The units

Seven units in agent worktrees at `7def736`, each with a depot of its own
(`result/plan8_2026_12_08/bin/jl-<unit>`), integrated as `git diff 7def736` three-way onto `main` in arrival
order; SG at effort xhigh, the others high.

**Unit SF** (`9386f9c`), the owner's answer 10 (i), (ii). Under `bend_fringe_model = :sad` a face with
`fint * hgap != 0` carries SAD's linear soft edge, F_B = 12 FINT HGAP, chained as BBSCL's `mbcore_KO` applies it
(`_sad_soft_edge_extent` the one rule, `_fringe_dipole_sad_soft` the map, a `FRINGE_SAD_SOFT_EDGE` bit), the
refusal removed; `:exact` and gap-free `:sad` bitwise unchanged on CPU and CUDA in both precisions. The map is the
exact flow of one generator (symplectic to 2.2e-19 per face); its cubic is PTC's, its linear vertical focusing
PTC's at delta = 0 but scaling as 1/p, its horizontal terms SAD's alone; SAD's y^4 factor kept, its origin OPEN
(theory section 6.3.3). Against BBSCL (a second host harness, its reference table committed): soft faces 2.0
ulps of scale, BBSCL against Octopus at 256 bits 48.2. BBSCL's `bend_map` also shortens the body under F_B
(`Lpr`, 3.7e-8 at beam amplitudes): not carried, an owner question.

**Unit CV** (`92d10a8`), the owner's answers 8, 9, 10 (iii), 14. The executing beam is the reference chain's entry
link: the first declaring cavity must hold the beam's Lorentz factor and every cavity declaring a particle the
beam's species, refused by name (on `7def736` eight probe cases were accepted, three registry examples on 275 GeV
protons among them); compiled lines holding a declaring cavity are keyed on the reference. The PTC cavities'
`strengthX`/`strengthY` default to "not given", a given strength beside a ramp refused, zero included. Nine
registry examples moved to machine values at the survey's 275 GeV proton beam, every measurement that read them
kept on its point (`_example_measurement_point`): the effectiveness contract's 631 deviations identical. A
per-key baseline in the effectiveness contract (`_effectiveness_key_baseline`), used for `bend_fringe_model`.

**Unit SS** (`ef253eb`, `5108572`), the owner's answers 2 to 5. A mixed Float32/Float64 pair refused by name on
every route (`_refuse_mixed_beam_pair`, first in `_resolve_solver_type`; every rank under MPI); every solver's
report and collision receipt carry `field_workspace_type`; `/pic_mesh_cells` gains a `source_beam` column (on a
0.1 m bunch against a 1 mm one at beta* = 1 cm the short beam's cells are 2.27x the long beam's on `:slice_pair`).
The follow-up `5108572`: plan step 7's record (section 7, question 4) told the owner that "two lines' solvers are
compared after resolution (R2-10)", the owner kept it "as taken", and the code compared them BEFORE resolution
(R2-10's fix had changed only the message); the approved behaviour is now implemented
(`_resolved_collision_solver`). The record's misstatement is noted beside it (section 8).

**Unit ME** (`0cc8e21`), owner decision 3. `measure_execution(task; variants, turns, repeats)` and
`best(report; planned_turns)` in `src/tasks/ExecutionMeasurement.jl`, for `TrackingTask` and `StrongStrongTask`,
on copies with a throwaway in-memory artifact, never from `execute!` (a parser check). Demonstration (case L,
262,144 particles, 20 turns): CUDA threads 64/128/256 at 26.9 to 27.2 ms per turn, bitwise equal; CPU threads
1/8/32 at 1800/310/92 ms, 103 ulps of scale from the CUDA arm. Found: `threads = 512` on case L crashed the fused
launch (172 registers allow 256 threads per block), handed to SG.

**Unit KR** (`c70b4cb`), the rows "Rounding-class kernel rewrites" (with plan step 7's question 12) and
"`_lattice_bend`'s direct form aborts". Four rewrites, each judged by its distance from its own 256-bit result:
the faces' momentum from the two face maps together (`_composed_px`: a bend with 0.1 rad faces 3585 -> 3.0 ulps
of px's scale, every fringe 8277 -> 33; SF's BBSCL arm with faces 507 -> 3.0); the identity face pair left out at
compile (8349 -> 0.6); the boosts' `h` (1714 -> 1.5; in Float32 `h0` had been exactly zero, the term dropped, not
rounded); the chromatic drift's `sqrt(1 - q) - 1` (2049 -> 0.5). The classes re-measured CPU against CUDA: the
boosts 65536 -> 8, the faces 229704 (Float32 1.46e6) -> the body's bound. Five unguarded square roots (`_lattice_bend`,
`_wedge`, the exact fringe's y root, the strong beam's two virtual drifts) die as a dead particle. The fingerprint:
24 of 344 arrays moved, all faced magnets, toward the exact result; the table re-recorded.

**Unit ST** (`cf3b634`), the owner's answer 6 and the Green-cache row. The late slope: 64 runs of 1500 turns; the
N-independent part `a` stays about 1.1e-6 per turn whatever turn the window starts at (1.07 from turn 100, 1.10
from turn 1200): a cache-independent floor, not relaxation; its origin open. The field structure at the
strong-strong example's production point (1M electrons, 400k protons, 1124 turns, five seeds), cached against
uncached at matched cells (87 x 100, read from `/pic_mesh_cells`): the proton tune footprint equal to 4e-6 (0.05 %
of the beam-beam tune shift; the cell size alone moves it 4e-5), the electron footprint and the coherent dipole
spectrum not resolved apart, the luminosity 0.099 % higher with the held mesh (t = 19.5). CPU only.

**Unit SG** (`35ede04`; phase 1 the note, phase 2 the implementation), owner decision 3. The design note
[`../design/gpu_line_segments.md`](../design/gpu_line_segments.md) (D1 to D15; ME's part as section 8, its
amendments as 8.1). The probe on `7def736`: the parameter limit 32764 B with a 248 B fixed part, CUDA.jl's count
reproduced to the byte (the stage-0 1024-operation fixture 67832 B in Float64, 36088 B in Float32); splits not
bitwise by construction: 24 of 372 arms moved, all next to a patch or a pole face whose radicand
`(1 + pz)^2 - px px - py py` the device contracts differently in a piece than in the whole kernel; against a
256-bit run the one kernel, the split and the CPU sit at the same distance (a reorder, not a lost digit).
`segments` on `CUDALaunchConfig` in four forms (`:auto` the one kernel when the line fits, else the fewest fitting
segments; `MaxSegment`, `SegmentCuts`, `SubLines`), refusals with remedies, the receipt, the effectiveness test;
the 1024-operation fixture launched in 3 (Float64) and 2 (Float32) segments; an explicit thread count above a
kernel's own limit refused by name before launch (the fused and weak-strong kernels); the measured-line table's
Float32/Float64 key collision fixed (`_line_key`). The coordinator dropped SG's 1024-member measured-line row
(the gate's CUDA arm overran its 900 s kill at a loaded host): its test states its own bound.

**The split class on the merged tree** (`ca1dde1`): after KR's face rewrites the worst moving arm is 243.5 ulps of
scale (Float64) and 264.0 (Float32), down from 2733.5 / 3173.9 on `7def736`'s kernels; the bound 1024 / 2048
written by the script's `--write`. A CPU sensitivity probe of the same line (one ulp on px after every turn)
reaches 497.5 / 473 by turn 17, above the split's worst: the split reorders the last bits.

## 3. The review, its fix units and the neighbour audit

Three reviewers at xhigh: R1 (KR, SF, CV) and R2 (SS, ME) on `5108572`, R3 (SG) on `35ede04`.

R1: a defect, R1-8 (KR's face classes took the body's bound with every row measured at an inactive soft
quadrupole fringe; with it running, CPU against CUDA reached 25278 ulps of scale in Float64 and 41936 in Float32,
7772 to 23450 from the 256-bit result); R1-3 (the MAD-X translator's CODATA 2018 masses against src/constants'
CODATA 2022, 1.35e-9 apart, refused a translated cavity on its own beam); R1-6 (a pre-existing unguarded square
root in `_frame_change`); gaps R1-1 (a weak bend's z in Float32 grows as 1/b0), R1-2 (stale BBSCL tolerances), R1-4
(the beam check's tolerance precision), R1-5 (no check under a ramp), R1-7 (six more unphysical examples).
R2: a defect, R2-1 (`measure_execution` left the knob table moved by a ramp); gaps R2-2 (repeats reused a copy's
Green cache), R2-3 (the differing flag unnamed at the seam of SS's two commits), R2-5, R2-9 (a non-reproducible
CUDA reference); `only=mpi` green (4037 passes), its first run on the batch. R3: a defect, R3-11 (a Float32
anti-vacuity pin red after KR's rewrites); gaps R3-1 to R3-4, R3-6, R3-10 (a check that could not fail off the
class's point), R3-13 (a thread refusal mid-turn left the beam moved).

Fix units on `35ede04`: FX-SS (`623cf2d`), FX-CV (`62c5aa2`: one source for particle constants with a tripwire;
the tolerance in the references' own precision; the check under a ramp at each window's first turn; six
examples), FX-ME (`44ff565`: the knob table restored after every call; a fresh copy per call; a variant against a
non-reproducible reference judged within 4x the reference's own spread), FX-SG (`e9e30dd`: every kernel checked
before its first launch; NOT JUDGED off the point; refusals with remedies that are themselves accepted), FX-KR
(`f6808f3`: the soft quadrupole fringe's cancellation, pre-existing on `7def736` at 16290 to 50770 ulps from
exact, removed by an increment form; every faced magnet within 7.1 ulps of exact; the face classes the larger of
the body's bound and a floor; `_frame_change` guarded).

The neighbour audit, the three reviewers' second pass on `bcbb08b`: every first-pass lead closed on its own probe; new leads: R1b-1 (a
ramp-route refusal printing remedies the ramp refuses), R1b-4 (a Float32 `gamma0` refused for the thin cavity,
accepted for the PTC one), R1b-2 and R1b-3 (texts); R2-10 to R2-15 (nits in `measure_execution`: an order-dependent
spread verdict, a threads-and-segments variant excluded, a strong-strong variant refused only at its own call, the
per-run setup inside the time per turn, a test of an unused helper, an MPI comment); R3b-1 to R3b-4 (a
strong-strong turn and a tracking turn's actions not pre-flighted, `best` ranking an off-point variant of any
size, the pre-flight walker a hand copy). The second fix units: FX-KR2 (`2c24a56`, texts), FX-SG2 (`939b696`: both
turns pre-flighted before anything moves, one walker for the launch and its pre-flight with a tripwire, an
off-point variant ranked only within the split bound), FX-CV2 (`0cc2c44`: every printed remedy accepted on the
route that prints it, 44/44; one storage rule for a given `gamma0`), FX-ME2 (`87384ff`: the spread verdict symmetric in the two runs, `judged_by = :run_spread`; a geometry change beside segments judged by the split class; a strong-strong `SegmentCuts` variant refused before any variant runs; the unused helper removed; R2-14 stated in `best`'s docstring). R2-14 (the per-run
setup) goes to the owner with unit ME's question 3. The reviewers also confirmed sound: the face rewrites equal the
base's composition at 256 bits (1e-72); the split class unchanged by the soft-fringe rewrite (all 34 arms of the
mixed line equal turn by turn); a measured task's next run equal to an unmeasured twin's; segment variants end to
end on CUDA; the stochastic elements bitwise across segments and turns; `only=mpi` green at 1 to 4 ranks.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The cut into seven units; SG in two phases with the note read before the implementation; the note's six
  questions taken as proposed (one bound per precision judged at the probe's lines; an operation above the budget
  refused; cuts by name refused on a StrongStrongTask; `:auto` the plain greedy fill; no radicand spelled now;
  `best` ranks a NOT JUDGED variant with its note), each for the owner to confirm.
- The 1024-member measured-line row dropped (the gate's CUDA arm), the fixture's test stating its own bound.
- The thread-limit pre-flight done in the batch rather than as a later row; R3b-3's off-point variant ranked
  only within the split class's bound.
- Plan step 7's misstated rule (R2-10, question 4) implemented as the owner approved it.
- The owner's rounding direction applied mid-session: SG kept the split class to one bound per precision and
  measured the distance from a BigFloat run; KR judged every rewrite by its distance from 256 bits; the
  reviewers filed rounding leads against the exact result; ME judges a variant against a non-reproducible
  reference's own spread. The triage plan is `result/plan8_2026_12_08/next_session_rounding_plan.md`, carried
  into `../todo.md` and the next handoff.

## 5. Measurements

The tables of sections 2 and 3, and: the split class's full point on `35ede04` (the evidence directory);
`measure_execution`'s demonstration (section 2, unit ME); the late slope and the field structure
(`../../validation/README.md`, `../theory/slice_longitudinal_interpolation.md` sections 11.2 and 11.3; the run
data under `result/plan8_2026_12_08/study/`).

## 6. The gate

The full gate in its parallel form, CUDA active (RTX 4500 Ada), no agent or other job on the host:

| run | tree | result | wall |
|---|---|---|---|
| 1 | `ff0d0db` (the record before the gate) | red: 27 of 28 workers `ok`, 813 testset units each once; `cuda_validation.jl` failed in "CUDA-requiring validation scripts run in the gate's CUDA arm": `profiling/crab_cavity_noise_backends.jl`'s CUDA arm produced no row ("ARMS WITHOUT A ROW: cuda at N = 2000") | 29.1 min |
| 2 | `ff0d0db`, rerun with a GPU memory logger | red, the same script, the same symptom; GPU memory peaked at 8580 of 24570 MiB (5 s samples), so not a memory effect | 28.1 min |
| 3 | `a2c1e07` (the fix below) | **green**: 28 workers `ok`, 813 testset units each once, 176,056 passes, 0 failed or errored, 1 standing broken mark; the CUDA arm's 26 scripts in 1236.5 s | 30.3 min |

The cause, reproduced outside the gate by running the driver under the gate's `--check-bounds=yes`: "REJECTED:
driver's lumi_mean = 1.0633624229276382e30 but CRAB-NOISE says 1.0633624229276379e30". The driver and the
harness both form the mean as `sum(values) / n`, and `sum` is an `@simd` loop whose order follows the process's
flags: the driver under the gate's flag sums in order, the harness child vectorizes (`../experiences.md`, "An
`@simd` sum rounds by the process's flags"). The two had agreed by accident; this batch's arithmetic moved the
luminosity values enough for the two orders to part by 2.8e-16 relative. Fixed in `a2c1e07`: the elementwise
emittances stay bit for bit, `lumi_mean` is held to 8 eps relative (red with the flag before, green after; without
the flag the script was green throughout). A category-A disagreement in the owner's triage terms, and an example
of the rule the triage proposes: a reduction compared across processes is held to its rounding, not bit for bit.
Gate logs: `result/plan8_2026_12_08/gates/full_gate{,2}_ff0d0db.log`, `full_gate3_a2c1e07.log`.

Checkpoints before it (development checks, not gates): a CPU `only=` of eight suite files on `c70b4cb` and of
eleven on `bcbb08b`, green; on CUDA the two cross-backend class testsets (1316 and 200 passes) and the
fingerprint's stored check (344 equal) on `5108572`; the split class's full point on `35ede04`; the reviewers'
`only=mpi` on `5108572` (4037 passes); the units' own runs named in sections 2 and 3. The closing commit carrying
the next handoff is markdown only; it passed the fast lane on its own tree before the push.

## 7. Questions for the owner (the next handoff asks them)

Grouped; each with its measurement in a unit's report or the leads named (`result/plan8_2026_12_08/units/`). The
rounding questions (the tiny-angle bend's z and the Float32 weak bend, the drift-kick body's cancellation, widening
the measured ranges, the exact fringe's FINT*HGAP edges, the frozen example points, the plain radicands) are the
`../todo.md` row "Rounding triage: few-ulp divergences against design signals", the next session's task.

GPU line segments (SG, R3):
1. The note's six questions, taken by the coordinator as proposed (section 4): one bound per precision judged at
   the probe's lines; an operation above the budget refused; cuts by name refused on a StrongStrongTask; `:auto`
   the plain greedy fill; no radicand spelled now (the triage); `best` ranks a NOT JUDGED segment variant with its
   note, and only within the split bound (R3b-3). Confirm or change.
2. The 1024-operation fixture's agreement stated in its test (1024 / 256 ulps of scale) instead of a measured-line
   row (the gate's CUDA arm and the class testset's time): accept?
3. Case L in Float32 runs 2.2x faster in four kernels than in one (15.9 / 10.1 / 7.2 ms per turn at 1M particles
   for k = 1, 2, 4; Float64 unchanged): should `:auto` ever split for speed, or is that `measure_execution`'s job?
4. A turn plan built later in a window (a recompile, an action changing the active hooks) is pre-flighted when it is
   built, before that turn's first segment, not before turn 1: accept?

`measure_execution` (ME, R2):
5. A variant whose call fails: stop the measurement (today) or report it as an excluded row?
6. Across backends, should a variant be compared by a stated rounding class by default (today: bitwise, the
   reference's own spread when it does not repeat, or a caller's `match_rule`)?
7. The per-run setup inside the time per turn (case L, CPU: 53.8 ms per turn at turns = 1 against 42.8 at 25),
   which `best` multiplies by the planned turns: report a per-turn slope from two turn counts instead (R2-14)?

Strong-strong (SS):
8. An old `/pic_mesh_cells` table read with `source_beam = 0` and appended to: keep, or refuse the append?
9. The `:lattice` PIC Green table is tabulated in Float64 and rounded into the beams' type; recorded as the
   workspace's type with the table named in the reason: enough?
10. A public helper to convert a built beam to another numeric type (the mixed-pair refusal's remedy rebuilds it)?

Cavities and examples (CV, R1):
11. A strength-route cavity's `gamma0` names no particle, so the species check cannot reach it (a 275 GeV-gamma
    cavity "fits" an electron beam of gamma 293): store the particle when built with `reference = ...`?
12. The beam check's energy tolerance (1e-10 + 4 eps of the precision the references were given in): keep?
13. The fifteen moved registry examples' sources were written from memory (EIC-class fields at 917 T m): the
    owner to check the table in unit CV's report.
14. The MAD-X language constants (`emass`, `pmass`, `erad`) now follow src/constants (CODATA 2022), so a deck that
    uses them differs from MAD-X's own values by about 1e-9: keep one source, or keep MAD-X's values for decks?

SAD fringe (SF):
15. BBSCL's `bend_map` also shortens the body under a soft edge (`Lpr`; 3.7e-8 at beam amplitudes, 4.0e-6 at
    5 cm, zero on a rectangular bend): carry it under `:sad` (it changes the body's field and the frame's arc), or not?

Studies (ST):
16. The late slope's floor (about 1.1e-6 per turn at grid 64, higher at 128): a grid scan or a mesh-free control to
    tell physical diffusion from a mesh systematic?
17. The field-structure row is closed on the CPU at 1M / 400k particles: want the CUDA route at production N
    (2.56M / 1.02M) and a kicked-beam coherent-tune measurement before any default change?
18. The held mesh's luminosity bias (+0.1 %, a 4 % smaller spread): a note in the solver's documentation?

## 8. Amendments to frozen notes and records

Dated addenda, beside the text they amend: `../design/run_artifact.md` ("Artifact schema": `/pic_mesh_cells`'s
`source_beam`, unit SS); the plan step 7 record
([`thick_magnets_sad_fringe_2026_12_07.md`](thick_magnets_sad_fringe_2026_12_07.md)), an addendum: its section 7,
question 4 stated that two lines' solvers were compared after resolution (R2-10); the code compared them before,
and plan step 8 implemented the rule as the owner approved it; and its provenance directory
`/tmp/claude-octopus-plan7/` was deleted on 2026-12-08 at the owner's word (the reports, leads, patches, survey
tables and gate logs survive in `result/plan7_2026_12_07/`). The new design note
[`../design/gpu_line_segments.md`](../design/gpu_line_segments.md) is written in this batch.

## 9. Ledger

`../todo.md`: the plan-of-record row's step (8) marked done with (8b), the rounding triage, next; seven rows
closed into the archive ([`todo_ledger_archive.md`](todo_ledger_archive.md), "Seven rows closed by plan step 8"):
"Plan step 7's questions for the owner", "`_lattice_bend`'s direct form aborts ...", "Rounding-class kernel
rewrites ...", "The cross-turn Green cache: a field-structure observable ...", "GPU line segments and the
execution measurement", "Large CUDA fused tuple exceeds kernel parameter memory", "Knob-given values and the
flexible form ... the beam-versus-cavity reference check"; opened: "Rounding triage: few-ulp divergences against
design signals" and "Plan step 8's questions for the owner"; the two later rows of the interview ("The
dispersion's SVD margin ...", "The prepared ramp route for the PTC finite-length cavities") opened with the
approval (`68c08a7`). CI run 518 in the archive's CI table (`68c08a7`). `../experiences.md`: seven lessons ("A bound
measured where a feature is inactive bounds nothing about the feature", "A record's \"taken\" is checked against the
code before the owner approves it", "Remove the cancellation first: the reorder noise above it shrinks with it", "A
check at compile needs the compile cache to key on what it checks", "A moved example moves every measurement that
defaulted to it", "A measurement that runs a task restores what the task writes outside it", "A refusal after the
first launch is a mutation"), and a dated note beside plan step 7's "Removing an untaken branch ...".
`README.md`: this record and its evidence directory.

## 10. Not verified

- CUDA beyond the blocks and scripts named: `only=cuda` was run by no unit on the final tree (its blocks
  extracted); the gate's CUDA arm (section 6) is the run.
- `--check-bounds=yes` runs of the units' probes; a multi-GPU `device=` variant; `measure_execution` under
  `mpiexec`.
- The Float32 928-operation boundary of the fit rule; the split class beyond its six lines (NOT JUDGED by design).
- The field-structure study on CUDA at production particle counts; a kicked-beam coherent tune.
- The GPU survey at its default K = 16 after the examples moved (the gate's smoke at K = 1 ran).
- The cost of a fresh task copy per `measure_execution` call.
- The fifteen moved examples' field values against a machine's published table (owner question 13).

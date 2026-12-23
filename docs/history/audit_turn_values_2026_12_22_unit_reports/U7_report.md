# U7 report: turn cells, plans, segments and the CUDA route

Unit U7 of the independent audit of turn values, 2026-12-22. Frozen tree 57fedefe, RTX 4500 Ada, Julia 1.12.4.
Every claim below is a LEAD. Probes and logs: `result/tva/probes/U7/`.

## Region and provenance

READ in full: `src/tasks/turn_segments.jl`, `turn_plan.jl`, `turn_placement.jl`, `turn_buffer.jl`,
`src/elements/turn_modulated.jl`, `src/track/fused_track.jl`, `radiation_track.jl`, `phase6d_track.jl`,
`strong_beam_track.jl`; `src/track/Track.jl` lines 1-175, 300-346, 860-880 and 955-1006 (the walks; the rounding
constants were not read); in `src/tasks/Tasks.jl` the storage admission, cleanup, window, general loop, fast loops,
`_runtime_entries`, loss record, rebind walks, plan builder and segment executors; the `turn_value_buffer` parts of
`src/policies/Policies.jl` and `src/beam/Beam.jl`; the live magnet and strong-beam realisers they call.
EXECUTED: probes p1 to p16 against a static task per turn built from the turn's numbers (never the package's replay).

## Instrument note

The first `gap` comparator of the probes skipped NaN pairs, so a beam that had died entirely compared as equal.
It was found because `p9` (reference program) reported CPU and CUDA bitwise identical in both precisions, which the
trigonometric and Faddeeva kernels cannot give: the probe line was unstable and all 256 particles were NaN. Those logs
are kept as `*_blind_comparator.log` and are NOT evidence. The comparator now counts live particles and never passes
a comparison with none; `p1`, `p3`, `p4` and `p9` were rerun with it. `p2` was unaffected (its logs state the losses:
28 of 1000, 13,300 of 400,000, and carry a red control: one table entry moved by 1e-6 gives 1e10 ulps in Float64).

A second false alarm, retracted: the first p1 sweep showed a bend with live strengths and a live placement 7e13 ulps
from its static twin. The static twin was the wrong one (see U7-4), not the live element.

## Leads

### LEAD U7-1 [Moderate, confidence high] src/tasks/Tasks.jl:2313
Claim: after a static knob moved by a hook recompiles the line inside a programmed window, a task-level observer keeps
the strong beams of the old compile, and what it reads from them is frozen for the rest of the window, silently.
Mechanism: `prepare_observers!(task.observers, runtime_elems)` runs once, before the loop (line 2226). The recompile
branch (2307 to 2325) builds new `GaussianStrongBeam` objects, re-collects `live_beams` for the artifact and gets
in-line observers prepared again (the plan build calls `prepare_observer!` with the new elements, line 4339), but
nothing prepares the task-level observers again. The old beams are restored to nominal and never tracked. No built-in
observer keeps `runtime_elems`, so this reaches user observers written to the documented lifecycle only.
Repro: `p10_obs.jl` (MEASURED). A 2.5 GeV program, a knob moved by an observer at turn 3. Turns 4 to 7: the observer
reads 6.07383e27 four times, the artifact's channel for the same beam has 7.56394e27, 7.69637e27, 8.40368e27,
8.72944e27. Without the move, or without a program, the two agree on all eight turns.

### LEAD U7-2 [Minor, confidence high] src/elements/strong_beam.jl:3453
Claim: a window over a live Gaussian built on a compiled kernel (`thin = ::ThinStrongBeam`, a documented input) undoes
the user's own change to that kernel, for every other task that shares it too.
Mechanism: the compile keeps the caller's object (`thin = thin_raw`), the realiser copies it once at compile
(`deepcopy(base)`), and `_restore_strong!` writes every field of that copy back at each window's end, including fields
no turn value drives.
Repro: `p8_misc.jl` (MEASURED). Only `sigz` varies. The user sets `k.kbb = 5e-9`. After a window of a static task on
the same kernel it is 5.0e-9, after a window of the live task it is 1.0e-9 (correct: 5.0e-9).

### LEAD U7-3 [Minor, confidence high] src/tasks/turn_plan.jl:139
Claim: a per-turn refusal does not name the turn value, nor the placement, as D6 and D14 promise ("a refusal names the
field, the element, the turn value and the turn"; an unnamed element "is labelled #<index>").
Mechanism: the refusal uses `label`, built from the kind and the spec's own `name`. The placement path and `#<index>`
are computed beside it (lines 166 to 169) but go to `name`, which only the recorder reads.
Repro: `p8_misc.jl` (MEASURED). Two equal beams in a bare tuple, table "bad_size": `gaussian_strong_beam  (constructor
inputs) refused turn 1: ArgumentError: strong-beam transverse sizes must be positive (sigma)`. Neither "bad_size" nor
#1 or #3 appears. In a `BeamLine` that places GSB twice it says `GSB` for both.

### LEAD U7-4 [Minor, confidence med, OUT OF HYPOTHESIS] src/tasks/turn_placement.jl:62
Claim: a named strength stored through `set_param!` (`set_param!(q, :k1s, x)`) has three outcomes: ignored on a static
magnet, refused by name on a live one, and honoured on one whose placement is live.
Mechanism: `_bind_moving_placement` rebuilds the body with `ElementSpec{K}(d)`, whose constructor folds `k1s` into
`ks`. The other two paths never fold. `spec.k1s = x` and placement overrides are refused at the door, so this needs
`set_param!`, which documents that it bypasses the schema. The live result is the right one, the static drop is silent.
Repro: `p6_drop.jl` (MEASURED). Static twins at k1s = the turn's value, the nominal and zero all sit the same 5.39e15
ulps from the live run, as the constructor form at k1s = 0 does, so the static compile reads none of them. Live alone: "k1s has no realiser reading
its turn value". With a live `x_offset`: column `ks[2]` recorded and tracked.

### LEAD U7-5 [Minor, confidence high] src/track/Track.jl:192
Claim: refusing a beam of the wrong precision names an internal type and loses its remedy when the magnet is live.
Mechanism: `_typed_form_names` matches the runtime type against the registry. A live magnet that can change shape is a
`_TurnMagnet`, which no kind registers, so the list is empty and the generic text is used.
Repro: `p8_misc.jl` (MEASURED). Static: `LatticeMagnet: ... or QuadrupoleSpec{Float32}(; ...) or SBendSpec{Float32}...`.
Live: `_TurnMagnet: ... the kind's Spec{Float32}(; ...) form`.

### LEAD U7-6 [Minor, confidence high] src/track/phase6d_track.jl:287
Claim: a CPU line past 128 entries still allocates about 1.5 kB per entry per turn, about 91% of it a type check that a
prepared line repeats every turn although its slot types cannot change.
Mechanism: `_track_prepared!(::_LongTurnLine)` calls `_track_cpu_host_plan!` with one turn, which reruns
`_host_batches_preserve_type` (an inference query and a registry scan per entry). Live and static lines pay the same,
so this is not a cost of turn values, and the refresh itself allocates 0 bytes (T10 holds as worded).
Repro: `p15_alloc.jl` (MEASURED, static, one thread): 130 entries 202,112 bytes per turn, 183,392 in the check. 300
entries 465,952 and 422,752. Expected: the check once per prepared line. No timing was taken.

### LEAD U7-7 [Minor, confidence high] test/suite/turn_modulation.jl:3154
Claim: T10 names lines of 40, 130 and 300 entries, but the 40-entry CPU line is never checked for allocation.
Mechanism: the assertion sits under `if device || n > O._HOST_FUSION_LIMIT` with no else and no skip notice.
Repro: READ. The property itself holds: `p3_long.jl` measured 0 bytes on the 40-entry CPU line, both precisions.

### LEAD U7-8 [Moderate, confidence high, OUT OF HYPOTHESIS, not specific to turn values] src/tasks/Tasks.jl:2359
Claim: once one particle is dead and losses are not allowed (the default), a weak-strong luminosity channel silently
stops: no row is written for any later turn, and nothing warns.
Mechanism: `_add_luminosity(::LiveMask{false}, ...)` lets the NaN through on purpose ("which is what makes the failure
visible when losses are not expected", `strong_beam_track.jl` 40 to 43). The row filter `lum > 0.0`, meant for a
diagnostic that is switched off (0.0), is false for NaN too, so the visible failure is dropped. The strong-strong
documentation keeps a non-finite row and warns once (`docs/public_api.md`, "Kicks, moments and the luminosity").
Repro: `p16_nanlum.jl` (MEASURED, static and live line, CPU and CUDA). An aperture before the beam kills 79 of 500:
0 rows for 4 turns, `last_luminosity` NaN, no warning. Under `allow_lost_particles`: 4 rows. Correct: 4 rows with NaN,
or a warning. Run with `loss_report = false`; the default switch was not tried.

## Clean list

"Bitwise" means every coordinate of every live particle equal to a static task per turn on the same backend.

- H1, CUDA staleness. Bitwise in both precisions at 1,000 and 400,000 particles over 12 turns (`p2`): fast loop, one,
  three and twelve windows, observer, action, in-line observer and action on schedules, K = 0, 1, 5, `:auto`,
  `MaxSegment(1)` and `(2)`, isolated luminosity with an artifact, a line with a bare and a wrapped live Gaussian,
  radiation, a moving quadrupole and a live aperture. Explicit cuts applied at (5, 6) and (4, 5, 7), read from the
  receipt (`p14b`). One task fed CPU and CUDA beams of 300 and 50 particles in turn (`p14`). Windows issued from two
  Julia tasks with a recording aperture and a forced GC: record equal to the dead count at every window (`p11`).
- H2, long lines. 0 bytes in the refresh and bitwise in both loops, 1 (first, middle, last) and 50 live entries, with
  and without a live Gaussian. CPU Float64: 40, 129, 130, 300. CUDA Float64: the same. CUDA Float32: 40, 129, 130, and
  300 with one live entry first or last (`p3`). No boxing. Long CPU plans stay `:elementwise` for 13 live kinds (`p8`).
- H3, fast against general loop: same runs, bitwise. Order as documented. Without a program the refresh precedes the
  task actions, which no value can observe. Luminosity equal to the static twin on every turn, isolated (CPU, CUDA)
  and fused (CPU, short line and 150 entries, two beams, 1 and 4 threads) (`p8`, `p10`).
- H4, knobs. Without a program a move inside the window reaches the next `execute!` in live and static fields alike,
  K = 0 and 5. With a program, an action's move acts the same turn, an observer's or in-line action's the next, one
  recompile, K = 0 and 3 identical. With the package's momentum ratio (within 1 ulp of BigFloat, `p12`) the static
  oracle is bitwise on both backends in Float64 (`p9c`); with the independent ratio it is bitwise in Float32 (`p9b`).
  Fields assigned between windows are seen, including live to static and back (`p4`).
- H5, reuse. Swap at task level and in line, with and without an artifact. Eight beams of 0 to 5,000 particles on one
  task. Wrong precision refused with the beam unchanged. 1 and 4 threads bitwise. CPU, CUDA, both precisions (`p4`;
  the CPU run is Float64).
- H6, clean-up. After a source error, a realiser refusal, an observer error and an interrupt, K = 0 and 3: every cell
  and strong beam nominal, cursor at the entrance, retry bitwise. One spec object in two placements and two tasks,
  interleaved and concurrent: bitwise (`p4`).
- H7. A static line has no plan and no receipt at K = 0, an inactive receipt at K = 3 and `:auto`. On CPU and CUDA
  policies a live line records fills 8, 3 and 1 for K = 0, 3 and `:auto` over 8 turns.
- H8. Every registered line element with a live field launched on CUDA in both precisions (`p1`, `p13`): body fields
  bitwise; live placements, swept for quadrupole, bend, Gaussian, thin RF, aperture and patch only, within 3 ulps in
  Float64 (the bend 38), within 2 in Float32, CPU always bitwise. Values
  crossing exact zero (strength, placement, bend field) bitwise. Accelerating station, single pass and programmed: CPU
  against CUDA within 3 ulps, exit energy as expected.
- H9, walkers. Every function in `src/` that dispatches on `MisalignedElement`, `RefTilted` or `CompositeLine` for a
  property has a `TurnModulated` method or arm (aperture, survey and chain rebinds, arc length, strong-beam collection
  and count, precision, draw type and preflight, context, task-only, particle tunes, reset, CUDA routing, Adapt,
  batching, rounding class, radiation draws). `_line_key` keys the nominal base. No walker was found that stops at the
  wrapper. READ, by grep over the whole tree.

## Unchecked

- `MultiProcessExecutionPolicy`: its consumption of `turn_value_buffer` and every divided path were READ only.
- CUDA Float32 at 300 entries with the middle and the 50 live entries (time limit), CPU Float32 past 129 entries with
  more than one live entry (stopped to free the queue).
- `StrongStrongTask`, including one element object in both lines (outside this region).
- Live named strengths in `p1` (`k1` and the like): excluded there, since they are constructor spellings; `kn` and
  `knl` were swept instead, `ks` and `ksl` on CUDA only through `k1s` in `p13`.
- An interrupt delivered inside a kernel launch rather than from an observer. More than one GPU. Wall times.
- The stage audits were searched for these leads by keyword only, not read. U7-1 to U7-8 did not turn up.

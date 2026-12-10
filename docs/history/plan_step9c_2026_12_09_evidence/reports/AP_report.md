# Unit AP report (plan step 9 part (c) side items: arc positions, draw preflight, leftover process)

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aa18efbdcda0b016b
Branch: worktree-agent-aa18efbdcda0b016b, base 362b5f2 (verified).
Scratch: /tmp/claude-octopus-s9c/AP/

## Progress log
- setup: LocalPreferences.toml copied; precompile in AP depot started.
- item 1 re-measured on 362b5f2 (probe /tmp/claude-octopus-s9c/AP/probes/item1_red.jl, log item1_red_362b5f2.log):
  spec line (Drift 2, ThinRFCavity, Drift 3): ds_turn 5.0; the same with a compiled 2 m drift: ds_turn 3.0, after one turn
  dz = -1.758e-5, dpz = -1.796e-7 (particle z=pz=1e-3, 10 GeV proton, 12 MV, 400.8 MHz); aperture_s after a compiled
  2 m drift = [0.0] (in /losses/aperture_s too); a probe's s after one = nothing. All three confirmed open.

## Item 1: arc positions after a compiled runtime object -- DONE

Change:
- `src/elements/runtime_arc_length.jl` (new, included last-but-one in `src/elements/Elements.jl`): `_runtime_arc_length(op)`
  (Float64 or `nothing`) with methods for every runtime type: `Float64(op.L)` for LatticeMagnet, Solenoid, Corrector,
  RFCavity, CrabCavity, ThinRFCavity, ThinAcceleratingCavity; `0.0` for the zero-length kinds (thin kicks, marker, linear
  maps, boosts, lumped radiation, strong beams, phase-space reset, patch); containers through their contents
  (CompositeLine sum / nothing if any member nothing; MisalignedElement, RefTilted -> inner; TurnModulated -> base);
  generic `nothing` (a type outside Octopus). `_runtime_arc_step(op)` = the length or NaN. Aperture's method in
  `src/elements/aperture.jl` (included after Elements.jl).
- `src/tasks/Tasks.jl`, the one arc walker `_collect_spec_s!`: its `AbstractTrackOp` arm is now `_runtime_arc_walk!`, the
  single runtime arc step every walk takes (aperture positions, survey, reference chain, probes, weak-strong channels,
  strong-strong markers -- the latter through `_strong_strong_advance_arc!`, unchanged); it descends a `CompositeLine` op by
  op (positions bitwise the spec line's) and a wrapper's inner for a strong beam (each compiled strong beam collected at its
  own position, not the container's centre). New `_unknown_arc_objects` (the same walker under the `:__unknown_arc__` tag)
  and `_refuse_unknown_arc` (the by-name refusal). Refusals: `_bind_survey` (any surveyed cavity whose `ds_turn` is NaN),
  `_check_recording_aperture_arcs` at the top of `_bind_line_entries` (record with per-particle slots = artifact present,
  no PhaseSpaceReset); both task kinds compile through `_bind_line_entries`, so StrongStrongTask is covered. Refused at the
  compile in `_runtime_entries`, before `prepare_run_artifact!`: the artifact file is not created (tested).
- `src/elements/beam_line.jl` `_placement_length`: a runtime object (bare, or placed through a line's `LineEntry`) answers
  `_runtime_arc_step`, so `s_positions`/`total_length` agree with the walk (neighbour found while re-walking: on 362b5f2
  `BeamLine("R", compile_runtime(Drift 2), Drift 1, cav)` gave the cavity ds_turn 1.0 for 3.0 and s_positions [0,0,1]).
- `src/tasks/RunArtifact.jl` `_ra_commit_probe!`: a probe bound with no placement (task hook) deletes `s` and `path`
  (the row's last clause: a probe line-placed in one window and continued as a task hook kept the earlier ones).
- Docstrings: `_aperture_s_positions`, `_bind_survey`, `_weak_strong_channels`, `_line_probe_placements`, `_ra_commit_probe!`.

The refusal message (built and run as printed in the tests):
  "the runtime object _APNoLengthOp at s = 1.0 m defines no arc length (no `Octopus._runtime_arc_length` method for
  _APNoLengthOp), and the ThinRFCavitySpec "CAV" reads an arc position it makes unknown: its `ds_turn` (...) would be
  wrong. Hand the task the element as its spec (compile_runtime compiles it the same), or declare the type's length in
  metres, `Octopus._runtime_arc_length(op::_APNoLengthOp) = <metres>`."
Every Octopus runtime type answers a number, so the refusal is reachable only with a runtime type defined outside Octopus
(the tests use one, `Main._APNoLengthOp`). The stamped walks do not refuse: they stamp no `s` (tested, both task kinds).

What moves: only positions after a runtime object of known length (aperture_s, a cavity's ds_turn/kick, probe s, channel
s, strong-strong s_beam1/2, s_positions/total_length of a line holding one). Measured correction on the probe fixture
(10 GeV proton, 12 MV, 400.8 MHz, z=pz=1e-3, compiled 2 m drift + cavity + 3 m drift): ds_turn 3.0 -> 5.0; after one
turn dz +1.758e-5, dpz +1.796e-7 (now bitwise the spec line's). A spec-only line never reaches the changed arm.

Item 1 red/green evidence:
- red (362b5f2 export /tmp/claude-octopus-s9c/AP/base with the new tests appended): log
  /tmp/claude-octopus-s9c/AP/item1_elements_red_362b5f2.log -- tripwire testset `UndefVarError: _runtime_arc_length`;
  survey testset `ds_rt == 5.0` Evaluated `3.0 == 5.0`, `x_rt === x_spec` (z 0.0010530 vs 0.0010884 after 2 turns), the
  kept-whole case `2.0 == 5.0`, strong-strong `3.0 == 5.0`, no refusal (`nothing isa ArgumentError`).
  /tmp/claude-octopus-s9c/AP/item1_artifact_red_362b5f2.log -- (d'') channel/probe `nothing == 4.5`, `nothing == 0.0`,
  `nothing == 1.5`, ss probe `nothing == 2.0`, `_aperture_s_positions ... == [2.0]` Evaluated `[0.0] == [2.0]`,
  /losses aperture_s `[0.0] == [2.0]` (both task kinds), recording-aperture refusal absent, hook continuation
  `(read(...).s === nothing` Evaluated `1.0 === nothing`. (31/39 and 5/15 passing there.)
- green (this tree): /tmp/claude-octopus-s9c/AP/item1_green_all.log -- 39/39, 15/15, 57/57, 16/16 (before the
  s_positions/BeamLine additions; rerun below).
- tripwire synthetic omission: preload `Base.delete_method(which(Octopus._runtime_arc_length, Tuple{Octopus.Aperture}))`,
  log /tmp/claude-octopus-s9c/AP/item1_tripwire_synthetic_red.log: `isempty(unanswered)` Evaluated
  `isempty(["Aperture"])`, and the spec agreement `nothing === 0.0`.
- the spec/runtime agreement holds bitwise (`===`) for every runtime example row of every registered kind (41 rows), the
  Float32 drift/quadrupole/solenoid, MisalignedElement, RefTilted, TurnModulated (noisy cavity with L=0.4), and a
  misaligned kept-whole line (`=== _placement_length(line) == total_length(line)`); the walk's positions after the
  compiled forms equal the spec line's.

Neighbours re-walked (item 1): both task kinds (one bind, `_bind_line_entries`); the stamped walks (probes, weak-strong
channels incl. a strong beam inside a compiled kept-whole line, now at its own position; strong-strong markers through
`_strong_strong_advance_arc!`, unchanged code); `_placement_length` (s_positions, total_length) fixed; reference chain
and ramp walks (positions only in messages; their cavity consumers are refused earlier by the survey); the floor-plan
`survey` -- NOT changed: it drops a runtime object entirely (`survey((compile_runtime(Drift 2), Drift 1))` gives one frame
at s = 1.0 on 362b5f2 and on this tree); a geometry of a compiled object (a compiled sbend's curvature) is outside this
item -> proposed todo row. The strong-strong docstrings in src/tasks/strongstrong/interface.jl (unit SM's file) still say
"NaN for a marker behind a runtime object, whose length no accessor gives" (`_strong_strong_collision_arcs`, about line 855)
and the comment above `_strong_strong_channel_attrs`'s return (about line 901): proposed wording for the coordinator:
"NaN for a marker behind a runtime object with no length (`_runtime_arc_length`; plan step 9 part (c): a runtime object of
known length advances the walk by it)".

## Item 2: the draw preflight -- DONE

Change:
- `src/elements/radiation.jl`: `_lumped_rad_draws(elem)` (method draws: Radiation6DMap, Diffusion6DMap; and
  `is_excitation`) -- the ONE rule: the four kernel branches that drew or refused a contextless draw now read it (same
  condition per method, so the kernels' arithmetic is unchanged), and `_counter_draw_type(::LumpedRad, B) = draws ? B : nothing`.
- `src/elements/turn_modulated.jl`: `_turn_rule_draws` per scalar rule (WhiteNoise, PinkNoise true; TurnTable,
  SpectralNoise, nothing false; no generic fallback), `_counter_draw_type(::TurnModulated, B)` over `_slot_rules` (the
  one slot walk) in the element's type, and the label naming the slot (`strength_noise (WhiteNoise)`).
- `src/track/phase6d_track.jl`: generic `_counter_draw_type(op, B) = nothing`, `_first_undrawable` (descends
  MisalignedElement, RefTilted, CompositeLine, tuples), `_refuse_undrawable_counter_draws(elems, B, route)` (returns at
  once when B is in `_COUNTER_RNG_FLOAT_TYPES` -- no walk, no allocation on the normal path), called by the public
  `track!` and the CPU and CUDA positional ctx routes.
- `src/tasks/Tasks.jl` `_checked_beam_eltype` (TrackingTask, every execute! cached or not and every recompile) and
  `src/tasks/strongstrong/interface.jl` `_check_strong_strong_beam_eltype` (per line, its message prefixed with the beam):
  both run at compile, before the artifact prepare, any action and any turn. This is earlier than `_tracking_turn_plan!`
  (which the brief named): the plan build is after the window's artifact commit; the compile-time check covers the plan
  builds too (a new plan follows a recompile, which re-runs the check).
- `src/math/counter_rng.jl`: the in-draw refusal stays as the backstop of a direct draw; its message drops the
  "a line tracked element by element ... has been moved" clause and its docstring says the preflight comes first.

Item 2 red/green evidence:
- re-measured on 362b5f2: the plan-step-9 pins themselves documented it (beam_core.jl: the long line and the
  hook-cut line moved, one action run); confirmed by running the flipped testset there.
- red (362b5f2 export): /tmp/claude-octopus-s9c/AP/item2_red_362b5f2.log -- long bare `track!` `unchanged(rep, saved)`
  false, long task `calls[] == 0` Evaluated `1 == 0` and the beam moved, the hook-cut line moved, the strong-strong
  twin `unchanged(b1.rep, s1) && unchanged(b2.rep, s2)` false (beam moved before line 2's draw refused), and
  `_lumped_rad_draws`/`_first_undrawable` undefined (no property). 223/237 and 0/1 there.
- green: /tmp/claude-octopus-s9c/AP/item2_green1.log (237/237, the flipped testset) and item2_green3.log (96/96, the
  tripwire).
- tripwire: behaviour against property, for every registered kind's runtime example (41 rows) tracked in BigFloat
  through `fusedTrack(ctx, op, ...)`, an exciting LumpedRad under each of the three methods, every concrete turn-rule
  type realised by `_turn_offset(r, ctx, 1, BigFloat)` (the instance table held equal to
  `_concrete_octopus_subtypes(AbstractTurnRule)`), and modulated cavities (white, pink, none, misaligned) through
  `update_line`. Synthetic omissions: (a) `Base.delete_method` of `_counter_draw_type(::LumpedRad, ::Type)`:
  /tmp/claude-octopus-s9c/AP/item2_tripwire_synthetic_red.log, `derived == counter_refusal(...)` Evaluated
  `false == true` (Radiation6DMap, Diffusion6DMap); (b) an extra rule type `Octopus._APSyntheticRule`:
  /tmp/claude-octopus-s9c/AP/item2_tripwire_synthetic_rule_red.log, the set comparison red.
- the damping-only BigFloat radiation element (kind metadata `rng_consumer` set) tracks a BigFloat beam on a long line:
  not refused (tested).

GPU and backend checks (items 1, 2), under the GPU lock:
- probe /tmp/claude-octopus-s9c/AP/probes/gpu_checks.jl on 362b5f2 (log gpu_checks_362b5f2.log) and this tree
  (gpu_checks_fix.log): a spec-only line (drift, quads, thin RF cavity, aperture; 512 particles, 20 turns) digest CPU
  7a5c3b6921be8b67 and CUDA e2c33c0e316a138a on BOTH trees (bitwise unchanged on each backend); the same line with
  its first drift compiled: != on 362b5f2 (291644ec../809fba19..), == the spec line on this tree, CPU and CUDA.
- the device route of item 2: no drawing element compiles in Float16 (a cavity's frequency overflows Float16;
  `LumpedRadSpec{Float16}` refused at compile, small observation (3)), so a Float16 beam reaches a drawing kernel on
  CUDA only through a mixed-precision bare `track!`: on 362b5f2 a Float16 CuArray beam through a Float64 exciting
  LumpedRad (alone, and after 130 Float16 drifts) died of `InvalidIRError` at device compile (the KernelException
  route is not reachable on this host); on this tree both are refused by name by the preflight, beam unchanged. A
  Float64 noisy cavity on a Float16 CuArray beam still fails `InvalidIRError` (it draws in Float64, so the preflight
  does not refuse it: the one-precision rule's gap in bare `track!`, small observation (4), unchanged).
- `validation/tracking_backend_consistency.jl` at its default with OCTOPUS_REQUIRE_GPU_CONTRACT=1: exit 0, "173 in
  Float64 and 171 in Float32 instances within their declared classes on CPU/CPU and CPU/GPU"; log
  /tmp/claude-octopus-s9c/AP/tracking_backend_consistency.log.
- `validate_element_metadata()`: passed, 666 defaults, 37 runtime variants.

## Item 3: the process artifact_observers.jl leaves in the gate's process group -- DONE

Identification (for certain): a monitor (/tmp/claude-octopus-s9c/AP/item3/monitor.sh, `ps` of the worker's process group
every 20 ms) latched onto a concurrent unit's (BR's) parallel-gate worker of artifact_observers.jl, on a tree with
362b5f2's release code; log /tmp/claude-octopus-s9c/AP/item3/monitor_fix1.log. Last snapshot with the worker, and
for > 2 s after it exited:
    3525723  ppid 1  pgid <worker's>  S  56 s  sleep 60
an orphaned `sleep 60` -- the lock watcher's sleep (60 s = the default heartbeat period), whose `sh` had died 56 s
earlier. Cause: the watcher's trap `test -n "$sp" && kill "$sp"; exit 0`; a shell runs a pending trap between two
commands, so a SIGTERM arriving during the fork of `sleep "$period" &` ran the trap before `sp=$!`: `sp` empty, the
shell exited, the `sleep` orphaned for a whole period. A short `execute!` releases its lock (SIGTERM) within
milliseconds of starting the watcher, i.e. during its first iteration: the race is common. Reproduced on 362b5f2's
script: /tmp/claude-octopus-s9c/AP/probes/watcher_race.jl (start the script, SIGTERM after a random 0-20 ms, wait):
14 orphaned `sleep 37` in 300 trials (log watcher_race_362b5f2.log). A second defect found while fixing: a TERM sent to
the `sleep` landing in the forked child before it execs `sleep` meets the inherited trap and is lost (a first fix
using `kill "$sp"` hung stopped watchers for their whole 37 s period). Not the hypothesis of the brief (the watcher
still in its trap at exit), though that window existed too (the release never waited for the watcher).

Change (src/tasks/RunArtifact.jl):
- `_RA_HEARTBEAT_SCRIPT`: the trap only sets `stop=1` and SIGKILLs a known `sleep`; the loop SIGKILLs the `sleep` it
  just started when the stop came between the fork and `sp=$!`, waits for it (twice: a trapped signal interrupts
  `wait`), and ends on `stop`. POSIX sh only (CI's dash).
- `_ra_stop_watcher(proc; limit=10)`: the release (`_ra_remove_lock`) sends SIGTERM and waits, bounded (sleep(0.002)
  steps, which yield to libuv, the reaper; the uv_unref of 547371f kept), until the watcher has exited and been reaped;
  SIGKILL + 1 s after the limit, then a warning naming the pid.
- the exit hook (`_ra_cancel_held`): after `_ra_signal_own_child` (now returns whether it signalled),
  `_ra_await_child_exit(pid; limit=2)` polls `/proc` with a blocking sleep (the hook asks nothing of libuv) until the
  watcher is a zombie or gone.

Red/green: testset "A run artifact's release stops its lock's heartbeat watcher and waits for it: ..."
(artifact_observers.jl, last): red on 362b5f2 (/tmp/claude-octopus-s9c/AP/item3_red_362b5f2.log, 15/24): right after
`finalize_run_artifact!` `!(process_running(w))` and `!(isdir("/proc/$wpid"))` false (3 rounds); 200 random-time stops
`isempty(left)` Evaluated `isempty(["3590649 3590169 sleep 37", ... 5 entries])`; after the exit hook the watcher still
running. Green: item3_green2.log, 24/24. Race probe on this tree: 0 orphans in 600 trials, no hang (watcher_race_fix.log).

## Proposed "as landed" text for the batch record / design notes

- Arc positions (owner's answer 3): "A compiled runtime object advances every arc walk by its design length,
  `_runtime_arc_length` (src/elements/runtime_arc_length.jl), derived from the object (its `L` for the kinds that
  keep one, zero for the thin kinds, containers through their contents) and equal, bitwise, to the spec walk's
  number for every registered kind; only a runtime type defined outside Octopus has none. A ThinRFCavitySpec or a
  recording aperture behind such an object is refused by name at the compile; the stamped walks (probes, channels,
  collision markers) stamp no `s` there. Measured: a compiled 2 m drift ahead of a cavity had given it ds_turn 3.0
  for 5.0 (dz -1.758e-5, dpz -1.796e-7 after one turn on the 10 GeV fixture); now bitwise the spec line, CPU and
  CUDA; a spec-only line bitwise unchanged on both backends."
- Draw preflight (owner's answer 4): "A line holding an element that draws from the counter RNG in a type it cannot
  draw (`_counter_draw_type`, derived: an exciting LumpedRad under Radiation6DMap or Diffusion6DMap, a white- or
  pink-noise rule) on a BigFloat or Float16 beam is refused by name by `track!` and by both task kinds' compile-time
  beam check, before the artifact is prepared, an action runs or an element tracks; the in-draw refusal stays as the
  backstop of a direct draw. On CUDA no drawing element compiles in Float16, so the device route is a
  mixed-precision bare `track!`, refused by the preflight before its device compile (on 362b5f2: InvalidIRError)."
- Leftover process (small observations (7)): "The gate's 'left processes' line for artifact_observers.jl was an
  orphaned `sleep 60`: the watcher's trap ran between the fork of its `sleep` and `sp=$!` (14 in 300 random stops on
  362b5f2). The script now marks the stop and SIGKILLs and reaps its `sleep`; the release waits for the watcher to be
  reaped, the exit hook until it has exited."

## todo.md rows closed / proposed

Closes: "Arc positions after a compiled runtime object: the aperture and the RF cavity survey" (including its probe
task-hook clause); "A refused draw of a beam type the counter RNG cannot draw comes after the first elements moved
the beam"; item (7) of "Small observations of plan step 9". Item (2) of that row (the bounded Beam's Float32/Float64
requirement a second copy of `_COUNTER_RNG_FLOAT_TYPES`) is untouched.
Proposed new rows:
- "The floor plan (`survey`) drops a compiled runtime object": `survey((compile_runtime(DriftSpec(L=2)), DriftSpec(L=1)))`
  gives one frame at s = 1.0 (362b5f2 and this tree); a runtime object's geometry (a compiled bend's curvature) is
  not derivable from `_runtime_arc_length` alone. Decide: refuse a runtime object in `survey`, or a derived frame step.
- "A runtime type defined outside Octopus declares its length through an internal name": the refusal's remedy is
  `Octopus._runtime_arc_length(op::MyOp) = <metres>`; whether that becomes a public extension point (owner question).

## Lessons for experiences.md (proposed)

- "A shell runs a pending trap between two commands": a watcher that records its background child's pid in a second
  command (`sleep & ` then `sp=$!`) loses the child to a signal landing in between, and a TERM sent to a just-forked
  child can land before its exec, in the inherited trap, and be lost. How to apply: a script's trap only marks the
  stop; the loop kills (SIGKILL) and reaps what it started after checking the mark; a release waits, bounded, for the
  helper to be reaped. Found by listing the worker's process group at its exit (20 ms `ps` snapshots), not by reading
  the code: the brief's hypothesis (the watcher still in its trap) was a real window but not the leftover.
- "A derived property is checked against behaviour, not against itself": the draw property's tripwire tracks every
  registered kind's example in BigFloat and calls it drawing when the counter RNG's own refusal fires; the registry's
  radiation examples draw nothing (no emittance), so the anti-vacuity rows had to be built by hand.

## Checks run (this tree)

- extracted, CPU: "Every runtime type answers its arc length, ..." 57/57 (+3 after the s_positions additions,
  rerun inside only=elements_tracking); "The cavity survey after a compiled runtime object: ..." 16/16 (+1); "Luminosity
  channels carry their arc position: ..." 39/39; "A recording aperture after a compiled runtime object writes its
  spec-line aperture_s; ..." 15/15; "The counter RNG refuses by name a type it cannot draw: ..." 237/237; "A drawing
  element on a beam type the counter RNG cannot draw is refused ..." 96/96; "A run artifact's release stops its lock's
  heartbeat watcher ..." 24/24.
- source sweeps extracted on the final tree (/tmp/claude-octopus-s9c/AP/sweeps2.log): Core.Box 5/5, detached
  docstrings 11/11, exports documented 1/1, Architecture integrity 49/49.
- GPU: gpu_checks.jl both trees; validation/tracking_backend_consistency.jl (GPU legs required) exit 0.
- validate_element_metadata(): passed. Registry snapshot: `write_registry_snapshot()` diff empty
  (/tmp/claude-octopus-s9c/AP/registry_snapshot.diff, 0 lines). No public option added (no
  validate_configuration_metadata needed; not run).
- only=<file> with CUDA active (artifact_observers, beam_core, elements_tracking): see the section below.

Commit: 352aac7 on worktree-agent-aa18efbdcda0b016b (one commit, base 362b5f2).
Files touched outside the brief's list (small hunks, for the coordinator's merge): src/tasks/strongstrong/interface.jl
(`_check_strong_strong_beam_eltype`, 3 lines: the preflight call; unit SM's file), src/tasks/RunArtifact.jl
(`_ra_commit_probe!` task-hook deletion; lock watcher script, release and exit hook -- the release is in my brief),
src/knowledge/Knowledge.jl (the new-element recipe's `_runtime_arc_length` line, a docstring example),
src/math/counter_rng.jl (docstring and the in-draw message tail), docs/public_api.md (two paragraphs).
- only=artifact_observers, CUDA active (log /tmp/claude-octopus-s9c/AP/only_artifact_observers.log): core.jl ok 352
  passes, artifact_observers.jl ok 37 units 3850 passes, 0 skipped, accounting 10/10; NO "left processes in its process
  group" line (grep count 0) -- the driver's line for this file is gone (the brief's check).
- only=beam_core, CUDA active (log /tmp/claude-octopus-s9c/AP/only_beam_core.log): core.jl ok 352, beam_core.jl ok
  43 units 2611 passes, 0 skipped; accounting green.
- only=elements_tracking, CUDA active (log /tmp/claude-octopus-s9c/AP/only_elements_tracking.log): core.jl ok 352,
  elements_tracking.jl ok 108 units 7897 passes, 0 skipped (39.2 min under contention); accounting green.
All three only= runs on the committed tree 352aac7 (no file changed after the commit; `git status --porcelain` empty,
LocalPreferences.toml untracked and ignored).

## What I did NOT verify
- The full gate, the fast lane, other suite files (strong_strong.jl, mpi.jl, turn_modulation.jl ... hold walkers,
  probes and the lock but were not run by me; the coordinator's gate covers them).
- The watcher script under dash (CI's /bin/sh): only bash's POSIX sh on this host; the script uses POSIX constructs
  only (trap, wait, kill -KILL, test).
- MPI arms of the draw preflight (the check runs per rank on its own beam type, which is the same on every rank) and
  of the arc refusals (a compile-time refusal on every rank alike: the lines are the same objects).
- Timing: the release now waits a few ms for the watcher per execute! with a file artifact (not measured against the
  turn; the per-turn path is unchanged and the preflight returns at once for Float32/Float64 beams, no walk).

## Questions for the owner
1. A runtime type defined outside Octopus has no length; the refusal's second remedy names the internal
   `Octopus._runtime_arc_length(op::MyOp) = <metres>`. Should that become a public, documented extension point
   (e.g. `arc_length(op)`), or should the remedy name only "hand the element as its spec"?
2. The floor-plan `survey` drops a compiled runtime object entirely (proposed todo row above): refuse it by name, or
   give it a straight step of its `_runtime_arc_length` (wrong for a compiled bend)?

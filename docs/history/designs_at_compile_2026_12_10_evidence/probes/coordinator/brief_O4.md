# Unit O4 brief: the drift-kick body's order-4 remainder cured by a full-kick design (plan step 9d)

You are an implementation unit of the Octopus session "plan step 9d" (2026-12-10). Octopus is a Julia accelerator
physics package (repo root of your worktree). Read `AGENTS.md` first (invariants, verification matrix), then this
brief. You work in TWO PHASES; the coordinator resumes you for phase 2 by message. Never push, never touch the main
checkout `/cfs/ad/dxu/Library/Julia/Octopus` (except reading), never run the full gate.

## Setup (do this first)

- Your worktree was created at `origin/main` = `53aa7dc`. Check `git rev-parse HEAD`.
- Run every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-O4`
  (a depot of its own; never plain `julia`).
- Scratch and evidence: `/tmp/claude-octopus-s9d/O4/` (probes in `probes/`, outputs beside them); the coordinator
  commits them as evidence, so every number in your report has a probe and an output file there.
- GPU: shared with unit SD; wrap CUDA timing or register measurements in `flock /tmp/claude-octopus-s9d/gpu.lock`.
  CPU pinning, if you time anything: `numactl --physcpubind=24-31 --membind=0` (SD uses 20-23).

## Background

Plan step 9b (record `docs/history/design_signals_2026_12_10.md`, sections 2.1 and 2.4; evidence
`docs/history/design_signals_2026_12_10_evidence/`: `reports/DK_derivation.md`, `reports/DK_report.md`,
`reports/FXR_report.md`, probes in `probes/DK`, `probes/FXR` (`r12_class.jl` the CPU-CUDA grid, `r12_scan.jl` the
distance from the 256-bit result), `probes/R1`) rewrote the drift-kick body (`BEND === :drift_kick`,
`src/elements/lattice_magnets.jl`: `_dk_design`, `_dk_drift`, `_dk_kick`, `_dk_curved_kick`, the `track_particle`
method for `:drift_kick`; theory `docs/theory/lattice_hamiltonian_and_conventions.md` section 5.4). It carries x and px
as departures `xi`, `u` from the step's design: the on-momentum particle entering the step on the axis with px = 0,
taking ONLY the kicks' constant `-k K0`. At order 2, and at order 4 without a gradient at small turns per step, that
made the body category A (a few ulps of scale from exact). Under the Forest-Ruth integrator (order 4) with a gradient,
the kicks' x-linear terms at the design's stations `X_k` (the gradient's `k1 X_k`, the dipole's `h X_k K0`) stay in the
departure `u`: each of order `|g| |h| hstep^3`, their net over the three substeps thousands of times smaller (5570 at
angle 0.1, k1 1, nst 3), so `u` rounds at their eps: category B, 400 to 5000 ulps of px's scale from exact and CPU
against CUDA (grid of 118 instances, worst 4980.5 / 5411.5 F64 / F32). Today that is fenced as a regime of its own:
`_DK_ORDER4_BOUND = 32768`, `_DK_ORDER4_WHY`, edges `_ROUNDING_EDGE_DK_DESIGN_TERM` 0.25 (survival: beyond it the
point's beam dies), `_ROUNDING_EDGE_DK_STEP_FOCUSING` 1, `_ROUNDING_EDGE_BEND_PASS` 1.2,
`_ROUNDING_EDGE_DK_DIPOLE_TURN` 0.07 (a pure dipole below it keeps the curved body's 128),
`_ROUNDING_EDGE_DK_EXTRA_CONTENT` 0 (skew / sextupole+ content NOT JUDGED); readers `_cross_backend_rounding`,
`_lattice_body_rounding`, `_dk_design_term`, `_dk_step_focusing`, `_dk_kick_extra_content`,
`_dk_kick_design_gradient` and the regime rows in `src/contracts/Contracts.jl` (grep `_DK_ORDER4`, `DK_`). Fix unit
FXR measured that composing those terms IN THE KERNEL only moves the rounding: their net is the integrator's own
quadrature error (no closed form) and in working precision the net itself is 89 to 392 ulps off per step.

**The cure the owner approved (2026-12-10, `docs/HANDOFF.md` section 8, `docs/todo.md` "The designs formed at
compile"):** the design formed at compile, in extended precision, and stored; the departure's kick a divided
difference. Concretely: the design becomes the integrator's OWN trajectory of the on-axis, on-momentum particle
through one body step with the FULL kick (`sin(theta') = sin(theta) - k F(X_k, 0)`, `F` the kick's full x-force at the
station, dipole + `h X K0` + gradient + whatever normal content the kick has; the curved-potential kick likewise),
formed at compile in BigFloat (it may literally run the step's maps on the design particle, or analytically), giving
the stations `(sin theta_k, cos theta_k, X_k, 1 + h X_k)` and `(P_end, X_end)` rounded once to `T`. The departure's
kick is then `u -= k (F(X_k + xi, y) - F(X_k, 0))` formed WITHOUT cancellation: `xi` factored out of the x-part
(a divided difference of the polynomial: `(X+xi)^n - X^n = xi * sum ...`, the `g = 1 + h x` product split as
`(1 + h X)(R(X+xi) - R(X)) + h xi R(X+xi)`), the y-dependent part (zero on the design) separately; `py`'s kick the same
way if it has a design part (normal content has none at y = 0). Then no design-sized term ever enters `u`.

Unit SD (in parallel) moves the CURRENT designs to compile and stores them: `LatticeMagnet` gains a last type
parameter `DES` and last field `design::DES`; for `BEND === :drift_kick` the field holds exactly what `_dk_design`
returns today, `(stations, P_end, X_end)`, formed by one compile-side function in BigFloat for Float32/Float64 (in `T`
itself for duals, complex steps and BigFloat), and the kernel reads `elem.design`. Your phase 2 changes the CONTENT of
that slot (the full-kick design) and the departure's kicks, on top of SD's commit.

## Phase 1 (now, on 53aa7dc; no `src/` commit needed): derive, prototype, measure on the CPU

1. Write the derivation (`/tmp/claude-octopus-s9d/O4/derivation.md`): the full-kick design at orders 2 and 4 (do you
   apply it at order 2 too? measure: order 2 is A today; one code path for both orders is preferable if order 2 does
   not get worse), the divided-difference kicks for `_dk_kick` (normal multipoles; skew too if it falls out) and
   `_dk_curved_kick` (the curved potential), what `P_end`, `X_end` and the stations become, and that the map is the
   old one in exact arithmetic (only the rounding changes).
2. Prototype it in a probe script: the new body as plain Julia functions taking the compiled `LatticeMagnet` and a
   design computed in BigFloat outside the kernel (CPU only; the probe may also `@eval`-redefine Octopus methods,
   `docs/experiences.md` / memory "GPU kernel probe techniques"). Check the new map equals the old one in 256 bits
   (to the floor of the Float64-grade series, `docs/experiences.md` "A 256-bit reference is as exact as the series
   inside the kernel") on instances you did not choose to fit: L < 0, both orders, the window edges of `_dk_route`
   (|h - K0| = |h|/2), K0 = h, a curved quadrupole, a curved multipole through the curved potential, k2 content.
3. Measure each backend-free distance from the 256-bit result (ulps of each coordinate's scale, Float64 and Float32,
   3 turns, the class point's beam; adapt `probes/FXR/r12_scan.jl`) on FXR's grid (`probes/FXR/r12_class.jl`'s
   `grid` set, q <= 0.25 and |g| hstep^2 <= 1) and on the regime table's drift-kick rows, old body against new.
   Survival first (`docs/experiences.md`, "A regime's bound is read from a grid of the regime, below the first dead
   instance"). Report whether the remainder is gone (category A: within 64 max(envX, 1) of exact) and what is left.
4. Report phase 1 in `/tmp/claude-octopus-s9d/O4/report_phase1.md` and end your turn with a 10-line summary. If the
   approach fails (the remainder stays), say why with numbers; do not start phase 2.

## Phase 2 (when the coordinator sends SD's integrated commit): implement in `src/`

On the coordinator's base (`git checkout -B <your branch> <sha>`; check `git rev-parse HEAD`): the full-kick design in
the compile-side formation function SD created (extended precision for Float32/Float64, `T` itself otherwise; compile
decisions on `_primal`), the divided-difference kicks in the `:drift_kick` kernel, then the regime:
- measure CPU against CUDA on the grid and the rows (adapt `r12_class.jl`; the CUDA arm through the real `track!`),
  both precisions, at 400, 1024, 2000 and 10000 particles;
- if every surviving instance is within the curved body's class (128), retire `_DK_ORDER4_BOUND` /
  `_DK_ORDER4_BOUND_FLOAT32` / `_DK_ORDER4_WHY` and the dipole-turn edge into the curved body's class; keep the
  survival edge (`_ROUNDING_EDGE_DK_DESIGN_TERM`, the coordinator adds a compile-time warning on it) and the
  step-focusing edge; widen `_ROUNDING_EDGE_DK_EXTRA_CONTENT` only where you measured content (k2, skew) on a grid with
  survival checked; never loosen a bound; every reader of the constants you change found by grep (`src/`, `test/`,
  `validation/`), the regime rows in `src/contracts/Contracts.jl` updated, the suite's testset that "holds the
  remainder at its measured size" turned into one that holds it near exact (red on the base);
- the registers of the fused drift-kick kernel (`ptxas -v`, DBA ring F32/F64, adapt `probes/R1/regs.jl`) must not
  grow against SD's commit; report them;
- tests: the full-kick design equals its 256-bit value rounded once; the new body near the 256-bit result at order 4
  with a gradient (red on the base); a parameter derivative through it (central difference and complex step);
  the existing DK/FXR testsets green or deliberately updated, each update named;
- docs: theory note section 5.4 ("as landed"), the comments above the `:drift_kick` kernel, `_DK_ORDER4_WHY` or its
  replacement.
Checks: `only=elements_tracking`, `only=core`, `only=contracts_metadata` green (say which CUDA testsets ran);
`validation/tracking_backend_consistency.jl` CPU and CUDA green; `validation/lattice_magnet_fingerprint.jl run` on SD's
commit and yours and `compare` (only drift-kick cases may move; list each with ulps of scale; do NOT re-record the
table). Commit on your branch (`type(scope): lower-case summary`, a body with what, why, checks), write
`/tmp/claude-octopus-s9d/O4/report.md` (sha, files, tables, tests and whether each was red on the base, what you could
not verify) and end with the sha, the report path and a 10-line summary.

## Lessons that apply (`docs/experiences.md`, read each section named)

"A cancellation between two maps is cured by a design they share, not by reordering their sums" (and its "say which
part of the field the design carries"); "A 256-bit reference is as exact as the series inside the kernel"; "A kernel
identity derived for a forward step is probed at a backward one"; "A triage judges only the instances it runs";
"A regime's bound is read from a grid of the regime, below the first dead instance"; "A comparison between backends is
blind to an error they share"; "An envelope taken in the kernel's own precision measures the kernel too"; "Small lessons
of plan step 9b" (naming a condition moves device rounding; a reused product spelled `_mul_rn`; never a `pgrep -f`
wait loop); "A compile decision read in a dual type reads the partials at a tie".

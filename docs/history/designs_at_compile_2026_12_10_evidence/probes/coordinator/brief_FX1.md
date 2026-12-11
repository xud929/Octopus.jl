# Fix unit FX1 brief: the drift-kick body's rounding regimes at order 2 and the survival edges (plan step 9d)

You are a fix unit of the Octopus session "plan step 9d" (2026-12-10). Read `AGENTS.md` first, then this brief. You
edit runtime, tests and docs inside the scope below, run focused checks, and COMMIT on your worktree's branch. Never
push, never touch the main checkout `/cfs/ad/dxu/Library/Julia/Octopus` (except reading), never run the full gate.

## Setup

- Your worktree was created at `origin/main` (53aa7dc). Move it: `git checkout -B fx1 2f4c92c` (a local commit of the
  same repository) and check `git rev-parse HEAD` = `2f4c92c...`.
- Julia only through `/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-FX1` (a depot of its own).
  ForwardDiff for probes: `JULIA_LOAD_PATH` with `/tmp/claude-octopus-s9d/SD/fdenv` (see
  `/tmp/claude-octopus-s9d/R2/probes/env.sh`).
- Scratch and evidence: `/tmp/claude-octopus-s9d/FX1/`. CUDA measurements under `flock /tmp/claude-octopus-s9d/gpu.lock`
  (another fix unit, FX2, shares the GPU; hold the lock per measurement batch, not for hours). CPU pinned
  `numactl --physcpubind=24-31 --membind=0`.
- If your Write tool refuses a report file, put the full report in your final message.

## Context

Plan step 9d (records `docs/history/design_signals_2026_12_10.md` for plan step 9b; this batch's reports
`/tmp/claude-octopus-s9d/SD/report.md`, `/tmp/claude-octopus-s9d/O4/report.md`) rewrote the drift-kick body
(`BEND === :drift_kick`, `src/elements/lattice_magnets.jl`): a full-kick design formed at compile in 256 bits, kicks as
divided differences, z as a departure, ONE code path for integrator orders 2 and 4. The order-4 regime (fix unit FXR's
of plan step 9b) was re-bounded: `_DK_ORDER4_BOUND` 8192 / `_DK_ORDER4_BOUND_FLOAT32` 4096, edges
`_ROUNDING_EDGE_DK_DESIGN_TERM` 0.25, `_ROUNDING_EDGE_DK_STEP_FOCUSING` 1, `_ROUNDING_EDGE_BEND_PASS` 1.2,
`_ROUNDING_EDGE_DK_DIPOLE_TURN` 0.07, `_ROUNDING_EDGE_DK_EXTRA_CONTENT` 0; a dead full-kick design compiles to the plain
body, UNMEASURED (`_dk_design_dies`). Readers: `_cross_backend_rounding`, `_lattice_body_rounding`, the regime rows in
`src/contracts/Contracts.jl` (`_cross_backend_regime_instances`), the suite's class testsets in
`test/suite/elements_tracking.jl`, `validation/tracking_backend_consistency.jl`, `validation/rounding_triage.jl`.
Policy: `docs/design/rounding_policy.md` (a class bounds a DIFFERENCE; a regime's bound is read from a grid of the
regime, below the first dead instance; never loosen a declared bound without a measured grid).

Review pass 2 (`/tmp/claude-octopus-s9d/R2/leads.md`; probes `/tmp/claude-octopus-s9d/R2/probes/`, outputs `out/`):
- **R2-1 (Major, pre-existing since plan step 9b):** at integrator order 2 (the default) the drift-kick body with a
  normal gradient keeps the curved body's measured class of 128, and CPU against CUDA violates it on living beams:
  11 of 84 living instance-precisions of an order-2 grid (`probes/classcc_o2grid.jl`): a0.1 nst1 k1 3: x 1536 / 1280;
  a0.3 nst6 k1 1: px 680 / 944; a1.2 nst6 k1 3: x 848; a0.3 nst3 k1 1: px 512 / 544; ... Each backend is as far from
  its 256-bit result (category B; `probes/o2viol.jl`), the `:exact` twin 37 to 70; the same on 53aa7dc and 6922bcf
  (10 violations each). O4's floor probe reads 263 / 302 on an order-2 twin: no state-in-T kernel reaches 128 there.
- **R2-4 (Minor):** inside every edge of the order-4 regime the class point's beam can die within the class's 3 turns
  while the class reads measured (K0 != h inside the route window; g = 0 at 1.0 to 1.2 rad in one step; a point just
  inside the q edge at 0.6 rad per step): 50 of 1170 grid magnets on this tree (`probes/classcc.jl`,
  `probes/deadmeasured.jl`, `probes/routechange.jl`, `probes/dies.jl`); at order 2, 190 magnets keep a measured class
  while their beam dies.
- **R2-9 (Info):** the regime text says "118 instances inside the range", but its 4 k2 instances are outside it
  (UNMEASURED); a point between them (k1 1, k2 -10) reads 137 in Float32 CPU against CUDA.

## Do

1. **Order 2:** measure CPU against CUDA (the official readers: `_tracked_rounding_class`, `_cross_backend_agreement`,
   `_cross_backend_violations`, as R2's probes do; the contract's beam; 3 turns; 400 / 1024 / 2000 / 10000 particles;
   Float64 and Float32) on a grid of the order-2 drift-kick body with a normal gradient (angle per pass, nst, k1, and
   K0 inside the route window), SURVIVAL FIRST. Give order 2 a measured regime of its own (a bound 4x the worst,
   rounded up to a power of two, never above the order-4 regime's), with edges below the first dead instance; or, where
   no grid can be measured, UNMEASURED. Decide which of the order-4 edges apply at order 2 (the design term, the step
   focusing, the turn per pass; a dipole-alone lower edge if the pure dipole stays within 128) from the measurement.
2. **Survival edges (R2-4), both orders:** add or tighten edges so that no measured class covers an instance whose
   class-point beam dies within the class's turns: the turn per body step (`|h| x _max_body_step`), `K0 / h` inside the
   window, whatever the dead instances share (R2's lists). Rows on both sides of each new edge in
   `_cross_backend_regime_instances`. A regime-table row whose beam dies cannot stand (it fails the element contract
   even CPU against CPU): keep such instances in a testset by name.
3. **R2-9:** the text and the rows say what was measured (k2 content: inside or outside, with its measurement).
4. Every reader of a constant you add or change found by grep (`src/`, `test/`, `validation/`); the suite's class
   testsets updated deliberately, each change named; a test (red on 2f4c92c) holding an order-2 gradient instance that
   violates 128 today inside its new regime, and one holding a dead instance outside every measured class.
5. Docs: `_DK_ORDER4_WHY` (or a sibling `_DK_ORDER2_WHY`), the comment block of the regime edges, the theory note's
   regime paragraph (`docs/theory/lattice_hamiltonian_and_conventions.md` section 5.4), and one paragraph for the
   batch record in your report. Do not edit `docs/design/rounding_policy.md`, `docs/todo.md` or `docs/history/` (the
   coordinator's).

**Not yours:** the kernels (never change one), the design formation and the route (`_dk_route`,
`_dk_design_exists`, `_formed_design`: fix unit FX2's), the large-step warning (the coordinator's).

## Checks before you report

`only=elements_tracking,core,contracts_metadata` green (CUDA active; say which CUDA testsets ran);
`validation/tracking_backend_consistency.jl` CPU and CUDA green (`OCTOPUS_REQUIRE_GPU_CONTRACT=1
OCTOPUS_CONTRACT_N=gate`). Commit on your branch (`type(scope): lower-case summary`, body with what, why, checks); end
with the sha, the report (or its location) and a 10-line summary.

## Lessons (`docs/experiences.md`)

"A regime's bound is read from a grid of the regime, below the first dead instance"; "A triage judges only the
instances it runs"; "A comparison between backends is blind to an error they share"; "A bound measured where a
feature is inactive bounds nothing about the feature"; "A threshold rule is tried at the regimes it borders, not only
on the census's rows"; "A stated range is a guard, or nothing checks it".

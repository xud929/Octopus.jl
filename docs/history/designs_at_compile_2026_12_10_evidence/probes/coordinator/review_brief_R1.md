# Review brief, pass 1: plan step 9d, the designs formed at compile (independent neighbour review)

You are an independent reviewer of the Octopus session "plan step 9d" (2026-12-10). READ-ONLY on runtime, test,
validation, profiling, example and ledger files of the main checkout and of your worktree: you write probes and
leads only under `/tmp/claude-octopus-s9d/R1/`. Never commit, push, fix, or run the full gate. Read `AGENTS.md`,
then `docs/comprehensive_audit.md` (the audit protocol; your output is its leads format: severity Major / Minor /
Info, a source anchor `file:line`, a reproduction command and its output, what you found sound).

## Setup

- Your worktree was created at `origin/main` (`53aa7dc`); move it to the tree under review first:
  `git checkout -B review-1 11fcb09` and check `git rev-parse HEAD` is `11fcb09`.
- Julia only through `/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-R1` (a depot of its own).
  A base tree for comparisons: `git worktree add --detach /tmp/claude-octopus-s9d/R1/base 53aa7dc` (remove it at
  the end). GPU shared: CUDA timings and register reads under `flock /tmp/claude-octopus-s9d/gpu.lock`.

## What changed (53aa7dc..11fcb09)

- `62f8510`: the approval (docs only).
- `a6b53a4`: `_warn_dk_large_step` (`src/elements/lattice_magnets.jl`), called from `LatticeMagnet(spec, method)`:
  an order-4 drift-kick body beyond the design-term edge (q = |g| |h| (L/nst)^3 > 0.25) warns at compile, naming
  the smallest nst that brings q inside; its testset in `test/suite/elements_tracking.jl`.
- Unit SD (4fe1b27, integrated from d00ef10): `LatticeMagnet` gains a last type parameter `DES` and field `design::DES` (`Nothing` where
  `BEND === false`); the bends' design quantities (`_lattice_bend`'s per-step design, the drift-kick body's design)
  formed at compile in 256-bit BigFloat for Float32/Float64 and in `T` otherwise, rounded once, read by the kernels;
  `bend = !(b0 == 0)` read on the primal. Its report: `/tmp/claude-octopus-s9d/SD/report.md`.
- NOT YET IN THIS TREE (pass 2 reviews it): unit O4: the drift-kick body's design takes the full kick at its stations (formed by running the step's
  maps in BigFloat), the departure's kicks are divided differences, z is carried as a departure from the design's z
  ("zd"); the order-4 regime's bound re-measured. Its reports: `/tmp/claude-octopus-s9d/O4/report_phase1.md`,
  `/tmp/claude-octopus-s9d/O4/report.md`.
- `11fcb09`: the seam fix (the warning called `_dk_dipole(elem)`, which unit SD replaced by `_dk_dipole(kn, psi)`).

Owner decisions this batch implements: `docs/HANDOFF.md` section 8 (2026-12-10). Records it builds on:
`docs/history/design_signals_2026_12_10.md` (plan step 9b), `docs/design/rounding_policy.md`.

## What to look for (find what the units did not)

1. **The same map.** Every changed body equals the base body in 256-bit arithmetic on instances the units did not
   choose: L < 0 and the Forest-Ruth backward substeps, both orders, every `_dk_route` window edge and tie, the
   quarter-turn and direct branches of `_lattice_bend`, straight-frame magnets with a b0, knob-driven strengths,
   pole faces, misaligned and tilted wrappers, Float32 near underflow, dead and unphysical particles (the loss
   pattern must be identical).
2. **The stored design is the design of the element the kernel tracks**: formed from the stored `T` parameters, every
   route that builds or rebuilds a `LatticeMagnet` (knobs, `with_overrides`, line overrides, the precision
   conversions `_cross_backend_in_precision`, `Adapt` to CUDA, MPI broadcasts, the run artifact's machine snapshot,
   `compile_runtime` caches keyed on what the design reads) carries a consistent design; no stale design anywhere.
3. **Derivatives and other number types**: ForwardDiff duals (first and nested), complex steps, BigFloat: the design
   is formed in `T` and the derivative through every bend route matches a central difference and a complex step;
   every compile decision reads the primal (ties at binary-exact edges).
4. **The rounding classes**: no bound loosened without a measured grid (survival first); every reader of a changed
   constant updated (`src/`, `test/`, `validation/`); the regime rows on both sides of each edge; UNMEASURED where
   not measured. CPU against CUDA at the point on the rows the units did not run.
5. **The cost claim**: registers / stack / spills of the fused kernels and per-turn time, both precisions, both
   backends, against `53aa7dc`, measured yourself on at least one lattice the units did not use; the kernel-parameter
   bytes and the segment plans.
6. **The warning**: fires where the beam is lost and stays silent where it lives; its nst is right (q scales as
   nst^-3); it cannot be silenced by a route the condition misses (a curved multipole, the curved potential, a
   dual, a Float32 element, a MAD-X translation at method 4); no suite noise it should not make.
7. **Neighbours**: every caller of a changed function or arity (`_body_step`, `_lattice_bend`, `_dk_design`,
   `_dk_kick`, `_dk_curved_kick`, `_dk_drift`, `LatticeMagnet{...}` positional matches) across `src/`, `test/`,
   `validation/`, `profiling/`, `examples/`; docstrings and the theory note say what the code does; the registry
   snapshot; the CUDA device-IR rule (every branch reachable from a kernel compiles, messages static).

## This pass's focus (pass 1, tree 11fcb09)

Unit O4 is changing the drift-kick body's design CONTENT in parallel (full kick, z as a departure): for `:drift_kick`
review the storage, formation and transport of the design, not the order-4 regime's numbers. Review `BEND === true`
fully. In particular, unit SD's deviations, each to be judged, not assumed:
- a ForwardDiff dual of Float32/Float64 has its design formed as a Dual of BigFloat (value and partials rounded once):
  is the derivative of the stored design the derivative of the design (nested duals, a dual h with a Float64 L, mixed
  tags)?
- small observation (2) of plan step 9b NOT taken as the todo row proposed: `bend = !(b0 == 0)` kept on the dual
  (measured: via the drift every derivative in b0 at b0 = 0 is zero for the body), and `_bend_departs` reading the
  primal added instead: is the kept rule right everywhere (a dual b0 of value 0 with h = 0 and h != 0, the faces,
  `_bend_strength`, the drift-kick route's `bend === false` precondition, the warning's `BEND !== true`)?
- compile cost x5 to x14 per bend (0.1 to 0.2 ms): which routes recompile per turn or per step (knob scans,
  `with_overrides`, turn-dependent anything, MPI ranks each compiling, the strong-strong loop), and what that costs.
- the ESR as translated is one kept-whole CompositeLine the CUDA segment planner refuses on both trees: pre-existing,
  confirm and size it (a todo row), do not count it against the batch.
- the `_body_step(elem, d, Val(i), ...)` index and the `elem.design[I]` reads: every route at every order and nst, the
  `N == 0 && NC == 0` single step, the misaligned / tilted wrappers, `Adapt` to CUDA, the run artifact.


## Report

Write `/tmp/claude-octopus-s9d/R1/leads.md` (each lead: id R1-n, severity, anchor, the claim, the reproduction
command and its output file, the suggested direction, never a patch) and end with a summary: the leads by severity,
what you found sound (with the probe), what you could not verify.

# Review brief, pass 2: plan step 9d, the designs formed at compile (independent neighbour review)

You are an independent reviewer of the Octopus session "plan step 9d" (2026-12-10). READ-ONLY on runtime, test,
validation, profiling, example and ledger files of the main checkout and of your worktree: you write probes and
leads only under `/tmp/claude-octopus-s9d/R2/`. Never commit, push, fix, or run the full gate. Read `AGENTS.md`,
then `docs/comprehensive_audit.md` (the audit protocol; your output is its leads format: severity Major / Minor /
Info, a source anchor `file:line`, a reproduction command and its output, what you found sound).

## Setup

- Your worktree was created at `origin/main` (`53aa7dc`); move it to the tree under review first:
  `git checkout -B review-2 2f4c92c` and check `git rev-parse HEAD` is `2f4c92c`.
- Julia only through `/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-R2` (a depot of its own).
  A base tree for comparisons: `git worktree add --detach /tmp/claude-octopus-s9d/R2/base 53aa7dc` (remove it at
  the end). GPU shared: CUDA timings and register reads under `flock /tmp/claude-octopus-s9d/gpu.lock`.

## What changed (53aa7dc..2f4c92c)

- `62f8510`: the approval (docs only).
- `a6b53a4`: `_warn_dk_large_step` (`src/elements/lattice_magnets.jl`), called from `LatticeMagnet(spec, method)`:
  an order-4 drift-kick body beyond the design-term edge (q = |g| |h| (L/nst)^3 > 0.25) warns at compile, naming
  the smallest nst that brings q inside; its testset in `test/suite/elements_tracking.jl`.
- Unit SD (4fe1b27, integrated from d00ef10): `LatticeMagnet` gains a last type parameter `DES` and field `design::DES` (`Nothing` where
  `BEND === false`); the bends' design quantities (`_lattice_bend`'s per-step design, the drift-kick body's design)
  formed at compile in 256-bit BigFloat for Float32/Float64 and in `T` otherwise, rounded once, read by the kernels;
  `bend = !(b0 == 0)` read on the primal. Its report: `/tmp/claude-octopus-s9d/SD/report.md`.
- Unit O4 (2f4c92c, integrated from aeb99b9): the drift-kick body's design takes the full kick at its stations (formed by running the step's
  maps in BigFloat), the departure's kicks are divided differences, z is carried as a departure from the design's z
  ("zd"); the order-4 regime's bound re-measured. Its reports: `/tmp/claude-octopus-s9d/O4/report_phase1.md`,
  `/tmp/claude-octopus-s9d/O4/report.md`.
- `11fcb09`: the seam fix (the warning called `_dk_dipole(elem)`, which unit SD replaced by `_dk_dipole(kn, psi)`).
- `6922bcf`: the coordinator's fixes of review pass 1's leads R1-1, R1-2, R1-3 (claims), R1-7 (pass 1's leads:
  `/tmp/claude-octopus-s9d/R1/leads.md`, probes `/tmp/claude-octopus-s9d/R1/probes/`): the warning keys on the kick's
  dipole on any curved order-4 magnet whatever `b0`, its message and docstring claim only what was measured.
- In flight, NOT in this tree: fix unit FX2 (formation cost, R1-5; the bend pins on the compiled route, R1-4). The
  coordinator will send you its commit for an addendum to this pass.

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

## This pass's focus (pass 2, tree 2f4c92c)

Pass 1 reviewed unit SD's storage and the warning (leads in `/tmp/claude-octopus-s9d/R1/leads.md`: do not re-report
them; DO check that 6922bcf fixed R1-1/R1-2/R1-3/R1-7 as stated). This pass's centre is unit O4 (aeb99b9):
- the full-kick design (formed by running the step's maps in BigFloat, the curved potential's table re-formed), the
  divided-difference kicks (the pure-dipole kick's guard; the potential's synthetic division), z as a departure:
  the same map as the plain body in 256 bits on instances O4 did not choose; the loss pattern;
- the dead-design guard (`_dk_design_dies`: a dying full-kick design compiles to the plain body, UNMEASURED class) and
  the route's existence read on the full-kick design: what changed route, at both orders; O4 left order 2's "1.6 / 2.4
  rad in one step keeps the plain body's measured class while its beam dies": size it;
- `_design_wide(Complex{Float32/64}) = Complex{BigFloat}`: what it changes for SD's exact bends under a complex step;
- the regime: `_DK_ORDER4_BOUND` 8192 / 4096 (4x the worst measured), the 0.07 dipole-turn edge kept, the extra-content
  edge 0: measure CPU against CUDA on instances between O4's grid points and at the edges (survival first);
- the cost: the fused drift-kick kernel's registers and per-turn time on a lattice O4 did not use;
- the removed `_dk_kick_angle`, `_dk_design_x`, `_FR_DRIFT_MINUS_KICK` and the changed `_dk_route` / `_dk_design_exists`
  arities: every caller in `src/`, `test/`, `validation/`, `profiling/`, `examples/`, docs.


## Report

Write `/tmp/claude-octopus-s9d/R2/leads.md` (each lead: id R2-n, severity, anchor, the claim, the reproduction
command and its output file, the suggested direction, never a patch) and end with a summary: the leads by severity,
what you found sound (with the probe), what you could not verify.

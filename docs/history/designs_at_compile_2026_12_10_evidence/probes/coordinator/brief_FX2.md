# Fix unit FX2 brief: the design formation's compile cost, and the bend pins on the compiled route (plan step 9d)

You are a fix unit of the Octopus session "plan step 9d" (2026-12-10). Read `AGENTS.md` first, then this brief. You
edit runtime, tests and docs inside the scope below, run focused checks, and COMMIT on your worktree's branch. Never
push, never touch the main checkout `/cfs/ad/dxu/Library/Julia/Octopus` (except reading), never run the full gate.

## Setup

- Your worktree was created at `origin/main` (53aa7dc). Move it: `git checkout -B fx2 2f4c92c` (a local commit of the
  same repository) and check `git rev-parse HEAD` = `2f4c92c...`.
- Julia only through `/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-FX2` (a depot of its own).
- Scratch and evidence: `/tmp/claude-octopus-s9d/FX2/`. CPU timing pinned `numactl --physcpubind=20-23 --membind=0`,
  ABAB, one process per tree; CUDA timing / registers under `flock /tmp/claude-octopus-s9d/gpu.lock`.
- If your Write tool refuses a report file, put the full report in your final message.

## Context

Plan step 9d stores the bends' designs on `LatticeMagnet` (field `design`), formed at compile by `_formed_design(T, f,
args)` in `src/elements/lattice_magnets.jl`: for Float32/Float64 (and their ForwardDiff duals, and complex steps) in
256-bit BigFloat (`_design_wide`, `_design_round`, `_ExactForms`; the dual rules in `ext/OctopusForwardDiffRules.jl`),
rounded once. `_bend_body_design` (exact bends, `BEND === true`, one 16-field step design per body-step length) and
`_dk_body_design` (the drift-kick body: it RUNS the step's drift and kick maps on the design particle in BigFloat,
stations + P_end, X_end, Z_end, re-forming the curved potential's table in that precision). Reports:
`/tmp/claude-octopus-s9d/SD/report.md`, `/tmp/claude-octopus-s9d/O4/report.md`.

Review pass 1 (`/tmp/claude-octopus-s9d/R1/leads.md`, leads R1-5 and R1-4; probes in `/tmp/claude-octopus-s9d/R1/probes/`,
outputs in `out/`) measured, on 11fcb09 (before O4's formation, which runs maps in BigFloat and is likely dearer):
- one task-level recompile of a 192-element combined-function arc with 32 order-4 bends 4.2 -> 10.6 ms (exact),
  allocations 12.9 -> 21.5 MB (`probes/recompile.jl`); the ReferenceRamp recompile route +26..39 -> +56..63 ms per turn
  (`probes/rampcost.jl`, unpinned); a warm line compile x3.0..3.7 (`probes/compilecost.jl`); a parameter derivative
  through one bend in a 4-element cell: gradient 0.117 -> 0.880 ms (x7.5), a nested-dual Hessian 0.171 -> 3.16 ms
  (x18.5): every dual evaluation recompiles with a Dual{BigFloat} design.
- R1-4: the suite's bend accuracy pins (`test/suite/elements_tracking.jl` near the lines the lead names: unit K's bend
  rows and exact design-orbit pin, the F-161 band and its on-axis pin, the WB b0 -> 0 seam, the complex-step
  Jacobian) call `_lattice_bend(h, b0, L, x...)`, which forms the design on the fly in T with the kernel's forms, a path
  no compiled Float32/Float64 bend takes any more; on the compiled route every bound holds and most tighten
  (`probes/pins_compiled.jl` -> `out/pins_compiled.out`).

## Do

1. **Measure first** on 2f4c92c and on 53aa7dc (a detached worktree of each in your scratch, removed at the end):
   R1's three cost probes (pin them; fix their paths), plus one ramp run pinned. Report per-bend formation time by
   body and order.
2. **Reduce the cost without changing any stored Float32/Float64 design** (bitwise: the fingerprint
   `validation/lattice_magnet_fingerprint.jl run` on 2f4c92c and on yours, `compare`: 344 bitwise expected; and the
   design-oracle testset "The bends' design orbits are formed at compile and stored, each number its exact value
   rounded once" unchanged and green). Candidates, measure each:
   - a bounded, thread-safe memo of formed designs keyed on the element type and the EXACT parameter values the
     design reads (`T`, body, order, nst, h, b0 / K0, L, the kick tuples or the potential table, ...): a ring's
     identical bends then form once per compile, and a knob scan or ramp revisiting values reuses them. Bound it (a
     fixed entry count, evicting) and say what a long scan costs in memory (`docs/experiences.md`: "A cache keyed by a
     quantity that changes every turn is a leak with a long fuse", "A growth cache turned on by default moves pins far
     from the cache": grep the suite for allocation pins that compile bends). Only for isbits `T` keys (not BigFloat
     elements, not duals unless keyed exactly);
   - for ForwardDiff duals: the design's VALUE from the primal's (memoized) Float64 formation, so a dual's value stays
     bitwise the Float64 element's (plan step 9b's R1-1 testset requires it), and the PARTIALS from a cheaper
     evaluation (e.g. the kernel's forms in the dual type, or the derivative of the formation at a lower precision),
     with the derivative accuracy measured against a central difference and a complex step on every bend route
     (the existing derivative testsets: "A parameter derivative through a stored design, and through b0 = 0 with both
     signs of the partial", "A parameter derivative passes the drift-kick route on the route its primal takes ...",
     "ForwardDiff differentiates the lattice"; nested duals too);
   - cheaper extended arithmetic where it is provably enough (fewer series terms on convergence, a lower BigFloat
     precision with a stated margin, MPFR closed forms where they do not cancel): only if the stored values stay
     bitwise.
   Target: the recompile, ramp and derivative numbers back near 53aa7dc's (state how near); never a kernel change.
3. **R1-4**: point each named pin at the compiled element (or add the compiled twin beside the on-the-fly one where the
   on-the-fly form is itself under test, e.g. the complex-step Jacobian of the map), with bounds re-derived from the
   compiled route's measurement (tightened, never loosened); and drop the stale `:_dk_kick_angle` from the tripwire's
   name list near line 3269 (O4 removed that function; check the tripwire still names every function that forms a
   design).
4. Tests: a memo hit and miss pinned (two identical bends form once; a changed value forms again; the bound evicts);
   the dual's value bitwise and partials within the measured bounds; red on 2f4c92c where a test can be red.
5. Docs: the theory note's sentence on where and how the design is formed (section 5.2 / 5.4), the docstrings of what
   you change; one paragraph for the batch record in your report.

**Not yours:** the kernels, the rounding classes, the warning, the fingerprint table.

## Checks before you report

`only=elements_tracking,core` green (CUDA active: say which CUDA testsets ran); `only=contracts_metadata` if a
contract reads what you changed; the fingerprint compare (344 bitwise); the cost table before/after (53aa7dc,
2f4c92c, yours). Commit on your branch (`type(scope): lower-case summary`, body with what, why, checks); end with the
sha, the report location (or the report itself) and a 10-line summary.

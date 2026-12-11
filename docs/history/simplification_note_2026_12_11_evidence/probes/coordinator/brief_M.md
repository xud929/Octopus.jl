# Unit M brief: the measurements the simplification note needs (2026-12-11)

You are the measuring unit of the Octopus session that writes the design note of the **rounding policy's
simplification batch** (`docs/todo.md`, row "The rounding policy's simplification batch"; `docs/design/rounding_policy.md`,
sections 6 and 7). Octopus is a Julia accelerator-physics package (the root of your worktree). Read `AGENTS.md`
first (invariants), then this brief. You MEASURE: you write probe scripts and run them; you change nothing under
`src/`, `test/`, `validation/`, `profiling/`, `docs/`, and you do not commit. Another subagent (the note's author)
writes the note from your report; the coordinator commits your probes and outputs as evidence.

## Setup (first)

- Your worktree was created at `origin/main`; check `git rev-parse HEAD` is `634d7d3...` (that is the base).
- Run every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_note_2026_12_11/bin/jl-M`
  (a depot of its own; never plain `julia`). Example: `<wrapper> --project=. --threads=8 <probe.jl>`.
- Scratch: `/tmp/claude-octopus-sn/M/` (probes in `probes/`, outputs in `out/`, one output file per run, the command
  that produced it in its first lines). Write probe files with the Write tool (the worktree guard refuses a Bash
  heredoc whose text contains the letters g-i-t, even inside words such as `digits` or `longitudinal`).
- GPU: an RTX 4500 Ada, shared with nobody else this session for timings; wrap every CUDA TIMING in
  `flock /tmp/claude-octopus-sn/gpu.lock <cmd>`. CPU timing: pin with `numactl --physcpubind=32-39 --membind=0`.
- The instrument exists: `validation/rounding_triage.jl` (read its header, lines 1 to 200: the tests T1 to T4, the
  envelopes envT / envX, the categories, `OCTOPUS_TRIAGE_ONLY`, `_MODE`, `_N`, `_OUT`, `_RECLASSIFY`). Its last full
  run's table and records: `docs/history/rounding_triage_2026_12_08_evidence/` (tree `26f55db`, before plan steps
  9b and 9d rewrote two bodies). Reuse it; a probe may `include` it under `OCTOPUS_TRIAGE_ONLY` or copy its helpers.

## What to measure (in this order; each item's result is a table with its numbers and the probe that made it)

**M1. A 256-bit route for the strong beams** (owner answer (8) of 2026-12-08, in the simplification row: the elliptic
strong beam keeps its two-Faddeeva algorithm class "until the 256-bit route exists, then one algorithm or two is
decided with each algorithm's distance from exact in hand, together with the BBSCL tabulated-Faddeeva row"). Today
`_cross_backend_in_precision(el, BigFloat)` fails for the strong beams because `eigvals(::Symmetric{BigFloat})` and
`erfcx(::Complex{BigFloat})` have no methods (`src/elements/strong_beam.jl`; find the call sites). In a PROBE
(methods defined in the probe file, type piracy allowed there; nothing in `src/`):
- an exact eigen route for the covariance the strong beam diagonalizes (find its dimension; a closed form for 2x2,
  or `GenericLinearAlgebra` only if it is already in the environment: check `Project.toml`/`Manifest.toml`, add
  nothing),
- a 256-bit Faddeeva `w(z)`: the Taylor series of `docs/history/plan_step9_2026_12_08_evidence/faddeeva_vs_exact.jl`
  (1024-bit, x, y in [0, 14]) is one route; state the domain each formula covers, its convergence check, and its
  cost per call at 256 bits (a continued fraction or Laplace form for large |z| if the series is too slow there),
- then run the triage's measurement on every strong-beam instance (the registered strong-beam kinds' class points,
  the regime rows and backlog rows that hold a strong beam, round and elliptic, near-round included, both
  precisions): each backend's distance from exact (CPU = host `erfcx`, CUDA = device Weideman N = 32), envX, envT,
  CPU-CUDA, and the time of one 256-bit run at the gate's 2000 particles and the suite's 400.
- Answer (8)'s numbers: each algorithm's distance from exact on those instances, and whether the device's Weideman
  form alone or the host's `erfcx` alone (both backends one algorithm) would fit C_A = 64 x max(envX, 1). If the
  BBSCL tabulated Faddeeva (`docs/history/bbscl_comparison_2026_11_22.md`, section 5; the `todo.md` row "Borrow from
  BBSCL") can be emulated in a few lines, measure its distance too; otherwise say so.

**M2. The drawing kinds** (the instances the triage marks "draws": the radiation element's excitation, white-noise
turn-modulation rules, ...; list them all from the triage's records or by running it with `OCTOPUS_TRIAGE_ONLY`).
The counter RNG refuses any type but Float32/Float64 by name (`src/math/counter_rng.jl`, `_refuse_counter_draw_type`;
owner decision of plan step 9). Find and prototype the route the note can propose: the 256-bit run consumes the SAME
draws as the arm (drawn in the arm's type T, then widened exactly), so the distance from exact holds the kernel's
rounding only. Say where the draw enters each kind (file:line) and whether one seam serves every kind. Measure it on
each drawing instance in both precisions (distance from exact, envX).

**M3. The other rows with no route** (the turn-table cavity, the runtime rf rows; the triage's "no ref" list; a
runtime row in Float32 "whose BigFloat build would not carry the Float32 instance's inputs"): list each with the
reason, and whether a route is cheap (a prototype if under an hour; otherwise the reason and an estimate).

**M4. Case L's accumulation per element pass** (owner answer (5) of 2026-12-08: "case L's accumulation (78 / 154 against
66 / 106 at 3 turns, 243 element passes) gets no scaling rule now: this batch's note derives a rule per element pass
from two measured line lengths"). Case L is the BBSCL ring of `_cuda_split_point_lines` (8 cells, 81 elements). Measure
on the CURRENT tree, both precisions, at TWO line lengths at least (8 cells and 16 or 32 cells; and 4 if cheap) and at
1, 3, 10 and 20 turns: each backend's distance from exact, envX, envT, CPU-CUDA. Report the distance per element pass
and the fit (linear in passes, square root, or neither) with the scatter. Also the 9b small observation (7): the
fingerprint's fused `whole_line` (`validation/lattice_magnet_fingerprint.jl`) is 345 to 454 ulps of z's scale from
its 256-bit result: one number on today's tree, and whether the per-pass rule covers it.

**M5. The gate cost of the generic rule.** The class testset is 8 min 53 s today (the gate's `elements_tracking.jl`,
the longest worker). Measure what the generic rule costs per instance: eight perturbed CPU runs (envT) + one 256-bit
run (exact) + the CUDA arm, at the suite's 400 particles and the gate's 2000, 1 and the class's turns, for (a) every
registered kind's class point and (b) the regime rows, both precisions: totals per set, and the 10 most expensive
instances. Read `docs/design/testing_lanes.md` for how the gate's workers are scheduled (the largest worker bounds
the wall).

Priorities if time runs short: M1 and M4 are required; M5 next; M2, M3 may end as an inventory with estimates.
Stop and report after about four hours of work in any case, saying what remains.

## Rules

- `docs/experiences.md`: "A 256-bit reference is as exact as the series inside the kernel" (closed forms in BigFloat,
  state the floor), "An envelope taken in the kernel's own precision measures the kernel too", "A comparison between
  backends is blind to an error they share", "A regime's bound is read from a grid of the regime, below the first dead
  instance" (check survival first: a dead class-point beam is not a rounding result).
- Every number you report names its probe, its output file, the tree (`634d7d3`), the precision, the particle count and
  the turn count. State every tolerance and floor with its cause. Report what did NOT run.
- No timing claim from an unpinned or GPU-shared run.

## Report

Write your report to `/tmp/claude-octopus-sn/M/report.md`; if the harness refuses the write, your FINAL MESSAGE carries
the full report (the coordinator saves it). Either way the final message has: a summary per item (M1 to M5), every
table, the list of probe files and outputs, what did not run, and anything that surprised you (a defect found on the
way is reported with a reproduction, not fixed).

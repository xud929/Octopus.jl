# Review brief: the simplification batch's design note (independent review, 2026-12-11)

You independently review the design note `docs/design/rounding_simplification.md` (main checkout
`/cfs/ad/dxu/Library/Julia/Octopus`), written this session by an author subagent from a measuring unit's report. The
note designs a batch that a LATER session implements: it retires most per-element rounding classes in favour of a
generic rule, adds 256-bit reference routes, and takes in four owner decisions. A wrong claim, a missed reader or an
unmeasured promise in the note becomes the batch's defect. You are READ-ONLY on every tracked file: write probes and
leads only under `/tmp/claude-octopus-sn/R/`. Never edit, commit or push. Read `AGENTS.md`, then
`docs/comprehensive_audit.md` (the audit protocol: your output is its leads format: severity Major / Minor / Info, a
source anchor `file:line` in the note AND in the code it describes, the claim, a reproduction command and its output
where a probe applies, what you found sound).

## Setup

- Julia only through `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_note_2026_12_11/bin/jl-R` (a depot of its
  own), `--project=/cfs/ad/dxu/Library/Julia/Octopus`; the tree is `634d7d3` (no `src/` change this session). Write
  probe files with the Write tool. CPU timing pinned `numactl --physcpubind=48-55 --membind=0`; the GPU under
  `flock /tmp/claude-octopus-sn/gpu.lock` for any CUDA timing.
- Inputs: the note; the measuring unit's report `/tmp/claude-octopus-sn/M/report.md` and its probes
  `/tmp/claude-octopus-sn/M/probes/`, outputs `/tmp/claude-octopus-sn/M/out/`; the author's probes
  `/tmp/claude-octopus-sn/N/probes/`; the briefs `result/simplification_note_2026_12_11/brief_M.md` and `brief_N.md`
  (what each was asked; do not take their framing as true).

## The owner's decisions the note must honour (verify the note quotes them correctly)

`docs/design/rounding_policy.md` (status block, sections 6 and 7: CPU-CUDA within 32 x max(envT, 1); each backend
within C_A = 64 x max(envX, 1) of the 256-bit result; X_C = 1024); the `todo.md` row "The rounding policy's
simplification batch" (answers (3), (5), (8) of 2026-12-08); `docs/HANDOFF.md` section 8 (2026-12-11: (1) the
large-step warning's trigger becomes a survival criterion with its grid, judged against the `:exact` twin; (2) the
faces and dipole fringe read b0 + kn[1], confirmed against PTC's source; (3) the batch takes the three items of the
row "The `:exact` curved body's class off the curvature ..."; (4) the formation cost accepted); `AGENTS.md`'s
invariants; `docs/experiences.md`'s standing decisions (no rounding text in `AGENTS.md`; no deprecate-and-keep).

## What to look for (find what the author and the unit did not)

1. **Every number traced.** Each number in the note matches its cited source (record, row, probe output). Re-run at
   least the two measurements the note's main decisions rest on (the strong beams' distance from exact per
   algorithm; case L's per-pass rule) on an instance the unit did not choose.
2. **The 256-bit routes are exact.** The BigFloat eigen and Faddeeva routes hold to well below 2^-100 of scale on the
   whole domain the strong beams reach (large |z|, near-round beams, the axis, z on the real axis), checked against a
   second method or a higher precision ("A 256-bit reference is as exact as the series inside the kernel"); the
   drawing route consumes the same draws as the arm.
3. **The blast radius is complete.** Grep `src/`, `test/`, `validation/`, `profiling/`, `examples/` yourself for every
   reader and pin of the class machinery (`_tracked_rounding_class`, `_cross_backend_judgement`,
   `_cross_backend_rounding`, `_rounding_class`, `CrossBackendRounding`, `_cross_backend_regime_instances`,
   `_ROUNDING_EDGE_`, `_MEASURED_LINES`, `_cross_backend_bound`, the parser tripwires, `measure_execution`'s split
   class, the `ElementTrackingBackendConsistencyContract`): every one is in the note with its fate, counts right.
4. **The rule's coverage.** What the generic rule no longer catches that a per-element class caught today (find a
   concrete past defect the class testset caught: `docs/history/` records of plan steps 7 to 9d, and say whether the
   new rule would have caught it); an unrouted or unmeasured instance is loud, not passed; the instance set is
   derived with a tripwire; category C and the "draws" marking cannot hide a B.
5. **The survival criterion and the two-plane survival check** (answers 1 and 3): judged on the reviewers' grids
   (`docs/history/designs_at_compile_2026_12_10_evidence/`, `warnsplit.jl`, R1's `warngrid.jl`, R2's `warnexact`,
   `edgecc.jl`) in both directions with the `:exact` twin as control; a candidate the note recommends is measured or
   marked as the batch's measurement, not claimed.
6. **The faces' b0 + kn[1]** (answer 2): what the note says confirms PTC's convention is a real source; every route
   that reads `_bend_strength` (faces, fringe, `:exact` and `:drift_kick`, translations, a dual b0 of value 0) is named.
7. **The staging** is implementable: units independent where claimed, red-first regression tests named, the gate
   cost estimate grounded in the unit's M5, the CUDA arm's time under its guard.

## Report

Write `/tmp/claude-octopus-sn/R/leads.md` (each lead: id R-n, severity, the note's line and the code anchor, the
claim, the reproduction and its output file, the suggested direction, never a patch); if the harness refuses the
write, your FINAL MESSAGE carries the full leads. End with a summary: the leads by severity, what you found sound (with
the probe), what you could not verify.

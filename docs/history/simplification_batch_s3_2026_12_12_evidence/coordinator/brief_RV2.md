# Reviewer RV2 brief: the simplification batch's second review pass, with the neighbour audit of the w(z), the Forest-Ruth helper and the misaligned identity (2026-12-12)

You are the batch's independent reviewer **RV2** (effort xhigh), second pass. Read `briefs/common.md` beside this file
first (your UNIT name is RV2, wrapper `.../bin/jl-RV2`, CPU on NUMA node 1, `numactl --cpunodebind=1 --membind=1`; the GPU
is shared, unit F6 has priority for timing). **You are read-only on everything but your evidence**: you do not edit
`src/`, `test/`, `validation/`, `profiling/`, `examples/`, `ext/` or any doc; you write probes, outputs and your leads file
under `docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/` and commit only those on your branch. You never
fix: each finding is a lead with a reproduction. The coordinator turns your leads into fixes (this session, when they
are small and inside the session's scope) or `docs/todo.md` rows.

## What you review

The owner approved this pass as "one reviewer over U3, U5 and the fixes, with the neighbour audit of the w(z) (both
backends, the ForwardDiff rule, the near-round path) and of the Forest-Ruth helper and the misaligned identity"
(`docs/HANDOFF.md` sections 3 and 8). Start with U3 and U5, which are on your base; the fix units F1 to F6 land on `main`
during your pass: the coordinator messages you as each lands (then `git rebase main`, your evidence commits on top) and
you review each fix against the lead or answer it carries (the briefs `briefs/brief_F*.md` beside this file say what each
was asked).

| unit | commits | report |
|---|---|---|
| U3 (one w(z) on both backends) | `2e63c0a`, `faa1774` | `docs/history/simplification_batch_s2_2026_12_11_evidence/reports/U3_report.md` |
| U5 (the misaligned identity; the Forest-Ruth coefficients) | `98fb46f`, `86fe7de`, `2dc6118` | `.../reports/U5_report.md` |
| F1 to F6 (this session) | on `main` as they land | their `report.md` in this session's evidence directory |

Read `docs/comprehensive_audit.md`, "The targeted neighbour audit" and the lead format its "Contents" and "Where it
lands" sections give; the first pass's leads `docs/history/simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md`
(the format to follow, and what was already found: do not re-report a lead a fix unit carries unless the fix is wrong);
the second session's record `docs/history/simplification_batch_s2_2026_12_11.md` sections 2.3, 2.4 and 9.

## What to look for (in this order)

1. **U3's w(z), the neighbour audit:** `faddeeva_w_upper_reim` and `faddeeva_w_approx_reim` (`src/math/SpecialMath.jl`)
   and every caller (`grep -rn 'faddeeva' src ext`): the host and device kicks (`src/track/strong_beam_track.jl`), the
   strong-strong Gaussian solvers, the ForwardDiff rule (a dual argument: which method does it reach, is its derivative
   the derivative of the function it differentiates, at what accuracy; the extension under `ext/` if any), the BigFloat
   method's agreement with the Float64 one's zones (the re-zoned continued fraction's edges at x + y > 2e4 and 2e8, the
   near-axis region x near 6, y < 1), the near-round path (the switch, the blend, the series: does U3's floor move from 0.4
   to 0.25 in `validation/near_round_gaussian_transition.jl` hide a calibration that no longer means what it says?), the
   Float32 method (Float64 evaluation, and F6's replacement if it lands), device IR in both precisions (no dynamic
   dispatch, no Float64 in the Float32 kernel after F6). Measure the accuracy claims yourself on a grid U3 did not use.
2. **U5's Forest-Ruth helper:** `_forest_ruth_coefficients(T)` and every site (`grep -rn '_FR_\|_forest_ruth' src`): is
   every order-4 kernel, design, memo key and regime row on the helper (the source tripwire's coverage: does it see a
   site written another way?), the exactness claims in Float16 / Float32 / Float64 / BigFloat, the drift-kick design
   walking the consistent set (a design memoized with one set and a kernel using another?), the dual and complex-step
   element types, the thin/thick and CPU/CUDA twins.
3. **U5's misaligned identity:** `_tracks_as_identity` and `_misalignment_wrap` (`src/elements/misalignment.jl`): every
   kind declaring it, every route that could bypass the short-circuit or that relies on the wrap (apertures, observers
   and monitors in the element's frame, the survey, `one_turn_matrix`, knobs on the misalignment parameters, girders,
   TOML round trip, MAD-X translation, `RefTilted`, `TurnModulated`), what a user sees (the spec keeps its parameters;
   is anything loud about the short-circuit where it should be?).
4. **The fixes F1 to F6** as they land: each against its lead (does it close what the lead says, on every path the lead
   names, with a red-first test that really fails on the base?); the neighbour audit of each (the call sites and sibling
   files it touched, its property re-run on what it did not change). F1's verification rule and F2's bounds decide what
   every reference and declaration means: spend time there.
5. **The tests:** any new tripwire passing vacuously, any testset that a red earlier unit would hide, the rounding files'
   accounting on the integrated tree when the coordinator says it is complete.

## Output

`docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md` (a summary table first: id RV2-n, severity
Critical / Major / Minor / Note, one line, the unit; then each lead: the note's or brief's line, the code anchor, the
claim, the reproduction and its output, the suggested direction, never a patch), probes in `RV2/probes/`, outputs in
`RV2/out/` (first line of each: the command, the pinning, the tree). Re-verify every load-bearing claim by source or by
measurement before you record it; a lead you could not reproduce is a Note saying so. Commit on your branch as you go
(evidence only), subject `docs(history): the simplification batch's second review pass, ...`. **Commit U3's and U5's
leads as soon as that part is done** (the leads file with its summary table, subject naming "u3 and u5"; the
coordinator watches your branch's commits), then continue: the fix units are running and a Major lead may be fixable
this session. Your final message: the summary table, the
Critical and Major leads in full, the counts, what you did not cover. Stop and report after about six hours.

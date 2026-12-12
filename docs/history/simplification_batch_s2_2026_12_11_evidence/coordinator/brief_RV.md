# Reviewer RV brief: the simplification batch's first review pass, with the neighbour audit of the routes and the warning (2026-12-12)

You are the batch's independent reviewer **RV** (effort xhigh), first pass. Read `briefs/common.md` beside this file
first (your BASE is **`283465a`**: `git merge --ff-only 283465a`; your UNIT name is RV, wrapper `.../bin/jl-RV`, CPU
on NUMA node 1, `numactl --cpunodebind=1 --membind=1`; the GPU is shared: unit U1b runs CUDA correctness runs on it).
**You are read-only on everything but your evidence**: you do not edit `src/`, `test/`, `validation/`, `profiling/`,
`examples/`, `ext/` or any doc; you write probes, outputs and your leads file under
`docs/history/simplification_batch_s2_2026_12_11_evidence/RV/` and commit only those on your branch. You never fix:
each finding is a lead with a reproduction. The coordinator turns your leads into `docs/todo.md` rows and the next
session's fix units.

## What you review

The batch `docs/design/rounding_simplification.md` (the note; its "as landed" line names the units) as it landed in two
sessions. The owner approved this pass's scope as "UF, U6, U2 and U1, with the neighbour audit of the routes and the
warning"; U3 and U5 belong to the second pass (the next session), but read them where they touch what you review (U5's
misaligned identity changes what the reader sees on markers; U3's w(z) is inside the strong beam's 256-bit route).

| unit | commits on `main` | report |
|---|---|---|
| UF (the faces' b0 + kn[1]) | `67b1a4d` | `docs/history/simplification_batch_s1_2026_12_11_evidence/reports/UF_report.md` |
| U6 (the warning's survival criterion C3o) | `5202a71` | `.../simplification_batch_s1_2026_12_11_evidence/reports/U6_report.md` |
| U2 (the 256-bit routes in `src/`) | `c9269c2` .. `ce09058` | `.../reports/U2_report.md` |
| U7 (the warning at order 2) | `f6465de` | `docs/history/simplification_batch_s2_2026_12_11_evidence/reports/U7_report.md` |
| U1a (the reader, the declarations, the instance set, two suite files) | `bbb96ca` .. `09f3297` | `.../simplification_batch_s2_2026_12_11_evidence/reports/U1a_report.md` |
| U1c (the triage and fingerprint on the reader; the docs) | `2a745fa` .. `dfb2186`, `4af680e` | `.../reports/U1c_report.md` |
| U1b (the removal, the contract's G, the readers re-pointed) | NOT YET ON `main`: the coordinator messages you when it lands; then `git merge --ff-only main` (or rebase your evidence commits) and review it | its report, saved then |
| U5, U3 (second pass; context only) | `98fb46f`, `86fe7de`, `2dc6118`; `2e63c0a`, `faa1774` | `.../reports/U5_report.md`, `U3_report.md` |

Read `docs/comprehensive_audit.md`, "The targeted neighbour audit" (lines 9-31) and the lead format its "Contents" and
"Where it lands" sections give; the first session's record `docs/history/simplification_batch_s1_2026_12_11.md`; the
precedent leads file `docs/history/simplification_note_2026_12_11_evidence/review/R_leads.md` (its format: each lead with
id, severity Critical / Major / Minor / Note, the note's line and the code anchor, the claim, the reproduction and its
output, the suggested direction, never a patch).

## What to look for (in this order; spend most on 1-3)

1. **The reader against the note** (section 1 items 1-5, the metric, section 2's row rule and tripwires, section 4.1's
   declarations and their tripwires, section 5's `C_A(P)`): does `_rounding_read` judge what the note says, on every
   path (lazy envT and envX: is any envelope skipped where it is needed? the element-boundary scale: does the hook see
   every element exit, including a `TurnModulated` or `RefTilted` wrapper, a line inside a line, a sliced element, the
   strong beam's slices? a declared instance above its turns: NOT JUDGED and named? a line with a declared member: X not
   judged, G judged unless the member bounds CPU-CUDA?). Can any instance pass that should be red (a silent skip, a
   default that hides a missing key, a verdict computed on a dead beam, an aperture exemption wider than the aperture
   rows, a coordinate dropped by the untouched check's derivation)? Build a witness for each suspected hole.
2. **The declarations** (`grep -rn 'DeclaredClass(' src`): is each guard the kernel's own quantity, each bound the
   census's worst x 4 to a power of 2 on THIS tree (re-read the inside instances at N = 400 and 2000 on the integrated
   tree: U3's w(z), U5's Forest-Ruth set and misaligned identity moved numbers after U1a measured), each witness still
   beyond C_A(P) max(envX, 1), each outside row truly outside, each todo row open? Is any declaration broader than its B
   (a guard that catches instances that read A: a declaration then hides future B's there)? The merged declarations
   (`_merge_declared`) and the pass-through wrappers.
3. **The neighbour audit of the routes** (U2's 256-bit routes, `_cross_backend_in_precision`'s widening through T,
   `_with_exact_reference` and the draw seam, the turn-table digest, `_no_exact_route`, `_verify_exact_reference`): re-walk
   each route's call sites and sibling surfaces (the CPU/CUDA twin, the thin/thick twin, the line vs element form, the
   wrappers); re-run each route's property on the neighbours it did not change (a kind U2 did not name: does its
   BigFloat build really widen every stored float through T, or does a nested field escape? a `TurnModulated` rule other
   than WhiteNoise/PinkNoise? a knob-bearing spec?). The concurrency surfaces (the scale hook's per-op reduction on the
   worker threads; the draw seam's scope across tasks; MPFR's caches): thread-count invariance at 1 and 4 threads.
4. **The neighbour audit of the warning** (U6's C3o and U7's order 2: `_warn_dk_large_step`, `_DK_SURVIVAL_MEMO`): its
   call sites (every compile route: a line, a knob recompile, a MAD-X translation, a lattice built through the precision
   helper, a dual/complex/BigFloat element), the memo's key and eviction under concurrency, a magnet just outside the
   scope (a curved magnet whose kick has no dipole; a straight magnet with b0), the remedy search's cost on a long
   lattice of distinct magnets.
5. **UF's faces** (b0 + kn[1]): the sibling forms (the `:drift_kick` and `:exact` twins, the SAD fringe, the soft-edge
   fringe, a rectangular bend's faces, the MAD-X translation's fold of b0 into kn[1]), and the observation already in
   the ledger (the multipole fringe without the bend fringe sums kn[1] without b0).
6. **The tests**: are the new testsets' red-first claims true (run a few against the base's `src/`)? Does any new
   tripwire pass vacuously (an empty set it loops over, a parser that matches nothing)? The suite files' minutes and the
   gate's critical path (U1a measured 18.9 / 16.9 min for the two rounding files).

## Output

`docs/history/simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md` (the format above; a summary table first:
id, severity, one line, the unit), probes in `RV/probes/`, outputs in `RV/out/` (first line of each: the command, the
pinning, the tree). Re-verify every load-bearing claim against source or by measurement before you record it; a lead
you could not reproduce is a Note saying so. Commit on your branch, subject `docs(history): the simplification batch's
first review pass, its leads`. Your final message: the summary table, the Critical and Major leads in full, the counts,
what you did not cover. Stop and report after about five hours.

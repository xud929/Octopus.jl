# Reviewer RV3 brief: the simplification batch's third review pass, over units W and D (and S where time allows) (2026-12-13)

You are the batch's independent reviewer **RV3** (effort xhigh). Read `briefs/common.md` beside this file first (your
UNIT name is RV3, wrapper `.../bin/jl-RV3`, CPU on NUMA node 1, `numactl --cpunodebind=1 --membind=1`; the GPU is shared,
unit W has priority for timing). **You are read-only on everything but your evidence**: you do not edit `src/`, `test/`,
`validation/`, `profiling/`, `examples/`, `ext/` or any doc; you write probes, outputs and your leads file under
`docs/history/simplification_batch_s4_2026_12_13_evidence/RV3/` and commit only those on your branch. You never fix:
each finding is a lead with a reproduction. The coordinator turns your leads into fixes (this session, when they are
small and inside its scope) or `docs/todo.md` rows.

## What you review

The owner approved "one reviewer over W and D" (`docs/HANDOFF.md` sections 3, 4 and 8). The units start with you, from
the same base `04d71c19`, and land on `main` during your pass: the coordinator messages you as each lands (then
`git rebase main`, your evidence commits on top). Their briefs beside this file (`brief_W.md`, `brief_D.md`,
`brief_S.md`) say what each was asked; their reports land as
`docs/history/simplification_batch_s4_2026_12_13_evidence/<UNIT>/report.md`.

While the units work, do the part that needs no landed code: read the leads they carry on the base and prepare your
probes (the third session's `docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md` RV2-1, RV2-5,
RV2-10, RV2-12, and the F2 / F7 findings the briefs quote; RV2's probes are your starting point). Read
`docs/comprehensive_audit.md`, "The targeted neighbour audit" and the lead format of its "Contents" and "Where it lands"
sections; the second pass's leads file is the format to follow (do not re-report a lead a unit carries unless the fix is
wrong or incomplete).

## What to look for (in this order)

1. **W's Float64 w(z) and the near-round calibration.** The term count against the 256-bit w on a grid W did not use
   (every angle, |z| from 5 to 1e4, the zone edges of `faddeeva_w_upper_reim`, near the axis), both backends, device IR;
   the re-calibrated Float64 factor: is it measured on an accurate w in the region it samples (the lesson "A calibration
   measured through an approximate function calibrates the approximation"), does the moved outer edge leave the series'
   remainder and the blend within the derivation's balance on both arms, is BigFloat's factor the exact answer to the
   same problem; the near-round declaration's re-derived bound and its new tails row; W's decision on the wide Float64
   strong beam (is the cause where W says it is: reproduce the measurement that decided it).
2. **D's declarations.** Every declaration D adds or changes against the census's rule (worst over every turn to the
   row's, x 4, to a power of 2) on a DENSE scan of the longest and strongest magnets of its regime (the lesson "An edge
   read off a few scan points is not an onset": the second pass found a B undeclared beyond five narrowed edges); the
   translation's envX-scaled bound (where else is a declared bound read: X, G, the tripwire, the witness table, the
   printing, the triage's copy of the rule?); RV2-10's gate at the turns read (one survival route? a dying beam still
   never read under a declared bound?); the pitched frame's CPU-against-CUDA decision (does G still see a real
   CPU-CUDA defect there? plant one); the face cause's removal (every instance it declared still declared); every
   documented limit (is its beyond row kept out of the set and asserted undeclared?). Changes to acceptance or
   rejection semantics: find every test probing the old behavior and check each was re-read.
3. **S's changes where time allows**: RV2-11's reporting (does a moved pin still read red, loudly, by name?), RV2-2's
   derivative (both precisions, second derivatives), the solenoid decision (dense scan as above).
4. **The integrated tree**: the rounding files' accounting when the coordinator says the tree is complete (each unit run
   exactly once, the skips named), and both rounding files with `CUDA_VISIBLE_DEVICES=` if the coordinator has not run
   them (the lesson "A check that reads a CUDA quantity needs a run without CUDA before the push").

## Output

`docs/history/simplification_batch_s4_2026_12_13_evidence/RV3/RV3_leads.md` (a summary table first: id RV3-n, severity
Critical / Major / Minor / Note, one line, the unit; then each lead: the brief's line, the code anchor, the claim, the
reproduction and its output, the suggested direction, never a patch), probes in `RV3/probes/`, outputs in `RV3/out/`
(first line of each: the command, the pinning, the tree, the GPU's co-tenants where timed). Re-verify every load-bearing
claim by source or by measurement before you record it; a lead you could not reproduce is a Note saying so. Commit on your
branch as you go (evidence only), subject `docs(history): the simplification batch's third review pass, ...`; **commit
each unit's leads as soon as that unit's part is done** (the coordinator watches your branch), so a Major lead can be
fixed this session. Your final message: the summary table, the Critical and Major leads in full, the counts, what you did
not cover. Stop and report after about six hours.

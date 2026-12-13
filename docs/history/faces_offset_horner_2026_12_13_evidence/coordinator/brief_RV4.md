# Reviewer RV4 brief: the independent review of units F and H (2026-12-13)

You are the session's independent reviewer **RV4** (effort xhigh). Read `briefs/common.md` beside this file first (your
UNIT name is RV4, wrapper `.../bin/jl-RV4`, CPU on NUMA node 1, `numactl --cpunodebind=1 --membind=1`; the GPU is
shared, **unit H has priority for timing**: check `nvidia-smi --query-compute-apps=pid,process_name --format=csv` before
any GPU run longer than a few minutes and before any timing of your own, and state the co-tenants). **You are read-only
on everything but your evidence**: you do not edit `src/`, `test/`, `validation/`, `profiling/`, `examples/`, `ext/` or
any doc; you write probes, outputs and your leads file under `docs/history/faces_offset_horner_2026_12_13_evidence/RV4/`
and commit only those on your branch. You never fix: each finding is a lead with a reproduction. The coordinator relays
your leads to the units while they still hold the context (the fourth session's lesson: "A reviewer reading a unit's
working tree shortens the loop"), or turns them into `docs/todo.md` rows.

## What you review

The owner approved one reviewer over both units (`docs/HANDOFF.md` section 8). Their briefs are beside this file
(`brief_F.md`, `brief_H.md`): read them for what each was asked. The units start with you, from the same base
`465e4705`; their branches are named in the coordinator's messages to you (and `git branch -a | grep worktree-agent`
lists them); you can read their working trees under `/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/` as a preview,
and their commits as they land. The coordinator messages you as each lands on `main` (then `git rebase main`, your
evidence commits on top). Their reports land as `docs/history/faces_offset_horner_2026_12_13_evidence/<UNIT>/report.md`.

While the units work, do the part that needs no new code: read the base's `_misalign_frames` and its callers, the pitched
frame's declarations, the Float64 w(z) and its strong-beam call, the fourth session's reports `P/report.md` and
`W/report.md` and RV3's leads RV3-18 and RV3-20 (`docs/history/simplification_batch_s4_2026_12_13_evidence/`), and
prepare your probes (RV3's and P's probes are your starting point). Read `docs/comprehensive_audit.md`, "The targeted
neighbour audit" and the lead format of its "Contents" and "Where it lands" sections; RV3's leads file is the format to
follow.

## What to look for (in this order)

1. **F's frames.** Is the new form exact where it claims to be, on geometry F did not use (pitch in x and y with roll,
   offsets with pitch, `:madx` with `ref_tilt`, the misaligned beam line's floor-plan frames, curved elements, lengths to
   30 m, both precisions, pitches from 1e-9 to beyond 10 mrad)? Is any route that builds a frame left on the old form
   (`grep` every caller of `_misalign_frames`, `_misalign_frames_from`, `_frame_change`, the patch, the BPM observer)?
   Does any other quantity of the frame (the rotations `Q_in`, `Q_out`, the transverse offsets) lose accuracy or change
   meaning? Every declaration F removes or changes, against the census's rule on a DENSE scan of the longest and
   strongest magnets of the regime ("An edge read off a few scan points is not an onset"), and against its best instances
   ("A bound taken from the worst instance of a cause applies to its best"); every instance it declared still declared
   or within X; every moved pin or digest found and re-read.
2. **H's measurement and decision.** Reproduce the decisive timings (interleaved, co-tenants stated) and the
   bitwise-equality claim on a grid H did not use (every angle, |z| from 1e-8 to 6 and the zone edges of
   `faddeeva_w_upper_reim`, below the axis through the reflection, subnormal and signed-zero arguments, host and
   device). Is the owner's rule applied as written (faster on the elliptic, near-round AND wide beams, accuracy
   unchanged; the host cost)? If H adopted a variant: device IR of every branch, the backend-consistency scripts, the
   ForwardDiff rule's derivative through `faddeeva_w` unchanged, the Float32 path untouched. If H did not: are the
   numbers that decided it sound?
3. **The integrated tree**: the suite files' accounting when the coordinator says the tree is complete (each unit run
   exactly once, the skips named), and both rounding files with `CUDA_VISIBLE_DEVICES=` if the coordinator asks.

## Output

`docs/history/faces_offset_horner_2026_12_13_evidence/RV4/RV4_leads.md` (a summary table first: id RV4-n, severity
Critical / Major / Minor / Note, one line, the unit; then each lead: the brief's line, the code anchor, the claim, the
reproduction and its output, the suggested direction, never a patch), probes in `RV4/probes/`, outputs in `RV4/out/`
(first line of each: the command, the pinning, the tree, the GPU's co-tenants where timed). Re-verify every load-bearing
claim by source or by measurement before you record it; a lead you could not reproduce is a Note saying so. Commit on
your branch as you go (evidence only), subject `docs(history): the faces' offset and horner session's review, ...`;
**commit each lead as soon as it is reproduced** (you cannot message the coordinator mid-run; the coordinator watches
your branch and relays), so a Major lead can be fixed this session while its unit still works. Your final
message: the summary table, the Critical and Major leads in full, the counts, what you did not cover. Stop and report
after about five hours.

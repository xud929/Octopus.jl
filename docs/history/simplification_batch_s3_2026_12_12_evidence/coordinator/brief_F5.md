# Unit F5 brief: the large-step warning's loss rule at a chamber-like amplitude (2026-12-12)

You are unit **F5** (effort high). Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-F5`; CPU on
NUMA node 1 (`numactl --cpunodebind=1 --membind=1`); no GPU work expected (the warning judges a Float64 magnet on the
CPU at compile).

## The owner's answers (today, `docs/HANDOFF.md` section 8)

- **Answer 4:** "C3o measured with a chamber-like loss amplitude (0.1 m) for both models in this session, adopted if it
  removes the off-axis survivals without new silent losses, documented otherwise." Row: `docs/todo.md`, "The large-step
  warning's `:exact` twin keeps the probe on orbits far off axis" (read it whole, with the owner's answer on it).
- **Answer 3:** a ring-level check of the drift-kick step is a LATER analysis (row "A single-magnet survival check cannot
  see the drift-kick step moving a ring's optics" stays open for its design). Your part: the warning's docstring states
  the limit of a single-magnet check in one or two sentences and names that row, so a reader of the warning knows it
  (loud, not silent). Do not design or build the ring-level check.

## The work

The criterion C3o (`_warn_dk_large_step`, `_dk_survival_verdict`, `src/elements/lattice_magnets.jl`; the constants
`_DK_SURVIVAL_*` and `_dk_survival_lost`, which reads "lost" as non-finite or |x| or |y| beyond 1 m) warns where the
drift-kick body loses the probe within 30 passes while the `:exact` twin keeps it at least twice as long. U7 found that the
twin "keeps" the probe 0.1 to 1 m off axis in most warned losses (45 of 48 on FX1a at order 2, 34 of 50 on FX1b, 28 of
94 on IG2a, none on IG2b; the seven K0 = 1.001 h cases of the order-2 row have a linearly unstable twin keeping the probe
on a nonlinear orbit 0.37 to 0.75 m off axis).

1. **Reproduce U7's and U6's measurement on the base** with their harnesses
   (`docs/history/simplification_batch_s2_2026_12_11_evidence/U7/probes/` — `lib.jl`, `grids.jl`, `grid_instances.jl`,
   `twinamp.jl`, `twin_mismatch.jl`, `score2.py`, `sw_list.py`, the `run_*.sh` drivers — and U6's under
   `docs/history/simplification_batch_s1_2026_12_11_evidence/U6/`; the reports `.../reports/U7_report.md` and
   `.../simplification_batch_s1_2026_12_11_evidence/reports/U6_report.md` say how each count was made): silent losses and
   false alarms on FX1a, FX1b (orders 2 and 4), IG2a, IG2b, R1-1's cases and the order-2 row's eight losses, with the
   implementation's own verdict beside the harness's, and the twin's off-axis survivals. Your numbers must match theirs
   before you change anything; say where they do not.
2. **Measure the same with the loss amplitude at 0.1 m for both models** (the probe's loss under the drift-kick body and
   under the `:exact` twin; the ground truth of "silent loss" and "false alarm" defined at the same amplitude as the
   criterion, and ALSO reported against the 1 m ground truth, so a reader sees both). Report per grid: warned, silent
   losses, false alarms, off-axis survivals (the twin beyond 0.1 m, kept under 1 m), and the instances that change
   verdict, each listed. Also 0.05 m and 0.2 m as a sensitivity check (not candidates unless 0.1 m fails and one of them
   meets the owner's condition; say so if that happens and do NOT adopt it: it goes to the owner).
3. **Decide by the owner's rule:** adopt 0.1 m if it removes the off-axis survivals (the twin no longer counted as
   keeping a probe it carries beyond 0.1 m) AND adds no silent loss on any grid (FX1a/b at both orders, IG2a/b, R1-1, the
   row's eight, the ESR's 747 bodies and the HSR silent); false alarms are reported beside it (a rise is a finding the
   record states, and if large, a reason to document instead: say which). If adopted: the constant and its comment, the
   docstring, the theory text that states the rule (`docs/design/rounding_simplification.md` names C3o: the note's "as
   landed" text only if it states the 1 m rule), every test pinning the old rule (`grep -n '_dk_survival\|1 m\|survival'
   test/suite/elements_tracking.jl`) re-pointed with red-first evidence (a magnet whose verdict the rule changes, red on
   the base and green after), the memo unchanged in kind. If not adopted: the rule documented in the docstring with the
   measured numbers, and nothing else changes.
4. **Cost:** a fresh compile, a warned compile with its remedy search, a memo hit, a knob scan, pinned to one core with
   the load stated, before and after (U7's `cost2.jl`).

Either way the warning's docstring gains the single-magnet limit (answer 3) with the row's name.

## Checks

`only=elements_tracking` on your final tree (read the accounting: 156 units; a red early unit hides later ones), the
ESR and HSR compile silently (U7's `routes.jl`), `validation/lattice_magnet_fingerprint.jl` and the rounding triage's
quick mode print no warning, `only=core`. Lessons (`docs/experiences.md`): "A survival verdict at compile keeps its own
memo", and U6's and U7's sections of the batch's small lessons.

Evidence dir: `docs/history/simplification_batch_s3_2026_12_12_evidence/F5/`. Commit subject e.g.
`fix(elements): the large-step warning reads a probe lost beyond 0.1 m for both models` (or
`docs(elements): the large-step warning's 1 m loss rule documented with its measured alternative`).

# Unit U6 report: the large-step warning fires on the survival criterion C3o (saved by the coordinator from the unit's final message, 2026-12-11)

Commit `1196109` on branch `worktree-agent-a41deacb78b818707` (base `65d772b`), cherry-picked to main as `5202a71` (same
patch id). On the grids it was not tuned on, C3o has 2 silent losses where q had 49, and 0 false alarms where q had 10.
The two required suite files pass. No full gate ran. Evidence (about 400 kB, no file over 125 kB) in
`docs/history/simplification_batch_s1_2026_12_11_evidence/U6/`.

## What changed
- Trigger: `_warn_dk_large_step` (`src/elements/lattice_magnets.jl`) warns where C3o holds: a probe at (1e-4, 0, 1e-4,
  0, 0, 0) tracked through the compiled magnet itself pass after pass, lost when a coordinate is not finite or |x| or
  |y| exceeds 1 m (R1's rule), warned when lost within 30 passes while the `:exact` twin keeps it at least twice as long;
  the twin is the same magnet with b0 + K0 in the exact map, kn[1] = 0, faces and fringes unchanged.
- Scope unchanged: integrator order 4, a curved magnet whose kick carries a dipole.
- Message: the element, `lost_pass`, `twin_pass`, the remedy `nst_needed` (the smallest nst at which C3o is silent,
  searched up to 64, or "none"); never refuses.
- Dual and BigFloat: run on the primal value: a Float64 element judged as itself; Float32, dual, complex-step and
  BigFloat elements judged on the Float64 magnet of their primal values (a derivative compile warns exactly as its
  Float64 evaluation; a dual is never a memo key).
- Memo: verdicts once per distinct magnet and process in `_DK_SURVIVAL_MEMO`, keyed on that Float64 magnet (isbits), a
  separate `_DesignMemo` with the design memo's lock, bound and eviction; `_memoized_design` now through a shared
  `_memoized(form, memo, key)`. The magnets built only to judge (the twin, the remedy's step counts, the Float64 rebuild)
  keep their designs in `_DK_SURVIVAL_DESIGNS`, never in `_DESIGN_MEMO`, selected by a scoped value
  `_DK_SURVIVAL_FORMING`; both new memos emptied in `__init__`.
- `_ROUNDING_EDGE_DK_DESIGN_TERM` no longer read by the warning (class machinery untouched). Rewritten: the comment at
  the edge constant, the `_dk_design_term` docstring, the `_dk_dipole` comment, the warning's docstring, the theory note
  paragraph.

## Measurement and the choice
CPU, Float64, base `65d772b` (`probes/grids.jl`; scores `out/score.out`). Ground truth: the probe at 1e-4 plus the class
point's 400 particles over 100 passes, R1's rule for both. SW should warn; MNW must not; ACC both lose the probe, the
drift-kick model before half the twin's pass; IND the rest. FX1's two grids at order 4: FX1a K0 0.5 h..1.5 h (4158),
FX1b K0 0.95 h..1.05 h (3564).

| setting | FX1a SW silent | FX1a MNW warned | FX1b SW silent | FX1b MNW warned | IND warned (FX1a / FX1b) |
|---|---|---|---|---|---|
| q > 0.25 (as landed) | 27 of 96 | 2 of 357 | 22 of 93 | 8 of 647 | 243 / 74 |
| C3o, 30 passes, margin 2, amplitude 1e-4 | 0 | 0 | 2 | 0 | 85 / 26 |
| 10 passes | 2 | 0 | 2 | 0 | 85 / 26 |
| 20 or 50 passes | as 30 | as 30 | as 30 | as 30 | as 30 |
| margin 1.5 | 0 | 0 | 2 | 0 | 154 / 67 |
| margin 3 | 0 | 0 | 2 | 0 | 0 / 0, but 30 / 48 ACC left silent |
| amplitude 1e-6, 1e-5, 1e-3 | as 1e-4 | as 1e-4 | as 1e-4 | as 1e-4 | 1e-6 warns 24 more IND; 1e-3 leaves 34 ACC silent |

Choice: 30 passes, margin 2, amplitude 1e-4, R1's loss rule (the note's proposal, confirmed on independent grids). The
two silent losses: FX1b at K0 = 1.01 h (k1 -3 at nst 2; k1 -1 at nst 1), off-momentum beam particles lost from pass 37
and 95, after the window (`out/beamloss.out`). The note's G1-G3: 0 silent, 0 warned. The kernel's own loss rule: FX1a 0 /
0, FX1b 3 silent / 0 warned; the beam-only truth under R1's rule: the same counts. The compile warns exactly where the
probe's C3o says on all 8230 order-4 instances and is silent on all 7722 order-2 ones (`out/agree.out`; before the
private design memo was added, verdict logic identical, designs the same bits). Remedies over the 977 warned magnets:
236 the named nst keeps all 400 particles 100 passes; 740 both models still lose the beam (the repeated magnet's own
optics); 1 only the drift-kick model loses it (the late chromatic case); none without remedy up to 64. Regime rows
(`out/rows_esr.tsv`): the two pure-dipole rows at 0.6 rad per step now warn (lost at pass 4, the twin keeps it); the row
just outside q's edge (q 0.250003) no longer warns. ESR: all 747 drift-kick bodies (21 distinct, nst 8) silent at both
orders, the probe kept 100 passes at every amplitude.

## Order 2 (question 5; scope not widened)
FX1's grids hold 103 silent losses at order 2 (49 FX1a, 54 FX1b): 28 at or below 1 rad per pass, 75 beyond; 8 at or
below 0.25 rad per step (K0 = 1.001 h, k1 -2 to -3, nst 4 to 8, 0.8 to 1.4 rad per pass, lost at passes 5 to 13). C3o
would catch 98 of the 103. Full list `out/sw_list.out`.

## The two lattices against their `:exact` rings (400 particles, 1000 turns; `out/lattices.out`, `out/lattices_remedy.out`)
DBA ring, bends as order-4 drift-kick bodies:

| angle per bend | `:exact` ring | drift-kick nst 1 | drift-kick nst 2 |
|---|---|---|---|
| 0.2, 0.4 | keeps all | keeps all, silent | keeps all, silent |
| 0.6 | keeps all | C3o warns, the ring keeps all 400; optics moved (cos mu_x -0.547 against -0.964) | keeps all, silent |
| 0.8, 1.0 | unstable, loses all | not a test | not a test |
| 1.2 | keeps all | loses all at turn 1; both triggers warn | loses all from turn 2; q silent, C3o warns and names nst 3, which keeps all 400 |

Combined-function rings (bends with k1 +-K; 8, 6, 4 cells at 0.39, 0.52, 0.79 rad per bend): at nst 1 each loses
everything at turn 1, both triggers warn; at nst 2 and 4 each keeps everything and C3o is silent; the note's feared
blind spot (positive-k1 magnets the probe cannot judge alone) did not show. ESR ring: both models keep 400 of 400, no
warnings. The one lattice-level false alarm: the DBA ring at 0.6 rad per bend, nst 1 (the beam lives, the optics move).

## Red and green
Red on `65d772b`'s src (`out/red_test_base.out`): the new testset fails 11 of 21 for the defect's reason (the three
silent losses, 1.0 rad k1 -1, 0.6 rad, 1.2 rad at nst 2, do not warn; the two survivors, 0.8 rad k1 -0.3 and k1 -1, do
warn; the remedy for 1.2 rad in one step is 2, not 3). Green (`out/green_tests.out`): the new testset 21 of 21; plan step
9d's warning testset renamed and re-pointed 58 of 58 (q's checks replaced by the pass counts, the 0.6 rad case moved to
the warned side, the plain body outside the route window now names nst 4 where q named 2; added a silent dipole at 0.2
rad, the other number types and the memo checks: one entry, hits for a recompile and a dual, eight tasks agree; kept the
scope, message and consumer checks); plan step 9d's memo testset 35 of 35.

## Cost (one core, one thread, three interleaved rounds against 65d772b, a suite on neighbouring cores; `out/cost.out`)

| case | base | new |
|---|---|---|
| fresh compile, probe lives 30 passes | 160-200 us | 260-310 us |
| fresh compile, both models lose the probe | 450-500 us | 640-740 us |
| fresh compile, warned, 0.8 rad nst 1 (remedy search included) | 140 us | 430 us |
| fresh compile, warned, 1.2 rad nst 2 | 220 us | 470-520 us |
| repeat compile (memo hit) | ~20 us | ~20 us |
| out-of-scope quadrupole | ~26 us | ~26 us |
| ESR line, 747 bodies | 125-140 ms | 134-141 ms |
| knob scan, a bend's k1 moved every step | 0.81-0.87 ms/step | 0.90-1.14 ms/step |
| first judged compile of a session (JIT) | 2.5 s | 4.0 s |

The knob scan is the recompiling route priced (knob moves and ramps of a bend pay it). The cold ESR compile empties the
design and verdict memos but not `_DK_SURVIVAL_DESIGNS`, slightly understating the cold cost.

## Blast radius
Tests expecting the warning: only the two testsets in `test/suite/elements_tracking.jl`, both rewritten. Plan step 9d's
memo testset pins the design memo's hit/miss counts: the first version put the remedy search's designs in that memo and
failed 4 checks there, hence the private memo. Examples: none use drift-kick bends; examples_validation's log has no
large-step warning. Validation scripts compiling the regime rows (`tracking_backend_consistency.jl`, `rounding_triage.jl`)
now print the warning for the two 0.6 rad per step rows and no longer for the q-outside row (no assertion on it; not
run). Docs: only the theory note.

## Suite files (4 threads, CPU only, GPU hidden)

| file | result | time | tree |
|---|---|---|---|
| only=elements_tracking | green: 7446 passes, 29 broken (CUDA-gated, loud), core.jl 397, 148 units once | 22.0 min | before the docstring's cost paragraph took its final numbers (text only) |
| only=examples_validation | green: 166 passes, core.jl 397, 29 units once | 20.0 min | final |

Not run: the other 25 suite files, the validation scripts, anything on CUDA, the full gate.

## What the todo row's closure should say
The trigger is C3o (30 passes, margin 2, amplitude 1e-4, R1's loss rule), judged against the `:exact` twin; on FX1's
grids against q silent losses 49 of 189 -> 2, false alarms 10 of 1004 -> 0; R1-1's three silent losses warn, its two
survivors are silent, the remedy for 1.2 rad in one step nst 3 (the beam lives). Still missed: losses after 30 passes
(the two K0 = 1.01 h chromatic cases); magnets the twin itself loses within the margin. One lattice-level false alarm:
DBA at 0.6 rad per bend, nst 1. A new row for order 2: 103 silent losses, 98 caught by C3o.

## Surprises
Two memo problems, both fixed (the remedy's designs in the design memo moved plan step 9d's memo pins; forming them
unmemoized doubled a warned compile's time; the private memo resolves both). The loss rule: under the kernel's rule a
twin with a mismatched dipole (K0 = 0.5 h) keeps particles finite metres off axis; mixing that with R1's rule for the
probe made ~17 FX1a magnets disagree spuriously; probe and beam now use the same rule. No defects outside scope.

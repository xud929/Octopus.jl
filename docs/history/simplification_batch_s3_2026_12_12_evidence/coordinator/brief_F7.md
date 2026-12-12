# Unit F7 brief: the guards unit F2 narrowed, back where no B is left undeclared (review lead RV2-9; 2026-12-12)

You are unit **F7** (effort high), the session's last fix unit. Read `briefs/common.md` beside this file first, with two
changes: your BASE is **`687f14d4`** (`git merge --ff-only 687f14d4`; every other unit has landed and retired, so the
file-ownership table no longer constrains you: you own the files below); your wrapper is `.../bin/jl-F7`; CPU on NUMA
node 1 (`numactl --cpunodebind=1 --membind=1`); the GPU is free of other units (the coordinator's suite run may use it).

## The lead

The second review pass, `docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md`: the summary row
RV2-9 (line 27), its full text in "F2 (`2818aee`, ...)" (from about line 489; the lead at about line 506) and "F2 landed
... checked independently" (about line 583), with the probes `RV2/probes/rv2_guard_edges.jl`, `rv2_guard_edges2.jl`,
`rv2_guard_edges_n.jl`, `rv2_many_steps.jl`, `rv2_many_steps_fine.jl` and their outputs in `RV2/out/`. Unit F2's report
`.../F2/report.md` (section 3, its guard table) says what F2 measured and why it moved each edge; F2's brief
`briefs/brief_F2.md` item 2 is the rule ("move the edge to the B's onset measured on the kernel's own quantity; where the
onset cannot be separated from A, keep the edge and state the factor").

RV2-9: five guards F2 narrowed leave a B undeclared just outside the new edges, on magnets F2's scans did not use (and the
many-steps one on F2's own magnet between its scan points): a 3 m quadrupole pitched 0.7e-4 in x and y (z 551 ulps against
66.3), a 2 m sextupole pitched 5e-5 (173 against 64), a near-round beam at eta 0.085 (90.5 against 80.2), a Float32
octupole offset 0.45 mm (77.6 against 76.0), a drift-kick body with skew content k1s 0.025 at 0.3 rad, nst 3, order 4
(py 79.1 / 86.1 against 67.6), and the 1 m, 0.1 rad, order-4 drift-kick body at 5 of 7 step counts between 48 and 64
(1.80 of the bound at nst 56). Each was declared and green on the base (`df4f7f0`), red on `main`. No instance of the set
is red. The B is not monotonic in pitch or step count, so an edge read off a few scan points is not an onset.

## The work

1. **Reproduce** RV2-9's six cases on your base (CPU arm, N = 400 and 2000, 3 turns), and F2's measured onsets.
2. **For each of the five guards** (pitched frame's lower edge, translation, skew content, near round, many steps in
   Float64), choose the edge by this rule (the coordinator's, from F2's brief and RV2's direction): **the base's edge,
   with the factor between the bound and the A readings inside stated in the declaration's `why`, unless a narrower edge
   leaves every instance beyond it reading at most about 0.8 of C_A max(envX, 1) on a dense scan** that includes long and
   strong magnets (RV2's six cases and their neighbours: lengths up to 3 m, the strongest gradients of the set, both
   precisions, both arms for the strong beam, N = 2000, every turn up to 3). For near round, RV2 read 0.1 at 0.78: scan
   eta 0.08 to 0.2 densely on several beams (round at IP, alpha, x-py, three slices, the series blend) before choosing.
   Keep F2's improvements that RV2 found sound: the comparison in the op's own precision, the per-cause and
   per-coordinate bounds, the solenoid's and patch's edges (spot-check each with a long magnet: RV2 tried only a few;
   RV2's line 606 notes a Float32 solenoid at 2.0 rad per step reading y 1.05, undeclared on both trees: report, do not
   widen silently), the Float32 many-steps edge 24.
3. **Every bound still the census's rule.** Instances a wider guard now covers (RV2's six among them) must read within the
   declared bound of their cause, per coordinate; F2's tripwire `rounding_suite_declared_bounds` (each cause's bound at
   most twice the rule from the suite's own reading) stays green. If an instance a restored edge covers reads beyond its
   bound, that is a finding with its numbers, not a reason to raise the bound silently.
4. **Rows and witnesses.** RV2's six cases become declared witnesses (inside and green) in the declarations' testsets or
   the set; where you keep a narrower edge, add a row just outside it on a long magnet that reads A (the set's rows must
   all read green); re-point F2's tests that assert the edges you move (find them first: `grep -n` the guard constants
   and F2's edge values in `test/suite/` and `validation/`), red first (each RV2 case red on the base `687f14d4`, green
   after). Keep the coverage tripwire and F4's turn pins green (a new row runs 3 turns unless pinned in
   `_ROUNDING_ROW_TURNS`).
5. **RV2-3 (Note), a document only:** `docs/theory/near_round_bassetti_erskine_switch.md` still quotes the old near-round
   conditioning factors 61.937 / 4.948; measured now 40.53 (Float64) / 2.945 (Float32) (`validation/near_round_gaussian_transition.jl`,
   RV2's `out/` and F6's report). Make the text true, saying what the factors are measured on (RV2-1 found the Float64
   factor calibrates the continued fraction's truncation, a separate lead the coordinator carries: say so in one sentence,
   do not change the calibration).

## Checks

`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree (read the accounting), `only=elements_tracking`
(F2's drift-kick declaration testset lives there), `only=core`. Lessons (`docs/experiences.md`): "A B lives in a parameter
range, not in a branch", "A unit that removes one of two merged causes re-reads the declaration that remains", "A file
that stops at its first failing unit hides every unit after it"; and F6's: no process of your own compiles Octopus in your
depot while a suite's `core.jl` runs.

Evidence dir: `docs/history/simplification_batch_s3_2026_12_12_evidence/F7/`. Commit subject e.g.
`fix(elements): the declared guards f2 narrowed return to edges that leave no b undeclared beyond them`. Your FINAL
MESSAGE is your report (the harness refuses a subagent's `report.md`; the coordinator saves it). Stop and report after
about three hours in any case.

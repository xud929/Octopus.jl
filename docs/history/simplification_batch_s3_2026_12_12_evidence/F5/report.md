<!-- Unit F5's final report, saved by the coordinator from its final message (2026-12-12; the harness refused the unit's own write). Commit 84ed696 on the unit's branch, cherry-picked onto main as 4be8c1d. -->

# Unit F5 report: the large-step warning's loss rule at a chamber-like 0.1 m (simplification batch, third session, 2026-12-12)

The large-step warning now counts a probe lost beyond 0.1 m, for the drift-kick magnet and its twin alike. Under the old 1 m rule, 212 warnings rested on a twin that "kept" the probe 0.1 to 1 m off the axis; now none do. Against the truth read at 0.1 m it adds no silent loss on any grid. That meets the owner's rule, so 0.1 m is **adopted** (answer 4). The warning's docstring and the theory note now state that one magnet repeated alone cannot see a ring's optics, and name the open row (answer 3). The `elements_tracking` and `core` suite files ran green; the full gate, the two rounding files and CUDA did not run.

Branch `worktree-agent-a91fe052b93fca35d`, one commit `84ed696` on `df4f7f0`: `fix(elements): the large-step warning reads a probe lost beyond 0.1 m for both models`.

`report.md` is not committed: the harness refused to let me write it. Please save this message as `docs/history/simplification_batch_s3_2026_12_12_evidence/F5/report.md`.

Evidence: `docs/history/simplification_batch_s3_2026_12_12_evidence/F5/` (`probes/`, `out/`, every file under 125 kB). Bulk output: `result/simplification_batch_s3_2026_12_12/F5/` (`grids_base/`, `grids_new/`, `basetree/`, `fp_new/`, full logs).

## What changed
- **The rule** (`src/elements/lattice_magnets.jl`):
  - New constant `_DK_SURVIVAL_LOSS = 0.1`.
  - `_dk_survival_lost(v)` counts a probe lost when a coordinate is not finite, or |x| or |y| > `_DK_SURVIVAL_LOSS`. It was 1 m.
  - The rule is read alike for the magnet and its twin (`_dk_survival_pass` serves both).
  - The constant's comment says why.
  - The warning's message now states the rule ("lost meaning beyond 0.1 m in x or y or not finite under either model").
- **The docstring of `_warn_dk_large_step`:**
  - The criterion paragraph names `_DK_SURVIVAL_LOSS`.
  - A new paragraph states the single-magnet limit and names the `docs/todo.md` row "A single-magnet survival check cannot see the drift-kick step moving a ring's optics". No ring-level check was designed or built.
  - A new paragraph gives the loss amplitude: its measurement, the remedies it names, its cost.
  - U6's and U7's paragraphs are labelled as read at 1 m.
- **The theory note** (`docs/theory/lattice_hamiltonian_and_conventions.md`): the warning's paragraph states the 0.1 m rule, the numbers, and the single-magnet limit with the row's name.
- **The design note is not changed.** Its "as landed" line does not state the 1 m rule, and section 7's "R1's loss" is the record of the candidates measured.
- **Tests** (`test/suite/elements_tracking.jl`): the three testsets that probed the old rule are re-pointed, two of them retitled, and one testset is new.
- Unchanged: the memo, and all CUDA-reachable code (the warning runs on the host, at compile).

## 1. Reproduction on the base `df4f7f0`
How it was measured (`probes/grids5.jl`, `probes/score5.py`, output `out/score_base.out`):
- The harness is U7's `lib.jl` with U6's and U7's `grid_instances.jl`, included as committed.
- The probe and the beam are read at five loss amplitudes: 0.05, 0.1, 0.2 and 1 m, and the kernel's rule (non-finite only).
- 27548 magnets: U6's G1, G2, G3 at order 4 and FX1a, FX1b at orders 4 and 2; U7's G1o2, G2o2, G3o2, IG2a, IG2b.
- 24 shards on NUMA node 1, 3.2 min.

Every count matches U6's `score.out` and U7's `score2.out`, with the criterion and the truth both at 1 m, and under the kernel's rule. For example:

| grid | SW | of which silent | MNW warned | ACC warned | IND warned |
|---|---|---|---|---|---|
| FX1a/o4 | 96 | 0 | 0 of 357 | 266 | 85 |
| FX1b/o4 | 93 | 2 | 0 | 326 | 26 |
| FX1a/o2 | 49 | 1 | 0 | 99 | 33 |
| FX1b/o2 | 54 | 4 | 0 | 112 | 58 |
| IG2a | 95 | 1 | 0 of 2114 | 304 | 145 |
| IG2b | 60 | 22 | 0 of 637 | 266 | 162 |

- The implementation's own verdict agrees with the harness's C3o on 27548 of 27548 magnets: verdict, scope, lost pass and twin pass.
- U7's twin off-axis counts are reproduced: 45 of 48 (FX1a/o2), 34 of 50 (FX1b/o2), 28 of 94 (IG2a), 0 of 38 (IG2b).
- The same count at order 4, which U7 did not report: 81 of 96 (FX1a/o4) and 21 of 91 (FX1b/o4).
- R1-1's cases and the order-2 row's eight give the values U6's and U7's testsets pin (`out/cases_base.out`).
- No count differs from U6's or U7's.

## 2. Measured at 0.1 m for both models, with 0.05 and 0.2 m
Terms used below:
- **Silent loss:** the drift-kick model loses the probe or a beam particle where the twin keeps both, and no warning fires (SW not warned).
- **False alarm:** a warning on a magnet whose drift-kick model keeps everything (MNW warned).
- **Off-axis survival:** a warning that rests on a twin which "keeps" the probe only 0.1 to 1 m off the axis.

All grids together (`score_base.out`, sections 3, 4c, 4d):

| criterion | truth | warned | silent losses | false alarms | off-axis survivals |
|---|---|---|---|---|---|
| 1 m (the base) | 1 m | 2436 | 30 of 473 | 0 of 5164 | **212** |
| **0.1 m** | **0.1 m** | 3551 | **14 of 662** | **0 of 2930** | **0** |
| 0.1 m | 1 m | 3551 | 180 of 473 | 520 of 5164 | 0 |
| 1 m (the base) | 0.1 m | 2436 | 431 of 662 | 0 | (212) |
| 0.2 m | 0.2 m | 3005 | 9 of 471 | 0 of 3600 | 72 |
| 0.05 m | 0.05 m | 4316 | 18 of 812 | 0 of 2244 | 0 |

Per grid, with the criterion and the truth both at 0.1 m:

| grid | warned | SW | silent | false alarms | off-axis survivals, 1 m -> 0.1 m |
|---|---|---|---|---|---|
| G1/o4 | 52 | 12 | 1 | 0 | 0 -> 0 |
| G2/o4 | 55 | 22 | 0 | 0 | 0 -> 0 |
| FX1a/o4 | 219 | 18 | 1 | 0 | 81 -> 0 |
| FX1b/o4 | 484 | 84 | 0 | 0 | 21 -> 0 |
| FX1a/o2 | 256 | 22 | 1 | 0 | 46 -> 0 |
| FX1b/o2 | 452 | 117 | 4 | 0 | 36 -> 0 |
| G1o2 | 73 | 15 | 1 | 0 | 0 |
| G2o2 | 53 | 26 | 1 | 0 | 0 |
| IG2a | 1106 | 228 | 2 | 0 | 28 -> 0 |
| IG2b | 801 | 118 | 3 | 0 | 0 |

G3 and G3o2 warn on nothing at any amplitude.

### Verdicts that change from 1 m to 0.1 m
Every instance is listed in `out/changes_removed.tsv` (518) and `out/changes_added.tsv` (1633). The labels read "class at 1 m -> class at 0.1 m".
- **518 warnings removed.** On every one the twin carries the probe beyond 0.1 m or loses it within 1 m. By class: SW->IND 168, ACC->IND 197, IND->IND 153.
- **1633 warnings added.** By class: MNW->SW 415, MNW->ACC 43, MNW->IND 62, IND->ACC 588, IND->IND 507, SW->ACC 1, SW->IND 15, SW->SW 2.

### Silent losses with the truth held fixed (`score_base.out`, section 4c)
- **Truth at 0.1 m:** the 0.1 m criterion adds no silent loss on any grid. It leaves 14 silent where the 1 m criterion leaves 431, and those 14 are among the 431.
- **Truth at 1 m:** 168 losses become silent. All 168 have a twin beyond 0.1 m, which is the off-axis survival the owner's rule removes. 18 that were silent are now warned (IG2b 17, FX1b/o4 1).
- **The 14 still silent** (section 4c' lists each):
  - 13 lose particles of the beam while the probe stays within 0.1 m, 6.7 to 10 cm off the axis.
  - The 14th is a rectangular IG2b bend (L 1, 1.1 rad, nst 3, k1 1.5) that loses the probe at pass 47, after the 30-pass window.

### False alarms
- Against the truth at the same amplitude: 0, at every amplitude.
- Against the 1 m truth: 520 at 0.1 m. On each one the drift-kick probe leaves 0.1 m within 30 passes while the twin keeps it. Its largest excursion is 0.1 to 0.96 m, median 0.185.
- These are losses at a 0.1 m chamber. The record states the rise, but I do not count it as a reason to document instead of adopting: at the chamber amplitude none of them is a false alarm.

### Sensitivity: 0.05 m and 0.2 m
- **0.2 m** keeps 72 off-axis survivals (FX1b/o4 14, FX1b/o2 30, IG2a 28), so it fails the owner's first condition.
- **0.05 m**, read against the 1 m truth, leaves 2 losses silent that the 1 m criterion warns on and whose twins stay within 0.1 m (one on FX1b/o4, one on FX1b/o2).
- Neither is a candidate, and nothing goes to the owner, because 0.1 m meets the rule.

### The named cases
Sources: `out/cases_base.out` against `out/cases_new.out`, and `score_base.out` section 5.
- **R1-1's three silent losses** still warn.
  - Lost passes at 0.1 m: 1, 3, 2 (at 1 m: 3, 8, 4).
  - Remedies: 3, 2, 3 (at 1 m: 2, 2, 3).
- **R1-1's two survivors** now warn, with remedies 2 and 3. The drift-kick model keeps the probe within 1 m, but 0.23 m and 0.78 m off the axis. The twin keeps it at 1e-4 in the first case and loses it at pass 14 in the second.
- **Plan step 9d's four warned cases** keep their remedies. The twin passes of the 1.2 rad k1 0.3 and 0.6 rad k1 0.3 cases are now 14 (at 1 m: 18 and 19).
- **The plain body outside the window** (h 1, K0 2) is silent now: its twin also loses the probe beyond 0.1 m at pass 1.
- **The order-2 row's eight** are all silent now.
  - Their twins (b0 = 1.001 h, linearly unstable) lose the probe beyond 0.1 m at passes 8, 6, 6, 6, 5, 5, 6, 6, before twice the drift-kick model's pass.
  - On three of them the drift-kick model keeps the probe longer than the twin; on two, as long.
- **0.8 rad in one step at order 2** now warns: the probe goes 0.26 m off the axis; remedy 2.
- **A translated 1.5 rad bend at order 2** now names nst 3 (it named 2; at nst 2 the probe leaves 0.1 m at pass 2).

## 3. The decision: adopted
The owner's rule is met on every grid it names:
- **Off-axis survivals are removed:** 212 -> 0.
- **No silent loss is added**, on any grid, against the truth at the criterion's own amplitude. Against the 1 m truth, every newly silent loss is an off-axis twin.
- **Per grid:**
  - FX1a/b at both orders, IG2a/b, and G1-G3 at both orders: above.
  - R1-1's silent losses: still warn.
  - The order-2 row's eight: silent. Under the 0.1 m truth they are no longer losses the twin does not share (their class is IND).
- **The translated lattices** compile with 0 warnings on both trees (`out/routes_new.out`):
  - the ESR's 747 drift-kick bodies (21 distinct) at nst 8, 4, 2 and 1;
  - the HSR's 205 and 199 bodies at nst 8 and 2.

On the final tree the implementation's verdict agrees with the harness's C3o at 0.1 m on 27548 of 27548 magnets (`out/score_new.out`). The measurement columns of the base and final runs are identical on every row.

## 4. Remedies and cost (`out/cost5.out`)
**Remedies.**
- Under 1 m no warning named an nst above 15.
- At 0.1 m, 120 of the 3551 warnings name an nst above 16: 96 rectangular bends at order 2 (IG2b) and 24 on IG2a. The largest is 62.

**Cost.**
- Setup: U7's `cost2.jl` plus two cases, pinned to core 60, one thread.
- Three rounds, interleaved against the base copy, under a load of 22 to 27 from other units. The GPU was not used.

| case | base (1 m) | new (0.1 m) |
|---|---|---|
| order 2, 0.8 rad, nst 1 (silent -> warned, remedy 2) | 217-252 us | 305-307 us |
| FX1b 1.0 rad, nst 4, k1 -2, K0 1.001 h (warned with remedy 10 -> silent) | 3034-3292 us | 323-352 us |
| 0.1 rad, nst 4, the probe lives | 170-196 us | 168-177 us |
| 0.6 rad, k1 1, nst 4, both models lose it | 360-380 us | 340-368 us |
| out of scope, a quadrupole | 24-26 us | 24-26 us |
| order-2 rectangular, L 2, 1.5 rad, nst 2 (warned on both; remedy 3 -> 62) | 1.79-1.94 ms | 9.60-10.02 ms |
| order 4, 0.8 rad, k1 -0.3, nst 1 (silent -> warned, remedy 2) | 619-687 us | 1237-1480 us |
| memo hit | 18-30 us | 18-33 us |
| ESR line, cold / warm | 122-140 / 120-139 ms | 122-132 / 114-135 ms |
| knob scan, per step | 645-742 us | 642-755 us |
| first judged compile (JIT) | 3.58-3.70 s | 3.75-4.00 s |

## Red and green
Outputs: `out/red_test_base.excerpt.out`, `out/green_tests.out`.

**Red.** The four testsets were run extracted against the base's `src/`, using the basetree copy with F5's `test/`.

| testset | pass | fail | error | total |
|---|---|---|---|---|
| U6's, retitled | 13 | 7 | 11 | 31 |
| plan step 9d's | 54 | 5 | 0 | 59 |
| U7's, retitled | 23 | 16 | 19 | 58 |
| F5's new | 3 | 7 | 0 | 10 |

- The errors all come from the test helpers reading `_DK_SURVIVAL_LOSS`, which the base does not define.
- The failures are the verdicts the rule moves:
  - U6's: R1-1's lost passes at 0.1 m, and the two survivors silent on the base.
  - Plan step 9d's: the twin passes 18 and 19, the order-2 0.8 rad case silent, the plain body warned.
  - U7's: the seven warned, and 0.8 rad silent.
  - F5's: the constant, the 0.1 m boundary, the FX1a twin at 0.91 m warned on the base, the message.

**Green.** On the final tree: 31/31, 59/59, 58/58, 10/10.

**Moved pins.**

| testset | pin | was | now |
|---|---|---|---|
| U6's | R1-1's lost passes | 3, 8, 4 | 1, 3, 2 (the 1 m values kept beside them) |
| U6's | R1-1's two survivors | silent | warned: lost 3, twin 0, nst 2; and lost 2, twin 14, nst 3 |
| U6's | `:exact` 0.8 rad k1 -1, lost pass | 17 | 14 at 0.1 m (17 kept as the 1 m value) |
| U6's | 1.2 rad nst 2, lost pass | 4 | 2 |
| plan step 9d's | twin passes | 18, 19 | 14, 14 |
| plan step 9d's | order-2 0.8 rad | silent | warned: lost 2, nst 2 |
| plan step 9d's | plain body h 1, K0 2 | warned, nst 4 | silent: lost 1, twin 1 |
| U7's | the row's eight | seven warned (remedies 5, 10, 10, 10, 13, 13, 8) | silent; the twin passes at 0.1 m pinned |
| U7's | 0.8 rad at order 2 | silent | warned: lost 2, nst 2 |
| U7's | the translated 1.5 rad bend's remedy | 2 | 3 (nst 3 silent) |

U7's memo pins are unchanged: 2 entries, 2 misses, then 2 hits.

**Retitled testsets.**
- U6's: "... R1-1's silent losses warn, its survivors do not (simplification batch unit U6)" is now "... R1-1's silent losses warn, and its two survivors once a probe beyond 0.1 m is lost (simplification batch units U6 and F5)".
- U7's: "... FX1's silent losses at 0.25 rad per step or less warn, a living order-2 magnet does not, ... (simplification batch s2 unit U7)" is now "... a probe its twin keeps within 0.1 m warns, FX1's K0 = 1.001 h row whose twin loses it beyond 0.1 m does not, one verdict per order (simplification batch units U7 and F5)".

**New testset.** "The large-step warning reads a probe lost beyond 0.1 m under both models: ..." It checks:
- the constant;
- the 0.1 m boundary at its consumer, `_dk_survival_lost`;
- an FX1a order-4 magnet (h 1, K0 1.5 h, k1 -1, nst 1) whose twin "kept" the probe 0.91 m off the axis: silent now, both models losing it at pass 1;
- the message's statement of the rule.

## Blast radius: everything that probed the old rule
**Tests.** Only the three warning testsets of `elements_tracking.jl`, all re-pointed. A grep of `src/`, `test/`, `validation/`, `profiling/` and `examples/` for `_dk_survival`, `_DK_SURVIVAL` and `lattice_dk_large_step` finds nothing else, and no contract reads the warning.

**The rounding instance table** (`_rounding_instances`, `out/routes_new.out`). Two more rows per precision now log the warning when compiled. No assertion reads them. These rows belong to F2/F4; I did not change them.
- "drift-kick body, 0.5 rad per body step": order 2, 1 rad in one step; lost at pass 1, nst 2.
- "drift-kick body under Forest-Ruth, its design term beyond the 0.25 rad per step edge": lost at pass 3, twin at 10, nst 2.
- The two 0.6 rad rows warned before; their lost pass is now 2 (was 4).

These rows are compiled, and the new warnings logged, by:
- `tracking_backend_consistency.jl` and the full mode of `rounding_triage.jl` (neither run here);
- the two rounding suite files.

**Validation scripts.**
- `validation/lattice_magnet_fingerprint.jl`, run and compared against the stored digests on CPU (`out/fingerprint.out`): no warning; 180 digests equal, 0 CPU differ, 2 new-only; whole line X: 2 within.
- `validation/rounding_triage.jl` quick mode (`out/triage_quick.out`): CPU only, the CUDA arm not run. No warning; 10 rows classified A; reader green 10, red 0; 179 s.

## Suite files
Run on the final tree, uncommitted at the time, with 4 threads on NUMA node 1 and CUDA hidden.

| run | file | result | units | pass | broken | min |
|---|---|---|---|---|---|---|
| `only=elements_tracking` (21 min wall) | `core.jl` | ok | 26 | 405 | 1 | 5.2 |
| | `elements_tracking.jl` | ok | 132 | 7598 | 29 (CUDA-gated) | 19.7 |
| `only=core` | `core.jl` | ok | 26 | 405 | 1 | 5.1 |

- `only=elements_tracking`: 158 testset units expected, exactly-once violations 0 (`out/suite_elements_tracking.excerpt.out`).
- `only=core`: exactly-once violations 0 (`out/suite_core.excerpt.out`).
- `elements_tracking.jl` has 132 units, one more than the base: the new testset.
- Its log shows 30 large-step warnings from compiles that no test collects. U7's run had 31.

## Not run
- The full gate, and anything on CUDA.
- The two rounding files. My change touches nothing they assert, but they compile the instance rows and now log two more warnings, so they were not read whole.
- `validation/tracking_backend_consistency.jl`, and the full mode of the triage.

## Surprising
- **Remedies for rectangular bends at order 2 jump to nst 62.** At 0.1 m, 96 of them (IG2b) name an nst above 16; 1.5 rad at L 2 names 62, and its warned compile takes 10 ms. Their `:exact` twins are a drift in x, so the design residual walks the probe past 0.1 m within 30 passes until the step is very fine. This is U7's order-2 blind spot, seen from the other side.
- **On three of the order-2 row's eight, the drift-kick model outlives its twin at 0.1 m** (on two more it lasts as long).

No defect outside the scope was found. Time used: about 1 h 55 min.

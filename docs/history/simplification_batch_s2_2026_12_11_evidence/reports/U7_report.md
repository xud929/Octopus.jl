# Unit U7 report: the large-step warning judges the order-2 drift-kick body too (saved by the coordinator from the unit's final message, 2026-12-11)

Branch `worktree-agent-a0b8941c6aa508ff2`, one commit `f6465de` (`feat(elements): the large-step warning judges the
order-2 drift-kick body too`) on `7931719`, fast-forwarded to `main`. Seven suite files green (the one red, `core.jl`'s
docs-index check, fixed before the other six runs); no gate. Evidence `simplification_batch_s2_2026_12_11_evidence/U7/`
(every file under 125 kB); bulk `result/simplification_batch_s2_2026_12_11/U7/` (`grids/`, `twinamp/`, `suite/`).

## What changed
- `_warn_dk_large_step` (`src/elements/lattice_magnets.jl`): the `ORDER == 4` condition gone; a curved magnet whose kick
  carries a dipole is judged at orders 2 and 4; C3o unchanged (30 passes, margin 2, amplitude 1e-4, R1's loss rule); the
  remedy nst searched at the magnet's own order; the message names `integrator_order = $(ORDER)` (new kwarg
  `integrator_order`).
- Memo: no code change needed: its key is the Float64 magnet, whose type carries ORDER, so an order-2 and an order-4
  magnet of the same values are two entries (tested). Duals, complex steps, BigFloat and Float32 at order 2 judged on
  the Float64 magnet as at order 4 (tested).
- Docs: the docstring's scope and an order-2 paragraph (measurement, limits, rings, cost; U6's cost paragraph labelled
  "order 4"); the theory note's paragraph (`docs/theory/lattice_hamiltonian_and_conventions.md`); the design note's
  section 7 and question 5 record the answer. A grep for "order 4 only" found nothing else.
- `docs/README.md`: `<!-- indexed-wholesale: history/simplification_batch_s2_2026_12_11_evidence -->` (needed once).

## Measurement first, on the base `7931719` (U6's harness, `out/score2.out`; 19318 order-2 instances, 24 shards on node 1, 2.3 min)

A column of the implementation's own verdict, called on the order-2 magnet, matches the harness's C3o on all 19318.
Independent grids: IG2a (8064 multipoles, L 0.5 / 2, K0 off h by +-1e-3 to +-1e-1, k1 -3..3, nst 1..16, 0.1..1.5 rad
per pass) and IG2b (3024 SBends `bend_model=:drift_kick` with fringe, faces 0 or angle/2, L 0.5..2).

| grid (order 2) | SW silent | MNW warned |
|---|---|---|
| FX1a | 1 of 49 | 0 of 402 |
| FX1b | 4 of 54 | 0 of 680 |
| IG2a (new) | 1 of 95 | 0 of 2114 |
| IG2b (new) | 22 of 60 | 0 of 637 |
| G1/G2/G3 at order 2 | 0 | 0 |

Sensitivity: 10 passes leaves more silent (FX1b 5, IG2a 10, IG2b 27); 20 as 30 on FX1; 50 catches 1 more on IG2a and 8
on IG2b; margin 1.5 raises IND warned (FX1a 33 -> 110); margin 3 drops ACC warned (99 -> 75); amplitudes 1e-6..1e-3 as at
order 4. Order 2 needs no other setting; the setting kept. The kernel's loss rule: 0 false alarms on every grid. All 22
IG2b misses are rectangular bends (`out/faces.out`): repeated alone they sit at cos mu_x = 1 exactly under `:exact` (a
drift in x), and the order-2 design residual (px -2.6e-3 after a 0.25 rad step) grows each pass: the probe lost at
passes 31 to 100 or only the beam lost, beyond the 30-pass window (even 0.4 rad at nst 16 loses the probe at pass 265).
The row's eight losses at or below 0.25 rad per step: C3o catches seven (remedies nst 5, 10, 10, 10, 13, 13, 8); the
eighth (1.4 rad, nst 8, k1 -3) keeps the probe 100 passes, only its beam loses 99 of 400: C3o's documented miss, asserted
silent.

## Red and green
Red (`out/red_test_base.out`): the new testset against the base's `src/` fails 28 and errors 1 (every order-2 warning
absent, the memo's two entries, the missing kwarg); its 30 consumer checks pass. Green (`out/green_tests.out`): 59/59,
U6's two warning testsets 21/21 and 58/58 (before the non-asserting compiles were wrapped in a null logger; the final
testset 59/59 in the `elements_tracking` run). Covered: the 7 FX1b cases (lost pass, twin pass, remedy, order in the
message, silence at the named nst); the eighth silent; 0.8 rad in one step, pure dipole, silent at order 2 and warned at
order 4; the memo's 2 entries / 2 misses then 2 hits, the keys unequal; an SBend at 1.5 rad nst 1 warns with remedy nst
2 as Float64, dual, complex step, BigFloat and Float32.

## Blast radius (`out/routes.out`, `out/suite_summaries.out`)
No pin moved. U6's testsets are the only probes of the warning; their one order-2 "silent" assertion (0.8 rad nst 1)
holds (comment rewritten). The rounding instance table: 17 order-2 family elements per precision, 0 warnings. The
translated ESR: 747 bodies (21 distinct) at order 2 with nst 8, 4, 2, 1: 0 warnings; HSR 205 / 199 bodies (12 distinct)
at nst 8 / 2: 0. The fingerprint's and the triage's drift-kick cases: 0. PTC reference cases are all method 4. No example
uses a drift-kick bend. `elements_tracking` prints 7 order-2 warnings from compiles no test collects (24 at order 4
before); no other file prints any.

## Suite files (4 threads, NUMA node 1, CUDA hidden, final tree)

| file | result | min |
|---|---|---|
| `elements_tracking` | ok: 128 units, 8588 passes, 29 broken (CUDA-gated) | 26.0 |
| `examples_validation` | ok: 166 | 6.2 |
| `madx_ptc` | ok: 161 | 1.9 |
| `madx_translator` | ok: 251 | 0.9 |
| `lattice_machine` | ok: 4560 | 17.4 |
| `analysis_twiss` | ok: 110992 | 6.1 |
| `core` | ok: 397 (1 broken), in the six later runs and alone | 4.9 |

In the `elements_tracking` run `core.jl` failed only "Architecture integrity" (the evidence dir not yet in the docs
index), leaving 23 core units not run; the README line fixed it before the other runs.

## Cost at order 2 (`out/cost2.out`; core 56, one thread, three interleaved rounds against `7931719`; load 12 to 18 from other units, GPU unused)

| case | base | new |
|---|---|---|
| fresh compile, probe lives 30 passes | 92-132 us | 189-225 us |
| fresh compile, both models lose it | 251-276 us | 353-370 us |
| fresh compile, warned, remedy nst 10 (K0 1.001 h, 1.0 rad, nst 4, k1 -2) | 250-264 us | 3030-3410 us |
| memo hit, out-of-scope quadrupole | 14-27 us | unchanged |
| ESR line cold | 118-135 ms | 120-121 ms |
| knob scan, bend k1 moved each step | 596-662 us/step | 637-653 us/step |
| first judged compile (JIT) | - | 0.3-1 s more |

The ESR and knob-scan differences are within the rounds' spread. One case labelled "warned" in the run's output is
silent at order 2 (noted in the file, label corrected in the probe).

## Findings for the owner
1. At the ring level order 2 agrees worse than order 4 (`out/lattices2.out`; 400 particles, 1000 turns, each against
   its `:exact` ring; U6 found 1 false alarm, 0 silent at order 4). Three silent ring losses (the `:exact` ring keeps
   the beam, no bend warns): DBA at 0.6 rad per bend in one step, lost from turn 14 (cos mu_x -1.067 against -0.964);
   DBA at 1.2 rad per bend in one step, turn 1; combined-function ring, 4 cells, k1 +-0.4, nst 1, turn 3. Three false
   alarms (the ring keeps all 400): DBA with rectangular bends at 0.4 rad nst 1; combined-function 8 cells nst 1; 6
   cells nst 2. The order-2 step moves a ring's optics, which no single-magnet check sees.
2. The `:exact` twin's "keeps the probe" is often an orbit far off axis (`out/twinamp.out`, `out/twin_mismatch.out`):
   under R1's 1 m rule, of the warned losses 45 of 48 (FX1a) and 34 of 50 (FX1b) have the twin carry the probe 0.1 to 1
   m off axis; IG2a 28 of 94; IG2b none. All seven warned K0 = 1.001 h cases of the row have a linearly unstable twin
   (cos mu_x 1.18 to 1.88), keeping the probe only on a nonlinear orbit 0.37 to 0.75 m off axis; the twin at K0 = h loses
   it at pass 8 to 10. Those "silent losses" are not survivals under any vacuum chamber; equally at order 4.
3. Rectangular bends are order 2's blind spot (22 silent on IG2b, all late or beam-only losses).
4. The rebuilt twin and the spec twin are not bitwise equal on 12 G2o2 and 8 G3o2 instances (G2's f0.55 cases, 0.55h +
   0.45h != h in floating point; G3's by construction, the spec twin drops the field error). Not a defect.

## Not run
The full gate, the other suite files, the validation scripts (`tracking_backend_consistency.jl`, `rounding_triage.jl`,
`madx_translation_ptc.jl`), anything on CUDA. No defect outside the scope found.

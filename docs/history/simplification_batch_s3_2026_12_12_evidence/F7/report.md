<!-- Unit F7's final report, saved by the coordinator from its final message (2026-12-12; the harness refused the unit's own write). Commits 92bb8c2b, b8bc1ce2 on the unit's branch (base 687f14d4), cherry-picked onto main as 3d98a2d3, 43a1561c. -->

# Unit F7 report: the guards unit F2 narrowed are back at edges that leave no B undeclared beyond them (RV2-9), plus RV2-3 (2026-12-12)

## Branch and commits

Branch `worktree-agent-a9f0daa34ce81f625`, on base `687f14d4`. Nothing is pushed and `main` is untouched.

- `92bb8c2b` fix(elements): the declared guards f2 narrowed return to edges that leave no b undeclared beyond them. This holds all the code, test and doc changes, plus the probes and scan outputs.
- `b8bc1ce2` docs(history): unit f7's suite runs on its tree, the four files whole and green.

Evidence is in `docs/history/simplification_batch_s3_2026_12_12_evidence/F7/`:
- `probes/`: `f7_read.jl`, `run_f7.sh`, `launch.sh`, `red_first.sh`, `suites.sh`, `excerpt.sh`.
- `out/`: `scan_*`, `rows_new_*`, `red_first_base687.out`, `green_extracted.out`, `suite_*_excerpt.out`.

Full suite logs are in `result/simplification_batch_s3_2026_12_12/F7/`. No `report.md` was written (the harness refuses it); this message is the report.

## Method

The probe `f7_read.jl` reads each instance with `_rounding_read` at N = 2000, every turn up to its survival turns, with `witness=true`. Most scans ran on the CPU arm; the strong beam ran on both arms with CUDA active. The ratio reported is d / (C_A max(envX, 1)).

Only some of the 20 scan logs were read with the base's src. The 15 started first (pitch, translation, skew, steps64/steps32, the first two roundness logs, the RV2 cases at N = 2000) read the base `687f14d4`. Five started after F7's src edits had begun: `scan_bigbeam_*`, `scan_solpatch_*` and `scan_roundness2.out` carry "src/ modified" in their headers. The readings themselves do not depend on the tree's declarations; only the declared/bounded columns do.

The edge rule applied: keep the base's edge unless a dense scan shows every instance beyond a narrower edge at most about 0.8.

## Each guard's edge

**1. Pitched frame: any pitch sine above 0, up to 10 mrad.**
- F2 had set 0.1 mrad; the base edge is restored.
- In Float64, a 3 m quadrupole (k1 0.5, pitched in x and y) reads z at 5.3 / 7.1 / 5.8 / 6.0 / 8.3 times the bound at pitch 1e-7 / 1e-6 / 5e-6 / 3e-5 / 7e-5. So no lower edge holds.
- A 2 m sextupole at 5e-5 reads 2.71; a 3 m sextupole (k2 20) at 5e-5 reads 621 ulps.
- Float32 reads at most 1.58 (z) at 9.9e-5, in `scan_pitch_Float32.out`.
- Factor: the bound 8192 is 13× the largest reading below 0.1 mrad (621 ulps).
- `_DECLARED_PITCH_MIN` is removed.

**2. Translation: offsets above 0.1 mm.**
- F2 had set 0.5 mm; the base edge is restored.
- From 0.02 to 0.1 mm, six long or strong magnets read A in both precisions, at most 0.24.
- The 0.5 m octupole (k3 300) at 0.45 mm reads 1.02 in Float32 at N = 2000.
- Factor: the bound 4096 is 53× that octupole's 77.6 ulps.

**3. Drift-kick content: any content beyond the dipole and a normal gradient, at either integrator order.**
- This is the base guard, `_dk_kick_extra_content > 0`. F2 had narrowed it to skew content above 0.03 at order 4.
- Under Forest-Ruth, skew content reads B from k1s 0.01 (1.33 in Float32 on a 2 m, 0.5 rad body) and up to 1.70 at k1s 0.025. The B is not monotonic in length.
- A normal sextupole at order 4 grows with k2: 0.18, then 0.42, then 0.82 at k2 50.
- Order 2 reads at most 0.37 (24 ulps); a skew dipole reads 0.22, a skew sextupole 0.19, an octupole 0.15.
- Factor: what this guard declares at order 2 sits 85× / 43× under the bounds 2048 / 1024.

**4. Many steps: from 32 steps in Float64, from 20 in Float32.**
- F2 had set 64 / 24; the base was 32 / 32.
- Float64: RV2's 1 m body reads B at nst 50, 52, 56, 58, 60, and A at 54 and 62. Below 32, five bodies of 2–3 m read at most 0.90 (nst 20 to 31).
- Float32, which differs from the brief: F2's 24 also leaves a B beyond it. The 1 m, 0.1 rad body reads 1.27 at nst 22 and 1.05 at nst 23. At nst 12 to 20, six bodies read at most 0.85. So the Float32 edge is 20.
- Factor: the Float64 bound 4096 is 27× the largest reading inside (151 ulps at nst 56).

**5. Near-round strong beam: eta below 0.2.**
- F2 had set 0.08; the base edge is restored.
- Five beams were scanned densely from eta 0.08 to 0.2 on both arms: round at IP, with alpha, x-py coupled, 3 slices with alpha, chromatic drift.
- B at eta 0.1 (x-py 1.16, alpha 1.04) and at 0.12 and 0.13 (chromatic drift 1.09). The rest read A, up to 0.997 at eta 0.2.
- From 0.21 to 0.4 the same five beams read A, at most 0.994.
- Factor: the bound 1024 is 11× the largest reading (92.5 ulps).

**Kept from F2:** comparison in the op's own precision, per-cause and per-coordinate bounds, and the patch edge. The patch spot check passed: five long-offset patches near 1 mm read at most 0.65.

The solenoid spot check failed; see finding (3).

## Rows, witnesses, tests

**Instance set (both precisions, every row 3 turns, no new pins):**
- Added RV2's cases as rows marked "(RV2-9)": the 3 m quadrupole, the 2 m sextupole, the 0.45 mm octupole, the k1s 0.025 skew body, and eta 0.085.
- Added `added: dk body h 0.1 K0 h nst 56 o4`.
- Added a 2 m, 0.4 rad, k1 0.5 body at 18 steps, just under the Float32 edge 20, which reads A.
- "quadrupole x_pitch 0.05 mrad" replaces the row that was built on `_DECLARED_PITCH_MIN`.

**Witness table (`test/suite/common.jl`):** four regimes are re-pointed with new outside witnesses:
- pitched frame: "sext tilt"
- translation: "sextupole translated at the 0.0001 m edge"
- drift-kick content: "drift-kick body under Forest-Ruth, k1 1.0, nst 3 (R1-2)"
- near round: "strong beam elliptic"

The many-steps regime keeps its witnesses; only its key text changed (32 / 20).

**`elements_tracking.jl`, drift-kick declaration testset:** back on the content guard. It now also asserts that RV2's skew body, a 2 m body at k1s 0.01, a k2 50 sextupole, and an order-2 skew body are declared in both precisions.

**`rounding_float64.jl`:** a new structural testset (19 assertions): RV2's instances plus the 1e-7 pitch, the 3 m body at nst 40, the 1 m body at nst 22 in Float32, the coupled beam at eta 0.1, and the edge constants.

**Blast radius** (found by grepping the constants, F2's edge values and the regime strings in src/, test/, validation/):
- the witness table
- the drift-kick testset
- the set's edge rows
- the merge testset, unchanged (the faced bend's y bound stays the translation's)
- `docs/theory/lattice_hamiltonian_and_conventions.md`, updated

The validation scripts read only `d.regime` and the members, so they are unaffected.

## Red first and green

| run | testset | result |
|---|---|---|
| base `687f14d4` src, this tree's tests (`out/red_first_base687.out`) | new testset | 0 pass, 19 fail |
| same | drift-kick testset | 46 pass, 13 fail, 1 error |
| this tree (`out/green_extracted.out`) | new testset | 19/19 |
| same | drift-kick testset | 60/60 |

RV2's cases on the base (`out/scan_rv2_*`), as multiples of the bound:

| case | N = 2000 | N = 400 |
|---|---|---|
| 3 m quadrupole, pitched | 8.32 | 8.33 |
| 2 m sextupole, pitched | 2.71 | 2.69 |
| eta 0.085 | 1.13 | 1.04 |
| skew body, Float64 / Float32 | 1.17 / 1.28 | 1.24 / 1.14 |
| octupole 0.45 mm, Float32 | 1.02 | 0.78 |
| 1 m body, nst 50 to 62 | B at 5 of 7 | B at 6 of 7 |

On this tree, the new and moved rows read at N = 400 on both arms (`out/rows_new_*`): 15 per precision, 0 red.

## Moved pins and bounds

No bound and no turn pin moved. The declared-bounds tripwire is green in both precisions. For example, in Float32 the many-steps cpu-cuda bound is 4096 against a rule of 2048.

## Suite runs on 92bb8c2b

All runs: CUDA active, NUMA node 1, four threads. Units are testset units.

| run | result | units | exactly-once violations | minutes |
|---|---|---|---|---|
| only=rounding_float64, whole | 3480 pass, 0 fail | 11 (+ core 26 / 406 pass; 37 expected) | 0 | 22.7 |
| only=rounding_float32, whole | 3346 pass | 6 (32 expected) | 0 | 20.9 |
| only=elements_tracking | 8042 pass | 134 (160 expected) | 0 | 22.2 |
| only=core | 406 pass | 26 | 0 | 4.8 |

## RV2-3 (doc only)

`docs/theory/near_round_bassetti_erskine_switch.md` section 7 now says:
- what the effective factor is measured on: the validation sweep's elliptical-side outer response error × eta_1 / eps;
- the current values: 40.53 (Float64) and 2.945 (Float32), versus 61.937 and 4.948 before;
- the outer errors: 2.04e-11 / 8.79e-6 on the elliptical side, 4.56e-11 / 3.39e-5 on the series side;
- that the table's last column is the derivation's estimate, not a measurement;
- that in Float32 the balance would put the edge at 0.78 of its place, but halving the factor measured worse;
- that the Float64 factor measures the truncation of Johnson's continued fraction: with one more term it reads 3.84 (RV2-1, a separate lead; the calibration is not changed).

## What did not run

- The full gate.
- One-thread runs. No concurrency surface was touched.
- The backend-consistency, triage, and near-round validation scripts.
- RV2's eight synthetic cross-checks.
- Scans at Float64 nst 21 and the Float32 edge row at nst 20. The edge 20 is declared; nst 20 itself read 0.83 in the scan.

## Findings, not fixed

Each reproduces with `probes/f7_read.jl <T> 2000 <cpu|both> <scan>`.

1. **A translated strong quadrupole exceeds the translation bound** (scan `translation`). A 2.5 m quadrupole (k1 2.5, nst 8, order 4) offset 0.45 mm in x and y passes X: it reads 0.83 of C_A max(envX, 1), with envX near 400. Its absolute readings are y 20870 ulps (Float64) and 5351 (Float32). Now that 0.1 mm declares it, that is beyond the translation's 4096. On F2's tree the same magnet is already declared, and so beyond its bound, from 0.5 mm, and on `df4f7f0` from 0.1 mm. The declared exact bound is absolute, while X scales with envX. It is not a set row today. I did not raise the bound.

2. **A wide Float64 strong beam reads B outside every declaration** (scan `bigbeam`). Setup: a 1 mm beam with kbb 1e-4, the reader's particles at about 0.1 sigma. It reads B at every eta tried, from 0.01 to 0.8: 31.9 / 14.6 / 10.9 / 7.0 / 6.8 / 4.4 / 3.0 of the bound, on px, y, py and pz. Inside the guard, py reads 2382 at eta 0.01 and 1425 at 0.05, against the 1024 bound. kbb 1e-6 behaves the same; kbb 1e-8 is B only at eta 0.1 or below. Float32 reads at most 0.09. This looks like the near-axis Faddeeva difference, and it predates every unit here.

3. **F2's solenoid band leaves a B outside it, on coordinates it does not bound** (scan `solenoid`). A 4 m solenoid with kn (0, 0.2) and nst 2:
   - Float64: B at 3.25 / 3.3 / 3.5 rad per step (1.05 / 1.13 / 1.29), on x, px, y and py.
   - Float32: B from 2.9 rad up (1.09 to 1.34), on x, y and py.

   x and y are not coordinates of the solenoid cause. A 6 m solenoid without kn reads A everywhere (at most 0.67). Restoring the base's "3.0 and up" would not cover x, y, or 2.9 rad, so I left the band alone. This is close to RV2's line 606 (a Float32 solenoid at 2.0 rad reading y 1.05); F7's 4 m solenoid reads 0.82 at 2.0 rad.

4. **The Float32 many-steps edge 20 has little margin.** Below it, readings reach 0.85 at nst 16; above it, nst 23 reads 0.99 on a 3 m body.

## For the coordinator

These now state F2's edges and are stale (I did not edit ledger or coordinator lines):
- the "as landed" line in `docs/design/rounding_simplification.md` ("the near-round strong beam at eta < 0.08");
- `docs/todo.md` rows 27, 31 and 34, which quote F2's guards.

The regime strings changed back to the base's for four causes (pitched frame, translation, drift-kick content, near round); the many-steps one now reads "32 or more ..., 20 or more in Float32". Any record quoting F2's strings should be updated.

No gate ran: the session's full gate covers it before the push.

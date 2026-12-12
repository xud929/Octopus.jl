<!-- Unit F2's final report, saved by the coordinator from its final message (2026-12-12; the harness refused the unit's own write). Commits 1782a0b, a0fca9f, 3997243, fast-forwarded onto main. -->

# Unit F2 report: the declared classes' bounds, guards and witnesses (2026-12-12)

The harness would not let me write `report.md` (subagent report files are refused), so this message is the report. Please save it beside `docs/history/simplification_batch_s3_2026_12_12_evidence/F2/`. The evidence there is committed.

## Branch and commits

Branch `worktree-agent-a2229ba48ab568d36`, rebased on `main` `9c6fba8` (F4 and F5 had landed). The rebase was clean, and F4's `_rounding_turns_problems` is empty in both precisions.

- `1782a0b` fix(elements): the declared classes' guards at their measured onsets, their bounds by the census's rule, merged per coordinate. All the code and test changes.
- `a0fca9f` docs(theory): one paragraph of `lattice_hamiltonian_and_conventions.md` brought to the new guards and bounds. It is separate from F5's paragraph.
- `3997243` docs(history): the evidence (`probes/`, `out/`).

## Small changes in other units' files (for your cherry-pick)

- **`src/contracts/rounding_reader.jl`, F1's judging half:** the walk now reads `_declared_for`, and three `db = ...` lines now read the bound per coordinate.
- **`test/suite/common.jl`, F1's `rounding_suite_judge`:** one added line keeps each reading in `_ROUNDING_SUITE_READS` for the new bounds tripwire.
- **`test/suite/rounding_float64.jl`, F1's red-witness testset:** the hand-copied list of seven todo titles is removed.

## What changed

1. **Base re-read, the first output.** `out/base_declared_*` and the table `out/bounds_base.out`.
   - The read covers `df4f7f0` (an archive copy), 400 and 2000 particles, both precisions and arms, turns 1 to 3.
   - It reproduces RV's two wide bounds:
     - The near-round Float64 bound is 8192; the rule gives 1024 (worst 145.6 ulps).
     - The skew body's Float32 bound is 2048; the rule gives 1024 (worst 231 ulps).
   - The other "LOOSE" groups on the base are merged groups. Their readings belong to another cause.

2. **RV-3, per the owner's answer 2.**
   - Near-round Float64 exact bound: 8192 -> 1024.
   - Skew body Float32 exact bound: 2048 -> 1024.
   - The near-round witness (round at IP, alpha) reads 1.03 and stays declared; its `why` says so.
   - On my tree (`out/bounds_new.out`, per cause and per coordinate) every bound now equals the rule. Two of them come from readings shared between causes:
     - The misaligned curved element keeps 8192 for the x of the roll-only bend (1191 ulps, shared with the pitched frame). Its own-only worst is 213.5.
     - The Float32 face cause's 1024 comes from its z (132.9, shared).

3. **RV-4 and small observations (3) to (6): the guards.** Every guard now compares in the op's own precision. The ratio is the worst distance from exact over C_A max(envX, 1); above 1 is a B.

   | declaration | before | after | measured ratio |
   |---|---|---|---|
   | quarter turn | ≥ 1.56, compared in Float64 | kept at 1.56, compared in T | Plain bend A up to 1.570, B from 1.5705. A stepped body with k1 0.1 is already B at 1.56 (1.01 to 1.66), so the onset moves with the parameters; edge kept. The edge row's factor is 11,400. Float32 at 1.56 is now inside (obs. 4). |
   | drift-kick skew | any content beyond dipole and normal gradient | skew content \|ks[n≥2]\| > 0.03, order 4 only | k1s 0.03 A (≤ 0.92); k1s 0.1 B (1.04 to 1.65). Normal sextupole up to k2 50 A (≤ 0.23); skew dipole A; order 2 A. |
   | many steps | nst ≥ 32 | ≥ 64 in Float64, ≥ 24 in Float32 | Float64: nst 48 A (≤ 0.94), 64 B. Float32: 16 A (≤ 0.85), 24 B (1.10 to 1.51); on the base this body was B and undeclared. |
   | pitched frame | pitch sine in (0, 10 mrad] | (0.1 mrad, 10 mrad] | 0.1 mrad A (≤ 0.80). 0.2 mrad is B on a 1 m sextupole (≤ 1.56) and A on a 0.25 m one, so the edge sits below. The rounding pitch from a Float32 x_offset is now outside (obs. 3). |
   | translation | offset > 0.1 mm | > 0.5 mm | 0.5 mm A (≤ 0.59); 1 mm reads 0.98 to 1.03; 2 mm B. |
   | misaligned curved | any offset or roll | kept | B from a 1e-6 rad roll and a 1e-7 m offset; A at a 0.3 rad roll in Float64. The B comes and goes, so the guard is kept; factor 473 stated. |
   | near round | eta < 0.2 | eta < 0.08 | At 2000 particles: eta ≤ 0.05 B (1.16 to 2.04), 0.07 reads 0.98, 0.1 to 0.2 read 0.64 to 0.80. |
   | solenoid | step angle ≥ 3.0 | within 0.1 rad of pi | 3.05 reads 0.53; B from 3.1 to 3.15 (1.12 to 3.1); 3.3 reads 0.51 (obs. 5: the onset is now scanned). |
   | patch | offset > 0.1 mm and any angle | max offset × max angle > 1 mm | Products ≤ 5e-4 m A (≤ 0.29); 2e-3 m and above B (0.98 to 1.19) (obs. 6). |

   The stale-declaration red witness "(5)" did not need to move: its row is still inside the kept guard and reads A (4.65 ulps).

4. **RV-13.**
   - A `DeclaredClass` now keeps its causes.
   - The bound on coordinate c (`_declared_exact(d, T, c)`, `_declared_cpu_cuda(d, T, c)`) is the larger bound among the causes that name c.
   - `_declared_for(d, T)` keeps only the causes that bound something in T.
   - The faced bend tilted 0.3 rad no longer names the Float32-only cause in Float64, and its y is bounded by 4096 instead of 8192.

5. **RV-8: the marker rows.**
   - **Replacements:** the ten marker rows now use a misaligned quadrupole. The line of markers is now a line of two zero-zeta crab dispersions, and the marker at 1 cm is a crab dispersion at 1 cm.
   - **U5's suggested carrier is unusable:** a misaligned zero-zeta crab dispersion reads red in the untouched check for an offset below the translation edge (x moved by 1 ulp).
   - **Edge rows added:** solenoid 3.0 and 3.3; patch 1 cm and 5 cm by 0.05 rad; nst 16, 24 and 48; eta 0.07; a 0.5 mm offset.
   - **Set size and turns:** the set grows from 274 to 284 rows per precision. Every new row runs 3 turns, so no F4 pins are needed.
   - **Magnet pitched just beyond 10 mrad:** it reads B in both precisions:

     | magnet | coordinate | Float64 (ulps) | Float32 (ulps) |
     |---|---|---|---|
     | 1 m sextupole | px | 1164 | 1126 |
     | 0.4 m quadrupole | py | 761 | 578 |

   - **Where that row lives:** not in the set, because every row there must read green. It is in `_rounding_declaration_beyond_rows`, and the declarations' testsets assert that it is undeclared and that X names its B. I did not widen the range. This is a finding for the row "Moderate cancellations the rounding triage found".

6. **RV-11, first two parts.**
   - The witness table's precisions are derived from the inside row's cause (`_declared_in` in each T).
   - The hand-copied title list is removed; the rows are checked per declaration in `rounding_suite_declarations`.
   - New: a declared-bounds tripwire, `rounding_suite_declared_bounds`. It requires each cause's bound to be at most twice the rule computed from the suite's own reading.

7. **Small observation (7).** When `docs/todo.md` is absent, `_todo_text` returns `nothing` and so does `_todo_open_rows`. The declarations' testsets then print the path and count one skip per declaration.

**Blast radius, found first:**
- **Changed:** `elements_tracking.jl`'s drift-kick declaration testset (re-pointed to the skew guard).
- **Unchanged and still valid:** the merge assertions in the constants testset; red witness (5).
- **API unchanged:** `validation/{lattice_magnet_fingerprint,rounding_triage,tracking_backend_consistency}.jl` read only `d.regime` and the members.

## Red first

- `out/red_first_base.out`: on `df4f7f0`, 16 of 17 assertions FAIL or ERROR. The one that passes is the control (a 0.2 mrad pitch inside).
- `out/red_first_new.out`: on my tree, 17 of 17 PASS.
- **Moved pins:** the two bounds above. No digest moved.

## Runs on the final tree `a0fca9f`

| run | result | units / violations | minutes |
|---|---|---|---|
| `only=rounding_float64`, whole | ok, 3314 pass, 0 fail | 10 units (+ core 26 units, 406 pass); 0 exactly-once violations | 21.9 |
| `only=rounding_float32`, whole | ok, 3255 pass | 6 units; 0 violations | 18.9 |
| `only=core` | ok, 406 pass | 26 units; 0 violations | 5.0 |
| `only=elements_tracking` | ok, 8022 pass | 132 units; 0 violations | 22.1 |
| extracted, before the rebase | merge 16/16, drift-kick declaration 55/55, Float64 declarations 81/81 | | 7.7 |

- In each rounding file the declarations testset reads 81/81 and no row of the set is red.
- Float64 witnesses, as multiples of C_A max(envX, 1):

  | declaration | witness |
  |---|---|
  | quarter turn | 89.1 |
  | many steps | 6.06 |
  | skew | 4.12 |
  | misaligned curved | 14.4 |
  | patch | 2.64 |
  | pitched | 13.9 |
  | solenoid | 3.1 |
  | near round | 1.03 |
  | translation | 9.32 |
  | damping | 1.42 |

- No gate ran; the session's full gate covers these commits.

## What did not run

- The full gate.
- The backend-consistency and triage validation scripts.
- The element contract's own `validate`.
- One-thread runs. No concurrency surface changed, and core's `Core.Box` sweep is green.
- My tree's Float64 400-particle declared re-read ran before I moved the translation edge from 1 mm to 0.5 mm. The final suite run reads that N on the final tree.

## Findings, not fixed

Reproduce each with `probes/f2_read.jl <T> <N> scan:<name>`.

1. **Quarter-turn bound exceeded inside its guard.** A stepped body with a kick at 1.5705 rad per step (`SBendSpec(L=1.0, h=6.282, b0=6.282, k1=0.1, nst=2)`, scan `quarter`) reads 1.87e5 / 2.69e5 ulps in Float64 and 2.29e5 / 3.58e5 in Float32 (400 / 2000 particles), against bounds of 65536 / 32768.
2. **Solenoid bound exceeded inside its guard.** `SolenoidSpec(L=0.8, ks=15.7, kn=(0.0, 0.2), nst=2)` (scan `solenoid`) reads px 1572 (Float64) and 2685 (Float32) against 1024. At 3.0 rad per step, in Float32, its x reads B, and x is a coordinate the declaration does not bound.
3. **G fails inside the pitched frame.** A 0.25 m sextupole pitched by 10 mrad (scan `pitch`) reads 757 ulps CPU against CUDA at one turn and 1250 at two, with envT 0. The declaration bounds no CPU-against-CUDA.
4. **Pitch sine versus pitch.** On the base, the row "marker y_pitch beyond the 10 mrad edge" was actually inside the edge, because the sine of 0.01 (1 + 1e-6) is below 0.01. The new beyond rows use asin(0.01) (1 + 1e-4).
5. **The Float32 face cause never binds.** It is only reached together with the misaligned curved element, whose 8192 bounds the same z. Removing it is an owner's decision.
6. **Untouched-check reds on field-free carriers.** Any misaligned element whose exact map leaves x untouched reads red for an offset below 0.5 mm. This is a sibling of small observation (2).
7. **Design note sections 4.1 and 4.2** still state the old guards and bounds (for example eta 0.2). Those are yours to amend.
8. **Tripwire margin.** The quarter turn's Float64 bound, 65536, sits at exactly twice the suite's rule (32768, from 6228 ulps at 400 particles). The 2000-particle worst (8946) is what sets it.

## Evidence

`docs/history/simplification_batch_s3_2026_12_12_evidence/F2/`. The raw scans are under `result/simplification_batch_s3_2026_12_12/F2/`.
- **`out/`:**
  - `base_declared_*`, `new_declared_*`
  - `bounds_base.out`, `bounds_new.out`
  - `summary_base_scan_*`
  - `new_beyond_*`, `new_newrows_*`
  - `red_first_*`
  - `suite_*.out`
  - `extracted_three_testsets.out`
- **`probes/`:**
  - `f2_read.jl`, `f2_summary.py`, `f2_bounds.py`, `f2_guards.jl`, `f2_red_first.jl`
  - `run_read.sh`, `run_red_first.sh`, `collect.sh`

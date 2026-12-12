<!-- Unit F4's final report, saved by the coordinator from its final message (2026-12-12; the harness refused the unit's own write). Commits 2fe320c, 79be284, 90c7709, b62f65f on the unit's branch, cherry-picked onto main as fbcf4e4, 11374c9, 2aa53f5, 8b6807e. -->

# Unit F4's report (the rounding simplification batch's third session, 2026-12-12)

All three items are done and committed. The final tree passes `only=rounding_float64`, `only=rounding_float32` and `only=core`, with CUDA active. No gate ran.

**Branch:** `worktree-agent-a225c77e58e95337f`, built on `df4f7f0`.

**main moved:** local `main` is now at `b576193`. None of its commits touch my four files (`git diff --stat df4f7f0 main` over them is empty), so I did not rebase.

**The report file:** the harness refused to let me write `report.md`, as the second session's lesson predicts. This message is the report; please save it as `docs/history/simplification_batch_s3_2026_12_12_evidence/F4/report.md`.

| commit | subject |
|---|---|
| `2fe320c` | test(contracts): every rounding row's turns pinned, a shortened survival red by name (RV-14) |
| `79be284` | fix(contracts): the rounding set's drawing rows hold fixed stream ids, one instance in every build (RV-15) |
| `90c7709` | docs(history): the strong-beam kick fingerprint across unit u3, every moved line w(z)'s alone (small observation 8) |
| `b62f65f` | docs(history): unit f4's suite runs on its final tree, both rounding files and core green |

**Files changed:**
- `src/contracts/rounding_reader.jl`, only the parts F4 owns: `_rounding_survival_turns`, new tables and a check beside `_rounding_instances`, the six drawing rows' `rng_id`, the end of `_rounding_instances`, its docstring.
- `test/suite/common.jl`: `rounding_suite_labels` changed, `rounding_suite_turns` added.
- `test/suite/rounding_float64.jl` and `rounding_float32.jl`: the label-filter testset retitled, and a new turns testset at each file's end.

No other unit's file was edited. Evidence is under `docs/history/simplification_batch_s3_2026_12_12_evidence/F4/{probes,out}/`.

## 1. RV-14: every row's turns pinned (`2fe320c`)

- **The table:** `_ROUNDING_ROW_TURNS`, keyed by label beside `_rounding_instances`, lists the 14 rows whose turns are not 3. The values are the same in both precisions. Any row not listed runs 3 turns.
  - At 1 turn: the five lines holding an accelerating cavity, and `drift-kick body, 0.5 rad per body step`.
  - At 2 turns: the backend script's composed line (its stated 2), the two Forest-Ruth pure dipoles at and beyond the 1.2 rad per pass edge, the order-2 survival-edge row, and the four strong long magnets.
- **The check:** the turns are still derived as before. `_rounding_turns_problems` compares each built row with its pin, and for a whole build also flags table labels the set no longer holds. `_rounding_instances` then throws one error naming every moved row: `"<label>" pinned at P turns, derived D`.
- **The test hook:** `_rounding_survival_turns` now reads the survival check through `_ROUNDING_SURVIVAL`, a ScopedValue holding `_lattice_survives`, so a test can swap in a shortened or lengthened check. No row's call changed, so F2's rows are untouched.
- **Red first:**
  - Probe `probes/f4_shorten.jl` adds a method of `_lattice_survives` for the long straight quadrupole's compiled type that returns Inf from pass 2.
  - On `df4f7f0` the row builds green with turns 1, moved silently from 2, in both precisions (`out/shorten_base_df4f7f0.out`).
  - On my tree both precisions refuse the build, naming `"added: strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8" pinned at 2 turns, derived 1` (`out/shorten_f4.out`).
  - The new testset, extracted on a `git archive` copy of `df4f7f0` with my test files (the missing names supplied by `probes/red_prelude.jl`): 279 passed, 3 failed — the three `@test_throws`. Output in `out/red_extracted_base_float64.out`.
  - On my tree: 282 of 282 per precision (`out/green_extracted_f4.out`).
- **What the new testset covers:**
  - A survival cut one pass short is refused by name on the long quadrupole (pinned 2) and on `class point: quadrupole` (pinned 3).
  - A survival that never fails is refused on the long quadrupole (pinned 2, derived 3).
  - Rows capped by their stated turns (the composed line) or by a single pass (an accelerating cavity) keep their pins.
- **Readers of a row's turns** (all values unchanged; a moved row now throws when they build the set):
  - `common.jl`'s judge (`inst.turns >= 1`).
  - F1's constants testset (long quadrupole at 2).
  - `elements_tracking.jl`'s FX1 survival testset, which calls `_rounding_survival_turns` directly with the default survival.
  - `validation/rounding_triage.jl` (`row.turns`) and `validation/tracking_backend_consistency.jl` (`inst.turns`).

## 2. RV-15: the drawing rows' fixed stream ids (`79be284`)

- **The table:** `_ROUNDING_STREAM_IDS` gives the six rows fixed ids `0x726f756e64000001` to `…06` ("round" in ASCII in the top five bytes):
  - `rf modulated` and `crab modulated` (WhiteNoise, class `:turn_rule`);
  - `radiation exciting`, `radiation exciting in maps`, `radiation damping in maps`, `radiation neither` (LumpedRadSpec, class `:lumped_radiation`).
- **Claimed or unheld:** each id is claimed at construction through the existing `claim_rng_id!`, which stays silent when the same class claims it again on a rebuild. Before the claim nothing holds it: the band is about 8.2e18 above the automatic counter, and grep finds no other site in `src/` or `test/` using it.
- **What it replaces:** `fresh_id()` (`_unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000)`) for the two rules, and the radiation rows' automatic ids. A stale stream-id label is also refused.
- **Test (`rounding_suite_labels`):**
  - All 274 rows per precision built alone, plus a second whole build, compared with the judge's set on label, turns, arms, runtime label, aperture and the printed `_line_key`.
  - The six previously named labels built together.
  - Each drawing id is claimed in the registry by its own class only, with no automatic assignment before it, and appears in its row's compiled line.
- **Red first:**
  - On the base, 1101 passed and 13 failed: the six drawing rows built alone, the same six in the second build, and the empty id table (`out/red_extracted_base_float64.out`).
  - Base audit (`out/set_audit_base_df4f7f0.out`): 268 of 274 rows equal between two whole builds and 268 of 274 equal when built alone, in both precisions. All six rows differ alone here; RV's probe had seen five.
  - After the fix (`out/set_audit_f4.out`): 274 of 274 in every comparison and precision. Testset: 1126 of 1126 per precision.
- **Cost in the suite:** a second whole build takes 0.1 s and all 274 rows alone 4.4 to 6.4 s per precision; the first build is the judge's and is cached.
- **Readers of these rows:** none reads ids or draws by value. They are the judge, F2's declaration witnesses, F3's widening testset, and the backend script's per-instance arm. `turn_modulation.jl` does not build the instance set, so I did not run it.

## 3. The kick fingerprint across U3 (`90c7709`)

- **Every line moves:** all ten `BR` lines differ between `41d30e9` and `df4f7f0`, and on each tree the two loop copies agree. Every configuration is an elliptic beam (115 by 13 um) whose kick evaluates w(z).
- **Every move is U3's w(z):** on `df4f7f0`, putting the host's Float32/Float64 `faddeeva_w` back to `erfcx(-im z)` reproduces all ten of `41d30e9`'s lines bit for bit. That is 0 of 4000 particles moved in every configuration and loop copy, with equal luminosities.
  - So nothing moved outside U3's change. f431b28 and 67a8532 move no kick bit, and U5's commits are already in `41d30e9`.

Largest change relative to the coordinate's scale (in ulps of that scale), and the luminosity's relative change:

| configuration | largest | coordinate (ulps) | luminosity |
|---|---|---|---|
| thin hirata angled | 3.68e-15 | pz (24) | 0 |
| thin coupled exact | 1.57e-12 | x, y, z (7.1e3, 1.1e4, 7.6e3); momenta at most 191 | 2.16e-16 |
| gsb hirata angled | 8.84e-14 | py (624) | 5.05e-14 |
| gsb chromatic | 4.74e-14 | py (370) | 5.46e-14 |
| gsb exact | 1.06e-14 | pz (83) | 4.84e-14 |
| gsb exact coupled | 9.34e-15 | pz (67) | 5.15e-15 |
| gsb 6x6 covariance hirata | 1.74e-14 | pz (142) | 4.68e-15 |
| gsb unsafe paraxial-frozen | 7.45e-14 | py (520) | 1.29e-14 |
| gsb unsafe chromatic-frozen | 1.43e-13 | py (1.22e3) | 6.78e-14 |
| gsb hirata hvoffset | 1.22e-14 | py (103) | 2.53e-15 |

- **The outlier:** in `thin coupled exact`, kbb 1e-4 on a 13 um beam gives momenta of order 1 (median |px| 0.98). The exact virtual drift carries particle 250 to x = 4.05 m, so a 1e-14 change in its momenta shows as 1.57e-12 of x's scale (`out/fp_outlier_thin_coupled_exact.out`). That is the configuration amplifying the change, not a new cause.
- **Files in `out/`:** both trees' `BR` lines are `fingerprint_41d30e9.out` and `fingerprint_df4f7f0.out`; the dump logs are `fp_dump_*.out`, the comparisons `fp_compare_*.out`. The 3.8 MB dumps stay in `result/simplification_batch_s3_2026_12_12/F4/`.
- **Tree note:** the `df4f7f0` dumps ran while this worktree held my uncommitted reader edits. Those edits contain no kick code, and the dumps' digests equal the script's own `df4f7f0` run.

## Checks on the final tree (`90c7709`; CPU on NUMA node 1, 4 threads, CUDA active, GPU shared with other units)

| run | units | passed | failed / errored | minutes | exactly-once violations |
|---|---|---|---|---|---|
| `only=rounding_float64`: rounding_float64.jl | 9 | 3167 | 0 / 0 | 20.4 (judge 14.29 for 274 instances) | 0 of 35 expected (with core.jl) |
| `only=rounding_float64`: core.jl beside it | 26 | 406 | 0 / 0 | 5.1 | — |
| `only=rounding_float32`: rounding_float32.jl | 6 | 3117 | 0 / 0 | 18.6 (judge 14.53) | 0 of 32 expected (with core.jl) |
| `only=rounding_float32`: core.jl beside it | 26 | 406 | 0 / 0 | 5.2 | — |
| `only=core` | 26 | 406 | 0 / 0 | 5.3 | 0 |

The outputs are `out/suite_rounding_float64.out`, `out/suite_rounding_float32.out` and `out/suite_core.out`.

**Not run:**
- Every other suite file: each `only=` run lists the 28 or 29 files it skipped.
- `turn_modulation.jl`: the stream-id change does not reach it.
- No gate; the session's full gate covers these commits before the push.
- No CUDA-reachable or concurrent code changed (host-side build code only), so no device-IR or thread-count check applies. The Core.Box sweep in `core.jl` is green.

## Moved pins or digests

None in the suite. The fingerprint script stores no digests; its `BR` lines move as accounted for in section 3.

## Neighbour audit and things worth knowing

- **Same id convention in Contracts.jl:** `src/contracts/Contracts.jl` still uses the counter-relative id (lines 1133, 1391, 1395, 1431, 1435) for the particle-tune effectiveness trials and the artifact fixtures' WhiteNoise and BPMObserver. Each is judged within one run (two trials meant to differ, a file against its memory twin), so a build-dependent id is not a defect there. That is F3's file; I reported it and changed nothing.
- **`.log` files are git-ignored:** the fingerprint logs are committed as `.out`. The first cut of `90c7709` missed them and I amended it before building anything on it.
- **World age in probes:** a top-level `for` loop runs in the world age it started in, so the shorten probe calls everything after its `@eval` through `invokelatest`.
- **Scratch:** the `git archive` copy of the base used for the red runs is in `result/simplification_batch_s3_2026_12_12/F4/base_tree/` (git-ignored) and can be deleted.

No gate ran: the session's full gate covers it before the push.

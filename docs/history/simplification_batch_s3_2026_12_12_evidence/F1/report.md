<!-- Unit F1's final report, saved by the coordinator from its final message (2026-12-12; the harness refused the unit's own write). Commits 9ceb52a..dc48685 on the unit's branch, rebased onto 4fde59f and fast-forwarded onto main. -->

# Unit F1 report: rounding simplification batch, session 3 (2026-12-12)

All six brief items are done and committed. Every final suite run is green with 0 exactly-once violations, and the triage's quick mode is green.

**Coordinator action needed:** the harness refused this unit's `report.md`, so please save this message as `docs/history/simplification_batch_s3_2026_12_12_evidence/F1/report.md`.

## Branch and commits
Branch `worktree-agent-a3a75963746a56c9d`, rebased onto main 4fde59f (F5, F4, F2 and F6 integrated). Working tree clean. Ten commits, 9ceb52a..dc48685:
1. **9ceb52a** `fix(contracts)`: RV-2, per-coordinate nudge verification.
2. **4d38bbc** `fix(track)`: RV-5, element-boundary scale over the survivors.
3. **47cdfbb** `refactor(contracts)`: RV-17, G through `_rounding_g` only; a one-sided loss stays red.
4. **69e37a8** `fix(contracts)`: RV-9/RV-12, nothing unjudged or unnamed.
5. **7608c10** `fix(contracts)`: RV-2b, the large step taken both ways.
6. **e2d37f4** `test(contracts)`: RV-7, a witness per suppressing branch.
7. **cee7b57** `refactor(contracts)`: RV-11 third part, one rule for the suite and the triage.
8. **c403476** `fix(validation)`: the triage prints CHECK per row and writes `reference_check` in its TSV.
9. **2f63865** `test(contracts)`: one stale comment in the constants testset fixed (comment only).
10. **dc48685** `docs(history)`: the final evidence.

Commit-body blemish: two bodies name pre-rebase ids. 7608c10 says "c635477" and c403476 says "6b18abd"; both mean today's 9ceb52a.

## What changed
**RV-2, the 256-bit reference's verification** (`_exact_reference_check`, src/contracts/rounding_reader.jl)
- Each input coordinate is nudged alone, on 16 particles the reference keeps, by 2^-180 one way and by ±2^-40 (central difference).
- Each output's response ratio must be 2^140 within 2^-20, wherever the small step's response is at least 2^32 above 2^-256 of the output's scale.
- A silent response, no kept particle, or no response above the floor is red: "a narrowed data path" or "nothing verified".
- The 512-bit gap check stays.
- The reader returns `reference_check`; the suite's judge prints it per instance as CHECK.
- `_verify_exact_reference` is kept for validation/lattice_magnet_fingerprint.jl.
- New constants, pinned in the constants testset: `_NUDGE_STEPS=(-180,-40)`, `_NUDGE_FLOOR=32`, `_NUDGE_TOLERANCE=2^-20`, `_NUDGE_PARTICLES=16`.

**RV-5, the element-boundary scale**
- `_ElementBoundaryScale` (src/track/Track.jl) keeps each particle's peak |c| (6×N).
- The hook `_record_element_boundary!` (phase6d_track.jl) raises each particle's peak from the one worker task whose stride holds it, with no reduction across tasks.
- The reader folds the peaks of the particles its reference keeps at the judged turn (`_element_boundary_scale`, `_rounding_kept`).

**RV-17, one implementation of G**
- The reader calls `_rounding_g` at each judged turn, passing `scale`, `member_run` and `nspecs`. `_rounding_g` now also returns `reason`, `cc` and `envT`.
- The member rule exists once: `_rounding_declared_of(ops, T, nspecs)`, with its sentence helpers.
- A particle lost on one backend only is red in G even where the ulps are not judged.
- F2's per-coordinate bounds are carried into it (`_declared_cpu_cuda(d, T, c)`).

**RV-9/RV-12, nothing passes unjudged or unnamed**
- Losses are attributed from the task's loss record; only particles an aperture stopped are exempt.
- A read with no kept particle at any turn is red ("nothing judged").
- The loss comparison with the reference runs outside X's branch.
- Every unjudged turn is named, and `:cpu` rows name "CPU against CUDA NOT RUN".
- The reader returns `losses`, `judged_turns` and `no_route`.

**RV-7, witnesses**
- Red-witness testset items (12)a–e cover: a line's declared member, a declared instance above its turns, category C, a declared no-route reason, and a beam killed whole.
- The category C witness is a thin RF cavity of strength 1e-2 at 100 THz, envX 2.1e4.
- The test kinds `RoundingNudgeKick` and `RoundingNoRouteKick` live in test/suite/common.jl.
- The routes tripwire now walks only Octopus's own `_no_exact_route` methods.

**RV-11 third part, one rule**
- `_rounding_verdict(r; row_turns)` is the only rule; the suite's judge and the triage both call it.
- A declared no-route reason is named, never red. Before, the suite read it red where the triage read it green.
- Witness (13) includes a source tripwire against a second copy of the rule.

**Files outside my ownership, each changed minimally:**
- Track.jl: the recorder struct and its two helpers, beside F2's `DeclaredClass`.
- `_rounding_instances` docstring: one line.
- validation/README.md: the verification paragraph.
- common.jl: the routes-tripwire filter.

## Red and green
Each item's red output on df4f7f0 (exported) and green output on its tree are under F1/out (*_red_base / *_red_f1, red_rv2_base, green_*):
- **RV-2:** a kick that reads x through Float64 verified on the base; here it is red, ratio inf, 16 of 112 responses silent.
- **RV-5:** on RV's aperture line the base scale was 9.998× (px) and 3.35× (py) the survivors'. A 200-ulp CUDA arm read 25 ulps (green) on the base and 200.3 ulps (red under G and X) here.
- **RV-17:** a CUDA arm losing all 400 particles, and a line member losing one, read "judged false, 0 violations" on the base; both are red here.
- **RV-9:**
  - (a) a lens loss beside an aperture: green on the base, red here.
  - (b) a 1 nm aperture: green with nothing judged on the base, red here.
  - (c) a line member's CUDA loss: comparison skipped on the base, compared and red here.
  - (d) phase-space reset turn 2: unnamed on the base, named here.

Extracted testsets on the rebased tree 503f993: constants 33/33 and red witnesses 68/68 (result/.../F1/green_rebased.out, not committed).

## Measurements
**Nudge census (out/f1_nudge_summary2.out), 274 rows per precision on df4f7f0, floor 32:**
- Genuine references: 96,070 responses per precision; largest |log2(ratio) − 140| is 1.06e-8 (Float64) and 2.15e-8 (Float32); 0 silent. The tolerance is 44× the worst reading.
- Three narrowed functions:
  - w(z): 25 of 25 rows reaching it caught.
  - `_asin_or_dead`: 4 of 4 caught.
  - `_ps_or_dead`: 190 of 193 caught. The 3 misses are benign: q ≈ 1e-9 in two chromatic drifts, and an output the narrowing never reaches.
- The smallest caught reading is 6.96e-5.

**Cost of the nudge:**
- Census: 83.8 / 85.2 s per precision for the whole set, against 27.8 / 29.4 s for the old check (+56 s per file).
- Judge time in the suite: 16.14 min (Float64) against 15.65 min on F2's a0fca9f; 15.82 min (Float32) against 14.84 min. Different load, so treat these as indicative.

**Cost of the recorder (RV-5):** case L at 32 cells 4.90 s on the base vs 4.28 s here; faces twin 5.70 vs 5.86 s. Within the host's load noise.

**Moved pins:** none. The only new pins are the four constants.

**Thread and worker invariance:**
- The constants testset holds the recorder's peaks and scale equal at 1 and at 4 workers, in a 4-thread process; it ran green inside rounding_float64.
- A `--threads=1` run was not done: there `min(4, nthreads)` makes both arms one worker, so it would test nothing new.
- The Core.Box tripwire is green in every core.jl run.

## Tests probing the changed acceptance semantics (all reached)
- the contract's G testset in elements_tracking.jl
- cuda.jl's readers through `rounding_g_on_runs`
- emittance_interface.jl's radiation element (extracted)
- the stored-design bend's device testset (extracted)
- validation/tracking_backend_consistency.jl, line arm and per-instance arm (read, not run)
- validation/lattice_cells.jl (read, not run)
- validation/lattice_magnet_fingerprint.jl (`_verify_exact_reference` kept)
- the suite's judge
- the triage

None of them reads a one-sided total loss or a loss beside a member.

## Suite and script runs (CPU on NUMA node 0, 4 threads, CUDA active, GPU shared)
Each `only=` run also ran core.jl ok (26 units, 406 passed, 4.8–5.0 min).

| Run | Tree | Result | Units | Passed | Minutes | Units expected / exactly-once violations |
|---|---|---|---|---|---|---|
| rounding_float64 | 503f993 (rebased on f2d2539) | ok | 10 | 3370 | 23.2 | 36 / 0 |
| rounding_float32 | 503f993 | ok | 6 | 3255 | 19.8 | 32 / 0 |
| elements_tracking | 503f993 | ok | 132 | 8022 | 22.8 | 158 / 0 |
| rounding_float32 | c403476 (rebased on 4fde59f) | ok | 6 | 3255 | 21.9 | 32 / 0 |
| cuda | c403476 | ok | 25 | 925 | 11.4 | 51 / 0 |

- On both trees: 284 CHECK lines per precision, none silent; worst |log2(ratio) − 140| is 1.1e-8 (Float64) and 2.1e-8 (Float32); worst 512-bit gap 1.3e-73.
- Triage quick mode on c403476: ROUNDING TRIAGE COMPLETE, 10 rows, A 10, every reference verified, reader green 10, red 0, 4.0 min.

## What did not run
- rounding_float64 and elements_tracking on c403476. Their last runs are on 503f993, which lacks only F6. **The coordinator said it would run the integrated tree itself.**
- No suite file read 2f63865's one-comment change.
- The triage's full mode.
- tracking_backend_consistency.jl, lattice_cells.jl and lattice_magnet_fingerprint.jl.
- emittance_interface.jl and strong_strong.jl as whole files.
- A 1-thread run (reason above).
- No gate.

## Surprises
1. **A one-sided large step mis-reads a phase-sensitive genuine map.** A genuine 256-bit thin crab cavity at 50 THz read 1.04e-6, above the tolerance, so it was flagged as narrowed. The central difference fixes it (7608c10): genuine reads are now ≤ 8.0e-11 on RF and crab cavities from 1 GHz to 100 THz. Reproduction: probes/f1_rv7_category_c.jl.
2. **Two runs were voided by HEAD or files moving under them.**
   - A commit made during the rounding_float64 run on 0516987: the accounting went red with "commit: parent 14740fd, worker 0516987".
   - The rebase onto f2d2539 during the elements_tracking run on 14740fd: 2 exactly-once violations. That run was discarded.
   - Lesson: never commit or rebase while a suite run is going.
3. **A neighbour found, not fixed (F6 / strong_beam.jl scope).** `_near_round_moments_0_6` stops its q ≤ 2 series at 25 terms even in BigFloat.
   - Inside the 256-bit reference of "a round strong beam between drifts (cuda.jl sub-line)", 715 of 1200 calls have q ≤ 2. There, m1 is 4.7e-19 (2^-60.9) from the closed form.
   - The other round rows are at 2^-214 to 2^-254.
   - The nudge and the 512-bit run cannot see a smooth truncation. At this size it is 2^-9 of one Float64 ulp, so no reading moves.
   - Reproduction: probes/f1_round_series.jl (out/f1_round_series.out). This could become a todo row.
4. **Cosmetic:** the reader's number formatting prints values like 1.2999999999999999e-73.

## Ledger rows the coordinator can close or open
- Close "The 256-bit reference's verification cannot see a data path narrowed in code" (RV-2).
- From "The simplification batch's first review pass: its Minor and Note leads", close RV-5, RV-7, RV-9, RV-12, RV-17 and RV-11's third part.
- Open a row for finding 3 if wanted.

Evidence is in `docs/history/simplification_batch_s3_2026_12_12_evidence/F1/{probes,out}/`; whole logs are under `result/simplification_batch_s3_2026_12_12/F1/`.

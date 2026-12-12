# Reviewer RV report: the simplification batch's first review pass (saved by the coordinator from the reviewer's final message, 2026-12-12)

The leads in full, with every reproduction, are `../RV/RV_leads.md`. Branch `worktree-agent-a6f912d245c9a6f2a`, rebased
onto `main` `532849c`, five evidence-only commits fast-forwarded to `main` (`5597d10`, `f706d4d`, `b5c2140`, `c93ca78`,
`aa7006d`). 3 Major, 7 Minor, 7 Note; one Major (RV-1) fixed on `main` by `f57d577` before the pass ended. Sound, re-verified:
U1b's contract G, the large-step warning on every compile route (its memo on 8 tasks, 384 fresh compiles), UF's faces,
the widening through T on every spec instance of the set (270, none unrounded), the reader's thread-count invariance
(26 of 26 hashes at 1 and 4 threads), the CUDA arm on the device (271 of 272 rows per precision record a launch; the
remaining one the phase-space reset), every declared instance within its bounds at N = 2000 on both arms (56 Float64, 38
Float32, 0 red), the declarations' witnesses beyond C_A(P) max(envX, 1).

| id | severity | one line | unit |
|---|---|---|---|
| RV-1 | Major | both rounding files red on `283465a` (`11 >= 12`; fixed by `f57d577`), `rounding_float64.jl` skipping three testsets; the same early stop hid 81 of 156 `elements_tracking.jl` units from U5 to U1b (82 of 83 pass extracted) | U3 / U1a / U5 |
| RV-2 | Major | `_verify_exact_reference` cannot see a data path narrowed in code: X passes a 53,600-ulp arm defect as 6.78 ulps | U2 / U1a |
| RV-3 | Major | the near-round exact bound 8192 is 8 times the census's rule on this tree (worst 145.6 -> 1024), its witness at 1.03; the skew body's Float32 bound 2 times the rule after U5 (231 -> 1024, declared 2048) | U1a / U3 / U5 |
| RV-4 | Minor | seven of eleven declarations hold inside instances that read A (5.8 to 64 ulps): a guard broader than its B hides a future B at 97 to 11,400 times the reading | U1a |
| RV-5 | Minor | the element-boundary scale counts particles a later element loses: a 300-ulp CUDA defect reads 37.5 ulps (X passes, G catches it by 17 %) | U1a |
| RV-6 | Minor | the widening through T misses `SpectralNoise` tables and knob expressions (up to 5.3e-8 relative); the leaf check is blind to both | U2 |
| RV-7 | Minor | five suppressing reader branches reached by no instance and no testset; four driven here behave as the note says, category C not reached | U1a |
| RV-8 | Minor | ten marker rows per precision now the bare marker; no magnet row above the 10 mrad pitch edge (persists after U1b) | U1a / U5 |
| RV-14 | Minor | the rows' turns derived from the survival check and pinned nowhere (14 rows below 3 turns): a shortened survival lowers a row's turns silently | U1a |
| RV-15 | Minor | six drawing rows take their stream id from the process counter: two whole builds in one process differ on them, and 5 built alone through `labels=` differ from the whole set | U1b (ids pre-existing) |
| RV-9 | Note | the aperture exemption is per instance (a beam killed whole reads green with nothing judged); a line with a declared member skips X's loss comparison | U1a |
| RV-10 | Note | compile-time 256-bit design formation is threaded BigFloat outside `_with_exact_reference`; U6's 8-task test forms designs concurrently; not reproduced | U6 / U5 |
| RV-11 | Note | hand-copied lists with no tripwire: the witness precisions, the red-witness testset's 7 todo rows (one named by no declaration); the triage's copy of the suite's rule differs on a no-route reason | U1a / U1c |
| RV-12 | Note | a task-managed row's middle turns go unjudged and unnamed; a `:cpu` row's G not named NOT RUN | U1a |
| RV-13 | Note | `_merge_declared` bounds coordinates by a cause that does not act on them | U1a |
| RV-16 | Note | the backend script's per-instance arm passes NOT JUDGED for any reason | U1b |
| RV-17 | Note | G has two implementations (the reader's and `_rounding_g`) | U1b |

## The Major leads, in short (in full in `RV_leads.md`)
- **RV-1**: `test/suite/common.jl:486` asserted `length(regimes) >= 12`; `faa1774` removed the twelfth declaration. On
  `283465a` both files failed (16.8 / 16.7 min), the failing top-level testset ending the file: the reader's constants and
  scale hook (with its 1-vs-4-worker check), its red witnesses and the coverage tripwire never ran ("exactly-once
  violations: 3"); extracted they pass (31, 21, 1). U3's runs had stopped earlier, at the misaligned-marker rows, yet its
  report and `faa1774`'s message call the declarations' witness and outside rows green: that testset never ran there.
  The same pattern in `elements_tracking.jl` on `283465a`: failed after 27.0 min at the old measurement-point testset,
  "exactly-once violations: 81" of 156 (U5's, U6's and U7's testsets, UF's twins, the 256-bit pins among them); the 83
  later titles extracted (ForwardDiff from a scratch environment): 82 pass, the 83rd a runner limitation (a file-level
  `TRANSITION_NODES` constant). Direction: derive the floor (`!isempty` does); read the rounding files whole on the
  integrated tree; record "green" only for testsets the accounting says ran; keep a long judge testset from hiding later
  tripwires.
- **RV-2**: the leaf walk sees stored floats only; the nudge test is `moved < 2^-100` over every coordinate and particle
  together, so a narrowed term's zero response never surfaces under the identity part's response; the 512-bit run shares
  the narrowing. Witness (the 60 x 20 um elliptic beam, Float64, CPU, 400 particles, 1 turn): as is, verified, 0
  violations, px / py 7.36 / 11.8 ulps; the arm's w(z) degraded by 1e-11, verified, 4 violations, 53,600 / 44,400; the
  reference's BigFloat w(z) through the arm's Float64 function, **verified, 0 violations, 6.78 / 2.21**. Direction, tried:
  nudge one input coordinate at a time at 2^-180 and at 2^-40 and compare each output's response with the other's times
  2^140 (five genuine references, both precisions, 432 pairs each: |log2(ratio) - 140| <= 2.4e-10; narrowed: elliptic
  13.1, near round 10.6); print the nudge's and the 512-bit gap's numbers again.
- **RV-3**: `strong_beam.jl:1338-1349` declares `(8192, nothing)` on px, py, derived by U1a from 1029 ulps read with the
  device algorithm's class merged; U3 removed that class without re-deriving it. Over 17 near-round instances at N =
  2000, both arms, every turn to 3, the worst is 145.6 ulps (beyond the 0.01 eta edge, t3, px): the rule gives 1024. The
  witness "round at IP, alpha" reads 1.03 of C_A max(envX, 1) at N = 400 on `283465a` and on `main`. The skew body's
  Float32 bound is 2 times the rule. Every other bound equals the rule's (`out/rv_bounds.out`). Direction: re-derive
  both; decide with the owner whether a B at 1.03 to 1.75 of the bound stays declared; re-read every bound a kernel
  change moves.

## Runs (`jl-RV`, node 1, 4 threads, CUDA active, the GPU shared)

| run | tree | result | min |
|---|---|---|---|
| `only=rounding_float64` | `283465a` | failed (`11 >= 12`), 3 testsets not run | 16.8 |
| `only=rounding_float32` | `283465a` | failed (`11 >= 12`) | 16.7 |
| the three skipped testsets, extracted | `283465a` | 0 failed blocks | - |
| `only=elements_tracking` | `283465a` | failed; 49 units, 7385 passes, 4 failed; 81 not run | 27.0 |
| the 83 later testsets, extracted | `283465a` | 82 pass, 1 runner limitation | - |
| `only=rounding_float64` | `c93ca78` (`532849c` + evidence) | ok, 8 units, 1775 passes | 19.0 |
| `only=rounding_float32` | `c93ca78` | ok, 5 units, 1725 passes | 17.1 |

`core.jl` passed beside every run. On `main` the moved route tripwire takes 5.1 s and the widening testset 4.7 s.

## Not covered
The validation scripts (the backend script, the triage, the fingerprint) and `cuda_validation.jl`; suite files other
than the rounding files and `elements_tracking`; U1b's other `only=` runs (from its report); U6's and U7's grids and
rings, U2's 256-bit w(z) accuracy, device IR, any GPU timing; a deadlock reproduction for RV-10; a category C witness for
RV-7. Still applying on `main` after U1b: RV-8, RV-14; RV-2 to RV-7 and RV-9 to RV-13 cite code U1b did not change;
RV-15 to RV-17 are U1b's. `test/suite_minutes.tsv` stale (`elements_tracking` 15.3 against U1b's 22.0; the rounding
files 18.9 / 16.9 against 19.0 / 17.1).

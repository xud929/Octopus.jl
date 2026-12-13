## RV3 final report: the rounding simplification batch's fourth session, third review pass (2026-12-13, read-only)

The integrated tree is green on both rounding files with CUDA hidden. That tree is main `bc63cee7` (W, D and S landed); its source equals S's rebased head `999b8340` (empty `git diff --stat` over src, test, ext and validation). I found 20 leads: 0 Critical, 4 Major, 7 Minor, 9 Notes. All four Majors and all seven Minors were fixed on the units' branches before they landed. One Note, RV3-18, is still open.

**Where the evidence is:**
- Branch `worktree-agent-a3d7fbf5a56463f12`, HEAD `9285358a`, rebased onto main `bc63cee7`, never pushed.
- Leads file: `docs/history/simplification_batch_s4_2026_12_13_evidence/RV3/RV3_leads.md` (69 kB, under the size limit, `git diff --check` clean).
- Probes in `RV3/probes/` and outputs in `RV3/out/`; each output's first lines give the command, NUMA pinning, tree and GPU co-tenants.
- No file outside `RV3/` was edited.

**Integrated tree (`999b8340`, exported to /tmp outside any checkout, `CUDA_VISIBLE_DEVICES=`):**

| File | Passes | Failed | Units | Exactly-once violations | Time |
|---|---|---|---|---|---|
| rounding_float64 | 3751 | 0 | 38 | 0 | 21.0 min |
| rounding_float32 | 3542 | 0 | 32 | 0 | 17.2 min |

- Every base testset is still present. The set's judge grew from 1164 + 1 broken of 1165 to 1228 + 1 of 1229 per precision.
- Skips are named: "CPU against CUDA NOT RUN" 307 per precision, plus the declared CPU-against-CUDA bounds that cannot be read without CUDA.
- The base itself was run the same way as a baseline: green, 37 and 32 units.
- An earlier preview on my own hand merge failed only the driver's recorded-commit check. That was my setup: the tree sat inside the main checkout, `pw_commit` read that checkout's HEAD, and W landed mid-run. The final run was exported outside any checkout.

## Summary table

| id | severity | one line | unit |
|---|---|---|---|
| RV3-1 | Major, resolved before landing | The wide Float64 strong beam's documented limit (beyond the near-round range) was really the Float64 w's own error near the origin. With w correctly rounded, the witness at eta 0.3 reads 0.956 and every eta from 0.2 up reads A; the tree read 3.0 to 7.2. W added a Maclaurin series near the origin (`f6f610cf`). | W |
| RV3-2 | Major, resolved before landing | The pitched frame's CPU-against-CUDA bound (16384 at any pitch) hid a planted 4096-ulp device defect at 1e-6 pitch, which the base caught at 256. D scaled the bound by ulp(sin pitch) (`8ce7fa79`). | D |
| RV3-3 | Major, resolved before landing | F7's translated quadrupole loses 298 of 400 particles at its second turn, because the survival check read the bare magnet. D now tracks the placement wrap (`f3cdddb3`). | D |
| RV3-4 | Minor, resolved before landing | A translated strong magnet reads B on px and py, which the translation did not bound (pre-existing). D names them (`f3cdddb3`). | D |
| RV3-5 | Minor, resolved before landing | The kicked body's B starts below the documented edge. D's own 12.4-rad magnet, re-stepped, reads B at 0.565 / 0.388 / 0.311 rad per step, and more steps make it worse. D now states the limit by total angle and step count (`49e84d64`). | D |
| RV3-6 | Note, resolved | Two accuracy claims for the Float64 w fail on a wider grid: 2.61 eps on the fraction's own edge, and 4.47 ulps device against host at the 2e8 shortcut (`f6f610cf`). | W |
| RV3-7 | Note, resolved | The new tails row is declared, so it cannot see w's zone. The Faddeeva testset is the zone's real guard (`f6f610cf`). | W |
| RV3-8 | Note, resolved | The Float64 factor 8 was measured through W's w. With w correctly rounded the observed 3.32 falls to 2.50; 8 is sound. | W |
| RV3-9 | Note, resolved | A stale NFS file was committed as W's evidence; removed in `f6f610cf`. | W |
| RV3-10 | Minor, resolved before landing | The scaled translation bound had no live witness and the reader's scaled branch never ran. A synthetic-arm test drives it since `8b0be643`. | D |
| RV3-11 | Note, resolved | The ForwardDiff rule reads 8.6 / 20.4 eps on the \|z\| = 1 seam against the comment's 6.7 / 12.8 (`1b808792`). | S |
| RV3-12 | Major, resolved before landing | The member rule made G NOT JUDGED on every line holding a magnet pitched 6.1e-5 or more. D now floors the line's G instead (`8b0be643`). The base's sensitivity is back, and the real CUDA arm is green. | D |
| RV3-13 | Minor, resolved before landing | Narrowing the solenoid declaration to the plain solenoid (`b452b492`) left a multipole solenoid at nst 1 inside the pi band undeclared and red. Fixed in `4ca610d3`. | S |
| RV3-14 | Minor, resolved before landing | (pre-existing) The plain solenoid reads B undeclared at 3.25 and 3.26 rad, just past the band's upper edge. The band was widened in `4ca610d3`. | S |
| RV3-15 | Minor, resolved before landing | Widening the near-round cause for one wide row bounded x, y and pz of all 22 near-round rows at 2048, where X had held them near 65. W split the wide core into its own cause (`b265a55d`). | W |
| RV3-16 | Note, resolved | The eta 0.3 wide row had only 4% headroom to X's bound, and the series' "3.15 eps" claim reads 3.54 on a wider grid (`b265a55d`). | W |
| RV3-17 | Note, resolved | The band's bound of 16384, set by a 0.1 m solenoid, held long solenoids that read at most 465. S split the cause on \|ks\| (`b896a66f`); I re-read it on `999b8340`. | S |
| RV3-18 | Note, open | The series' +40% on the elliptic Float64 GPU kick is warp divergence alone: sorted particles cost 2.94 ns against 4.42 unsorted and 3.17 for Weideman's form. W's extraction-runner finding is a limit the runner already documents. | W |
| RV3-19 | Note, resolved | The kicked-body limit misquoted D's own scan. Unit P (`52020d86`) states the measured onset. | D |
| RV3-20 | Minor, resolved before landing | The pitched exact bound applied at any pitch, so X stopped reading x, px and py of every slightly pitched magnet; z genuinely needs the bound in Float64. Unit P splits the cause (`52020d86`): z at any pitch, x/px/py from 2^-15. My probes on P's commit show no violation. | D |

## The Major leads in full

**RV3-1 (W; resolved by `f6f610cf`): the wide beam's documented limit was the Float64 w's own error near the origin.**
- The reader ran at N 2000, 3 turns, CPU arm, on a 1 mm beam with kbb 1e-4 (`probes/rv3_wide_rows.jl`). I compared the tree's w with the 256-bit w correctly rounded, via an `@eval` of `faddeeva_w_approx_reim`. Worst ratio to C_A max(envX, 1), py at every eta:

| eta | 0.01 | 0.05 | 0.1 | 0.15 | 0.2 | 0.25 | 0.3 | 0.5 | 0.8 |
|---|---|---|---|---|---|---|---|---|---|
| tree's w | 31.9 | 14.6 | 10.9 | 8.68 | 7.05 | 7.18 | 6.81 | 4.36 | 3.05 |
| w correctly rounded | 4.14 | 1.59 | 1.17 | 1.08 | 0.810 | 0.791 | 0.956 | 0.641 | 0.487 |

- Near the origin, Weideman's form read up to 5.75 eps of \|w\|. The theory note's "the cancellation, not the evaluator, sets the floor" holds pointwise, not for the reader's beam.
- The proposed remedy, a near-axis quadrature, missed a cheaper one: make w accurate near the origin.
- Status: resolved by W's Maclaurin series at \|z\| < 1. Re-read on `f6f610cf`:
  - w reads 0.25 / 0.35 / 0.64 / 2.40 eps by band.
  - The device evaluates the series bitwise equal to the host on 72400 points, and its IR has no dynamic call or throw.
  - The wide beam now reads as with a correctly rounded w: 0.956 at eta 0.3, A from eta 0.2 up.
- The residue inside the near-round range became RV3-15, then a separate wide-core cause in `b265a55d`.

**RV3-2 (D; resolved by `8ce7fa79`): a CPU-against-CUDA bound constant in pitch blinded G.**
- As found on `60aea5e1`: CPU-CUDA (16384, 16384) was declared at any pitch, though the difference it bounds is a quantum of ulp(sin pitch).
- I planted a device defect on px (`probes/rv3_plant_g.jl`: the CUDA arm is the CPU arm's series with px moved k ulps, N 400).
  - The base caught it at k = 256 / 1024 / 4096 for pitch 1e-6 / 1e-4 / 1e-3.
  - D's tree caught nothing up to 16384 at any pitch.
- Resolved: `8ce7fa79` scales the bound by ulp(sin pitch)/ulp(sin 10 mrad), declared from 2^-14. Re-read on D's head: G turns red at or below the base's threshold at every pitch, in both precisions.

**RV3-3 (D; resolved by `f3cdddb3`): the scaled translation's planned witness was a dying beam.**
- F7's quadrupole (2.5 m, k1 2.5, offsets 0.45 mm) loses its beam at turn 2 (400 to 102 particles), but survival was checked on the bare magnet. F7's "envX about 400" was that blow-up (`probes/rv3_translated_survival.jl`).
- The same blind spot exists in the pitched range: a 3 m quadrupole pitched 10 mrad dies at turn 3 while the check said 3 turns.
- Resolved: `f3cdddb3` checks survival on the placement wrap. Its consequence was RV3-10, also resolved.

**RV3-12 (D; resolved by `8b0be643`): the pitched CPU-CUDA declaration silenced G on whole lines.**
- Under the member rule, a line holding any member with a declared CPU-CUDA bound got G NOT JUDGED for every element and coordinate. That covers every misaligned lattice with a pitch of 6.1e-5 or more.
- Test: a FODO cell pitched ±p, offset 20 µm, px defect planted on the reader's CUDA arm, Float64, N 400 (`probes/rv3_plant_line.jl`). Smallest planted defect read red:

| pitch | 0 | 1e-5 | 1e-4 | 1e-3 |
|---|---|---|---|---|
| base | judged, 256 | judged, 256 | judged, 4096 | judged, none up to 4096 |
| D's head `2f3f04b6` | judged, 256 | judged, 256 | NOT JUDGED | NOT JUDGED |

- No set row is such a line, so the suite stayed green; the element contract on a user's lattice is what lost G.
- Resolved: `8b0be643` adds `cpu_cuda_line_floor`, so the line stays judged with bound max(32·max(envT,1), the member's bound). Re-read on the exported commit:
  - The planted table matches the base exactly, in both precisions.
  - On the real CUDA arm with nothing planted (`probes/rv3_line_real.jl`, FODO with 1 m and 4 m drifts, pitch 0 to 5e-3): G is judged and green on D's head and on the base, with identical differences.

## What RV3 did not cover
- **CUDA-active runs:** the CUDA-active rounding files and the full gate are yours. All my suite runs had CUDA hidden. On the GPU I ran only probes: the w kernel's device IR and host-versus-device grids, pitched lines on the real CUDA arm, and W's cost probe.
- **Unit P:** P's delta (`52020d86`) was not in my rounding-file run; I read it only with my pitch probes. I did not read P's own suite runs.
- **Other suite files:** I did not run `elements_tracking.jl`, `cuda.jl` or the other suite files; I read the units' own runs of them.
- **Read on the commit, not re-run:**
  - S's RV2-11 (moved pins, prelude run), `eab57450` and `9c8896e7`.
  - D's `49e84d64` and `2d619513` beyond my own kicked-body scans.
  - W's validation scripts (`near_round_gaussian_transition.jl`, `tracking_backend_consistency.jl`).
  - S's scan of multipole solenoids at nst ≥ 2.
- **Not reproduced:** two of D's unfixed findings, "a wrapped line's survival reads its members bare" and "a reference keeping no particle reads as a failed verification".
- **Process deviation:** two early evidence commits used `-m` rather than `-F`.

# Reviewer RV3: leads on the rounding simplification batch's fourth session, its third review pass (2026-12-13, read-only)

The session's independent review (`docs/design/rounding_simplification.md`; scope approved by the owner on 2026-12-13,
`docs/HANDOFF.md` sections 3, 4 and 8: "one reviewer over W and D", S where time allows, then the integrated tree).
Format of `docs/comprehensive_audit.md` and of the second pass's
`../simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md`: each lead with its id, severity, the brief's line
and the code anchor, the claim, the reproduction and its output, the suggested direction (never a patch). Probes in
`probes/`, outputs in `out/` (first lines of each: the command, the pinning, the tree, the GPU's co-tenants). Every Julia
run through `result/simplification_batch_s4_2026_12_13/bin/jl-RV3` (a depot of its own) by `probes/run_logged.sh`,
`numactl --cpunodebind=1 --membind=1`, a scratch environment holding ForwardDiff stacked on the load path; the threads
each output's first line names. Baselines on the session's base `04d71c19`; a unit's tracking before it landed through a
prelude (`probes/rv3_w_emul.jl`: an `@eval` in the probe's process only) or a preview of its working tree (`RV3_PROJECT`,
the header naming it), each re-read on the unit's commit. No file outside this directory changed.

## Summary

| id | severity | one line | unit |
|---|---|---|---|
| RV3-1 | Major, resolved before landing | The wide Float64 strong beam's documented limit, beyond the near-round range, is the Float64 w's own error near the origin: with w correctly rounded the limit's witness (eta 0.3) reads 0.956 of the bound and every eta from 0.2 up A (0.49 to 0.96), against 3.0 to 7.2 on the tree; the note's "the cancellation, not the evaluator, sets the floor" holds pointwise, not for the reader's beam, and the proposed remedy (a near-axis quadrature) misses the cheaper one in W's own file; unit W gave the Float64 w its Maclaurin series near the origin (`f6f610cf`), the wide beam reads as on a correctly rounded w | W |
| RV3-2 | Major, resolved before landing | The pitched frame's declared CPU-against-CUDA bound (16384 at any pitch) blinded G to a planted 4096-ulp device defect at a 1e-6 pitch the base caught at 256; unit D scaled the bound by ulp(sin pitch) (`8ce7fa79`) on the relay | D |
| RV3-3 | Major, resolved before landing | Unit F7's translated quadrupole, the scaled translation's planned witness row, loses 298 of 400 particles at its second turn: the survival check read the bare magnet; unit D tracks the placement wrap (`f3cdddb3`) on the relay | D |
| RV3-4 | Minor, resolved before landing | A translated strong magnet reads B on px and py, which the translation did not bound (pre-existing); unit D names them (`f3cdddb3`) | D |
| RV3-5 | Minor, resolved before landing | The kicked body's quarter-turn B starts at 1.553 rad per body step, below the documented limit's 1.56 and its remedy "more body steps take it below 1.56"; on `8b0be643` the edge is 0.6 rad per step, and D's own 12.4-rad magnet re-stepped reads B undeclared at 0.565 / 0.388 / 0.311 rad per step (11 to 20 steps, up to 1.99): the B follows the total angle and the step count, and more steps worsen it below the many-steps edge (32); unit D states the limit by total angle and step count (`49e84d64`) | D |
| RV3-6 | Note, resolved before landing | Two accuracy claims of the Float64 w a wider grid reads past: 2.61 eps on the fraction's own x = 6, y = 1 edge (docstring: 1.95 on the whole region), the device 4.47 ulps of \|w\| from the host at the x + y > 2e8 shortcut (docstring: within 3.2 eps) | W |
| RV3-7 | Note, resolved before landing | The new tails row is declared (bound 1024): it read 23.5 ulps on the base's w and 8.4 on W's, so it cannot see w's zone; the zone's guard is the Faddeeva testset's points | W |
| RV3-8 | Note, resolved before landing | The Float64 factor 8 is measured through W's w: the observed 3.32 falls to 2.50 with w correctly rounded and the sweep's force error from 8.07e-12 to 1.14e-12; 8 sits above both (sound) | W |
| RV3-9 | Note, resolved before landing | A stale NFS copy of W's runner committed as evidence (`W/probes/.nfs000000005f0aa96600013138`); removed in `f6f610cf` | W |
| RV3-10 | Minor, resolved before landing | With survival read through the wrap, the scaled translation's only witness (F7's quadrupole) is read at its one surviving turn, 6.7 ulps: no instance of the set or of two scans of surviving beams reaches the absolute 4096, so the reader's scaled branch (envX in the declared path, category C, its sentence) never runs, and no reader-level test drives it; a synthetic-arm test drives it since `8b0be643` | D |
| RV3-11 | Note, resolved before landing | The ForwardDiff rule's w' and w'' read 8.6 and 20.4 eps of Float64 on the \|z\| = 1 seam against the comment's 6.7 and 12.8 (the fix itself sound: 2.6e8 -> 8.6); unit S quotes the seam and its test reads it (`1b808792`) | S |
| RV3-12 | Major, resolved before landing | The pitched frame's scaled CPU-against-CUDA bound (`8ce7fa79`, from a pitch sine of 6.1e-5) makes the reader's member rule name G NOT JUDGED on every line holding a magnet pitched that much: a FODO cell pitched 1e-4 loses G for every element and coordinate (a planted 4096-ulp px defect: RED on the base, unread on D's head); unit D floors the line's G instead (`8b0be643`), the base's sensitivity restored and the real CUDA arm green | D |
| RV3-13 | Minor, resolved before landing | The solenoid declaration narrowed to the plain solenoid (`b452b492`) drops a solenoid with multipoles at nst 1 inside the pi band, which the base declared within its 1024 (px 360 ulps): it now reads X red undeclared (1.01 to 4.7 of C_A max(envX, 1) at 3.05 to 3.2 rad per step, both precisions); the documented limit's "A at nst 1" holds outside the band only, and the B there is the band's own cause, not the 2 nst body maps | S |
| RV3-14 | Minor, resolved before landing | (pre-existing) The plain solenoid's pi band (0.1 rad) stops short of its B: 3.25 and 3.26 rad per step read X red undeclared in Float64 (px 68 to 82 ulps, 1.06 to 1.09 of the bound, L 0.8 and 0.3, 2000 and 8000 particles, base and S's head); S's "the plain solenoid reads A outside the band at every angle" holds on its grid (3.2, then 3.3) | S |
| RV3-15 | Minor, resolved before landing | The near-round declaration widened for the wide row's residue (`f6f610cf`) bounds x, y and pz of all 22 declared near-round rows at 2048 where X held them at about 65 (they read 1 to 4 ulps), and px, py at 2048 (at most 117 read): a defect of the near-round kick's x, y, pz up to 2048 ulps passes X on every nearly round beam; unit W split the wide core into a cause of its own (`b265a55d`) | W |
| RV3-16 | Note, resolved before landing | The new wide row at eta 0.3 reads 0.956 of X's bound, the correctly rounded w's floor: 4 % headroom for the kick's own rounding; the series' "3.15 eps" reads 3.54 at \|z\| 0.98 | W |
| RV3-17 | Note, resolved before landing | The solenoid band's bound moved 1024 -> 16384 (`4ca610d3`) by a 0.1 m magnet at pi; it applies to every solenoid in the band, those of 0.8 m and more reading at most 465; unit S split the cause on \|ks\| (`b896a66f`) | S |
| RV3-18 | Note | (on main `de6813f7`) The series' +40 % on the elliptic Float64 GPU kick is warp divergence alone: the same beam sorted by side of \|z\| = 1 costs 2.94 ns against 4.42 as drawn and 3.17 on Weideman's form; one Horner loop with per-lane coefficients would remove it. W's extraction-runner finding is the runner's documented limit | W |
| RV3-19 | Note, resolved before landing | (on main `7fa7721f`) The kicked body's limit quotes "A up to 4 rad, at most 0.74" (Float32's worst; Float64 reads 0.946 at 3 rad) and "B beyond about 3 rad per pass", while D's scan reads A at 4 to 8 rad from 4 steps and B only at 12.4 rad; unit P states the measured onset (`52020d86`) | D |
| RV3-20 | Minor, resolved before landing | (on main `7fa7721f`) The pitched frame's exact bound (32768, 8192 on the base) is declared at any pitch above zero: below a pitch sine of 2^-14, x, px and py read at most 0.31 of X (Float64; every coordinate 0.45 in Float32), so X stops reading them on every slightly pitched magnet; z needs the bound at any pitch in Float64 (1.6 to 3.3 of X on strong magnets at 1e-6 to 6e-5, not monotonic). Float32 offset-only curved frames take the cause through a spurious pitch sine (7.45e-9); unit P splits the cause, z at any pitch, the momenta from 2^-15 (`52020d86`) | D |

Counts: 0 Critical; 4 Major, all resolved on the units' branches before they landed, on the coordinator's relay
(RV3-1 by W's `f6f610cf`, RV3-2 and RV3-3 by D's `8ce7fa79` and `f3cdddb3`, RV3-12 by D's `8b0be643`); 7 Minor, all
resolved before landing (RV3-4, RV3-5, RV3-10, RV3-13, RV3-14, RV3-15; RV3-20 by unit P's `52020d86`); 9 Notes (RV3-6 to
RV3-9, RV3-11, RV3-16, RV3-17 and RV3-19 resolved; RV3-18 open, a proposal and a test-runner limit). The integrated
tree's rounding files without CUDA are green (its section at the end).

## Unit W (`4a15e55e`, `f6f610cf`, then `b265a55d` on W's branch, read before integration; each commit's source identical to the working tree RV3 previewed or re-read on the commit exported)

### RV3-1 (Major, W; resolved before landing by `f6f610cf`): the wide Float64 strong beam's documented limit is, beyond the near-round range, the Float64 w's own error near the origin

- Brief: "W's decision on the wide Float64 strong beam (is the cause where W says it is: reproduce the measurement that
  decided it)"; W's brief item 4 ("First measure where the digits go ... then decide"); the lessons "A calibration
  measured through an approximate function calibrates the approximation" and RV2-5 (the near-round B is w's own error
  amplified, which W's near-round declaration now says).
- Code: `src/elements/strong_beam.jl` (`_elliptic_gaussian_kick_principal`, `A (w(z1) - B w(z2))`; the new docstring
  paragraph "Accuracy near the axis of an elliptic beam (a documented limit ...)"); `src/math/SpecialMath.jl`
  (`faddeeva_w_upper_reim`, Weideman's N = 40 form below |z| = 6, untouched by W); `docs/theory/near_round_bassetti_
  erskine_switch.md` section 5.3 ("A correctly rounded w divides these by 3 to 10 and leaves up to 600 eps ... the
  cancellation, not the evaluator, sets the floor"; "the remedy is a representation without the difference near the
  axis (a fixed-interval quadrature ...)"); the beyond row "wide strong beam (1 mm, eta 0.3, kbb 1e-4): the near-axis
  amplification beyond the near-round range" (`_rounding_declaration_beyond_rows`), asserted undeclared and B.
- Claim: the amplification about 2 / (R sqrt(eta)) is real, but in the reader's metric (ulps of each coordinate's scale
  over the beam: the metric the limit and its witness are stated in) what it amplifies beyond the near-round range is the
  Float64 w's own error, not a floor of the difference. The reader at N = 2000, 3 turns, CPU arm, 1 mm beam, kbb 1e-4
  (`probes/rv3_wide_rows.jl`, `out/rv3_wide_rows_base.out`, `out/rv3_wide_rows_more_etas_base.out`; W changes w only at
  |z| >= 6 and below eta 2.6e-4, so the base's readings are W's here, as W's commit states), worst ratio of C_A(P)
  max(envX, 1) over turns and coordinates (py at every row), the tree's w against the 256-bit w correctly rounded (an
  `@eval` of the host's `faddeeva_w_approx_reim`, this process only):

  | eta | 0.01 | 0.05 | 0.1 | 0.15 | 0.2 | 0.25 | 0.3 (W's witness) | 0.5 | 0.8 | 0.3, kbb 1e-6 |
  |---|---|---|---|---|---|---|---|---|---|---|
  | tree's w | 31.9 | 14.6 | 10.9 | 8.68 | 7.05 | 7.18 | 6.81 | 4.36 | 3.05 | 6.50 |
  | w correctly rounded | 4.14 | 1.59 | 1.17 | 1.08 | **0.810** | **0.791** | **0.956** | **0.641** | **0.487** | **0.914** |

  From eta 0.2 up, where the documented limit (not the near-round declaration) holds, every beam reads A with a correctly
  rounded w; below, the B left (1.08 to 4.14) is inside the near-round declaration's range and far under its 1024 (309 ulps
  of py at eta 0.01). The w there (|z| about R / (2 sqrt(eta)), 0.05 to 0.5 for the reader's particles) reads up to 5.75
  eps of |w| on its real part at |z| below 0.1, mean 1.4 (`probes/rv3_w_origin.jl`, `out/rv3_w_origin_base.out`); Ky =
  Re(A (w1 - B w2)) is the worse component, as W's note says. In natural units (`probes/rv3_wide_kick.jl`,
  `out/rv3_wide_kick_base.out`, R 0.1): |dK| 78 / 43 / 13 / 7.4 eps at eta 0.01 / 0.05 / 0.2 / 0.8 on the tree's w, 12 /
  5.0 / 2.0 / 0.96 correctly rounded, with A |dw1| and A B |dw2| each of the tree's size. W's own table
  (`W/out/wide_beam_digits.out`, "w exact") reads the same factor (eta 0.2, R 0.095: Ky scale 185.5 -> 23.8); the note's
  sentence is true of the pointwise error at the switch's radius, not of the beam the reader reads. The near-round
  validation shows the same error elsewhere: its Float64 max force relative error over the sweep falls from 8.07e-12 to
  1.14e-12 with w correctly rounded (`out/rv3_near_round_validation_factor8_rounded_nocuda.out`).
- Consequences: (1) the limit's stated cause and its proposed remedy (a near-axis quadrature, carried as a kernel
  rewrite to the owner's next interview) miss a cheaper remedy in W's own file: a Float64 w accurate to about its
  rounding at |z| below 1 (as unit F6 did for Float32: compensate where the rounding is made) removes the B from eta 0.2
  up, the beyond row included; (2) the beyond row's red is then the evaluator's: an improvement of w turns the
  declarations' testset red on it ("X naming its B") for a reason the note does not give; (3) the docstring's "Float64
  at most 4.1 eps" reads near the origin as 5.75 there, the error the 2 / (R sqrt(eta)) multiplies.
- Reproduction: `probes/rv3_wide_rows.jl [eta ...]`, `probes/rv3_w_origin.jl`, `probes/rv3_wide_kick.jl`.
- Direction: state the cause in the docstring, the near-round comment and section 5.3 in the reader's terms (beyond the
  near-round range the B is the Float64 w's error near the origin, carried by 2 / (R sqrt(eta)); with w correctly rounded
  the witness reads 0.96); carry "w accurate to its rounding near the origin" beside the quadrature in the proposal, with
  this table; name in the beyond row's comment that its B moves with w.
- Status: resolved on W's branch by `f6f610cf` (the Float64 w's Maclaurin series at |z| < 1, the documented limit beyond
  the near-round range withdrawn, its beyond row removed, the wide beam at eta 0.3 a row of the set). Re-read on the commit
  exported (`git archive f6f610cf`): the w near the origin 0.25 / 0.35 / 0.64 / 2.40 eps at |z| in [1e-4, 0.01) / [0.01,
  0.1) / [0.1, 0.3) / [0.3, 1) (Weideman's form 5.75 / 5.75 / 5.22 / 5.64; `out/rv3_w_origin_W_f6f610cf.out`); the
  device evaluates the series bitwise as the host on all 72400 points at |z| < 1, the kernel's IR without a dynamic call
  or throw (125 double ops, 106 before; `out/rv3_w_origin_device_W_f6f610cf.out`, `out/rv3_w_grid_W_f6f610cf.out`, the
  grid of |z| >= 5 unchanged); the wide beam (1 mm, kbb 1e-4, N 2000, CPU arm) now reads as on a correctly rounded w,
  within 1.0 to 1.43 times its ratio: 7.72 / 5.34 / 1.86 / 1.29 / 0.905 / 0.956 / 0.666 at eta 0.005 / 0.01 / 0.05 /
  0.1 / 0.2 / 0.3 / 0.5 against 5.41 / 4.14 / 1.59 / 1.17 / 0.810 / 0.956 / 0.641 (`out/rv3_wide_rows_W_f6f610cf.out`).
  What the series leaves inside the near-round range W declared, with a consequence read in RV3-15.

### RV3-6 (Note, W; resolved before landing by `f6f610cf`): two accuracy claims a wider grid reads past

- Code: `src/math/SpecialMath.jl`, `faddeeva_w_upper_reim`'s docstring ("on the continued fraction's region at every
  angle, at most 1.95 eps ..."; "device against host within 3.2 eps ...") and the testset's (2c) (device within 4 eps of
  |w| on |z| from 0.1 to 3e4).
- Claim (`probes/rv3_w_grid.jl`, 187618 points, both signs of zr; `out/rv3_w_grid_W_preview.out` on W's source,
  `out/rv3_w_grid_base.out`): with nu + 1 the fraction's body reads at most 1.99 eps from |z| 10 to 1e4 at every angle and
  1.84 on 20000 random points of the zone (W's numbers hold; (46.3, 44.7) 0.147, (31.2, 53.6) 0.484), but on the
  fraction's own edge x = 6, y just above 1 (Johnson's count 17 there) it reads 2.61 eps at (6.01, 1 + 1e-12) (5.01 at
  (6.00001, 1.22) on the base), outside W's three grids. The device against the host on the same points: 152097 of 187618
  bitwise, the worst 4.47 ulps of |w| at (4.67e7, 1.53e8), the x + y > 2e8 shortcut (the same on the base: not W's), past
  "within 3.2 eps" read on the suite's grid and the zone; the new testset's grid stops at |z| 3e4. Device IR of the kernel:
  no dynamic call or throw, 106 double operations. All within the suite's 8 eps and G.
- Direction: quote the edge and the far field in the docstring ("at most 2.6 eps on the region and its edges; the device
  within 4.5 ulps of |w|"), or extend the testset's device grid past 2e8.

### RV3-7 (Note, W; resolved before landing by `f6f610cf`): the tails row is declared, so it cannot guard w's zone

- Code: the row "strong beam near round, eta 0.001, narrow (the reader's beam to 6 sigma, w's continued fraction zone)",
  eta 0.001 below 0.2: declared, px and py bounded by 1024.
- Claim: it read 23.52 ulps on the base's w (RV2's `rv2_w_reach_rows.out`) and 8.41 on W's; the narrow beams read at most
  11.3 at any eta on W's tracking (`out/rv3_near_round_w_emul_Float64_*.out`): a w 40 times worse in the zone stays green
  there. W's commit says it is green on the base and "kept as a guard"; the zone's guard is the Faddeeva testset's (2b)
  points (red on the base, 22.6 eps at (46.3, 44.7)).
- Direction: call it a coverage row in its comment, the zone guarded by (2b).

### RV3-8 (Note, W; resolved before landing by `f6f610cf`): the Float64 factor 8, measured through W's w

- Code: `src/elements/strong_beam.jl`, `_near_round_conditioning_factor(::Type{Float64}) = 8.0`; the theory note's
  section 7.
- Claim: the validation at factor 8 (W's tracking emulated on the base, `out/rv3_near_round_validation_w_emul.out`, CUDA
  active, exit 0; W's own run the same): observed 3.32 (ratio 0.41), the outer series response error 9.58e-12 against the
  exact side's 2.81e-12, CUDA parity 6.5e-13; with the host's w correctly rounded
  (`out/rv3_near_round_validation_factor8_rounded_nocuda.out`): 2.50, 2.12e-12, the sweep's force relative error 1.14e-12
  against 8.07e-12. So a quarter of the measured factor is still w's error, 8 sits above both readings (the convention
  holds) and the balance falls at about 0.74 of the edge, inside the blend: conservative. Sound; recorded so the note can
  say what the 3.32 holds.

### RV3-9 (Note, W; resolved before landing by `f6f610cf`): a stale NFS file committed as evidence

- `docs/history/simplification_batch_s4_2026_12_13_evidence/W/probes/.nfs000000005f0aa96600013138` (21 lines, an old copy
  of W's `run_logged.sh`, an NFS placeholder of a file deleted while open) is in `4a15e55e`. Direction: drop it at
  integration.

### RV3-15 (Minor, W; resolved before landing by `b265a55d`): the near-round declaration widened for one row: x, y and pz of every near-round beam bounded at 2048

- Brief's line: "the near-round declaration's re-derived bound"; the invariant "A fix has a blast radius you did not
  measure".
- Code: `src/elements/strong_beam.jl` (`f6f610cf`), `_declared_class(op::GaussianStrongBeam)`: the near-round cause now
  names `(:x, :px, :y, :py, :pz)` with the exact bound `(2048, nothing)` (`(:px, :py)` and 1024 before), on every strong
  beam whose `_strong_beam_min_eta` is below 0.2; its comment: "the bound is the census's rule over the set's near-round
  rows: the wide row's py 398.2 at both N, so 2048 (1024 before; the 100 um rows read at most 116.8 / 138.4 ...)".
- Claim: the residue the series leaves (the 1 mm beam at eta 0.01: x 162, y 248, pz 147, py 398 ulps of their scale) is
  one row's; the declaration it widens covers all 22 declared near-round rows of the set (the 100 um beams, the F-118 round-at-IP
  beams, the drift variants), on which X now applies 2048 instead of C_A(P) max(envX, 1), about 65, on x, y and pz, and
  2048 instead of 1024 on px and py. What those rows read (`probes/rv3_row_coords.jl Float64 400 "strong beam"`, CPU arm,
  witness envX; the worst over turns, ulps of the coordinate's scale / X's undeclared bound / the bound applied):

  | rows | x | y | pz | px, py |
  |---|---|---|---|---|
  | the 21 other near-round rows: 100 um and 16.7 um beams, the F-118 rows, the drift variants (W's commit) | 0.94 to 4.04 / 65 / 2048 | 0.94 to 4.06 / 65 / 2048 | 1.61 to 2.39 / 64 / 2048 | at most 117 / - / 2048 |
  | the same rows on the base | 0.95 to 4.04 / 65 / none (X) | 0.93 to 4.06 / 65 / none (X) | 1.61 to 2.39 / 64 / none (X) | at most 146 / - / 1024 |
  | the wide row at eta 0.01 (W's commit) | 162 / 137 / 2048 | 248 / 128 / 2048 | 147 / 94.3 / 2048 | 398 / 74.6 / 2048 |

  So on 21 of 22 rows x, y and pz read 1 to 4 ulps against a bound 500 to 2000 times their reading, where the base held
  them at 15 to 70 times; a defect of the near-round kick's x, y or pz (the virtual drift and the longitudinal response it
  feeds) up to 2048 ulps passes X on every nearly round beam. Mitigated: the round 1 mm rows ("strong beam chromatic",
  "strong beam exact") and the elliptic rows (eta 0.8, flat) are undeclared and still hold the drift and longitudinal code
  paths at C_A; the near-round series' own contribution to x, y, pz has no undeclared row. W's commit names the bound's
  move ("the near-round declared bound 1024 -> 2048 on x, px, y, py, pz"), not what it costs the other 22 rows.
- Reproduction: `probes/rv3_row_coords.jl Float64 400 "strong beam"` on W's commit exported and on the base, CUDA
  inactive (`out/rv3_row_coords_W_f6f610cf_F64.out`, `out/rv3_row_coords_base_F64.out`; the same readings on W's working
  tree at 03:59, before the commit).
- Direction: two causes rather than one widened: the near-round cause as before (px, py, 1024 by the 100 um rows' 145.6),
  and the wide beam's core a cause of its own, guarded on the op's own quantity that sets the near-axis amplification (the
  strong beam's sigma against the reader's beam, or kbb over sigma, the kick's share of the momenta's scale), naming x, px,
  y, py, pz at 2048; or state the cost in the declaration's why and keep an undeclared near-round row that probes x, y, pz.
- Status: resolved on W's branch by `b265a55d`: the wide core is a cause of its own, guarded on
  `_strong_beam_core_radius` (the reader's default beam's largest radius over the strong beam's sqrt(v) at its largest over
  the collision points) below 1, naming x, px, y, py, pz at 2048; the near-round cause back to px and py at 1024. Re-read
  on the commit exported (`probes/rv3_row_coords.jl`, `out/rv3_row_coords_W_b265a55d_F64.out`): the 21 ordinary near-round
  rows bound px and py at 1024 and leave x, y and pz to X (about 65), the wide row at eta 0.01 holds all five at 2048
  (py 398), the readings as on `f6f610cf`. The guard reads the reader's beam (`_contract_default_initial_rep`, 10000
  particles; deterministic, its extent the same from about 370 particles up): a declaration relative to the test beam,
  as its why says.

### RV3-16 (Note, W; resolved before landing by `b265a55d`): the new wide row at eta 0.3 reads at the correctly rounded floor, 4 % under X; the series' 3.15 eps

- (a) The set row "strong beam wide (1 mm, kbb 1e-4) at eta 0.3, beyond the near-round range" (undeclared, "a guard of w
  near the origin") reads 0.956 of C_A max(envX, 1) on py at 2000 particles (W: 0.952 at 400), and 0.956 with w correctly
  rounded (`out/rv3_wide_rows_W_f6f610cf.out`): its margin is the kick's own rounding, not w's. Any 5 % growth of the
  kick's rounding (another operation order, an FMA contraction) turns it red with w unchanged; a w as bad as Weideman's
  form read 6.81. A guard with that headroom reads w and the rest of the kick alike. Direction: name the margin in its
  comment, or guard w with a row whose floor sits lower (eta 0.5 read 0.67 on the series, 4.36 on Weideman's w).
- (b) The series' docstring "at most 3.15 eps on the upper half plane" (`_faddeeva_w_series_reim`'s comment the same):
  RV3's grid reads 3.54 eps at (-0.0854, 0.9762), |z| 0.980 (`out/rv3_w_origin_device_W_f6f610cf.out`, 36200 points at
  |z| in [0.5, 1)); the testset's bound there is 4. Direction: quote 3.6, or the grid the 3.15 holds on.
- Status: resolved on W's branch by `b265a55d`: the row moved to eta 0.5 (undeclared, py 41 ulps against 64 at 400
  particles, `out/rv3_row_coords_W_b265a55d_F64.out`; 0.666 at 2000 on `f6f610cf`), its headroom in its comment; the
  docstring and the testset's comment quote 3.54 at |z| 0.98.

### RV3-18 (Note, W, on main `de6813f7`): the series' +40 % on the GPU is warp divergence alone; the extraction runner's file-level `let`

- (a) Read on the coordinator's relay of W's report ("the series costs +40% on F6's elliptic Float64 GPU kick ... from
  warp divergence across |z| = 1"). W's probe re-run on main's source (`W/probes/w_cost_series.jl` from the export of
  `b265a55d`, whose src, test, ext and validation equal `de6813f7`'s; one co-tenant on the GPU, named in the header;
  `out/rv3_w_cost_series_repro.out`): elliptic 110 x 12 um, 1 slice, 4.41 / 4.50 ns per particle per slice on the
  series against 3.16 on Weideman's form (+40 to 43 %), 5 slices 4.29 / 4.32 against 3.13; near round +2 to +11 %; the
  wide beam -9 %; the px hashes W's to the digit. The cause tested (`probes/rv3_w_cost_sorted.jl`,
  `out/rv3_w_cost_sorted.out`): the same 1e6 particles sorted by which side of |z| = 1 each of the two Faddeeva
  arguments falls (27164 / 134174 / 133667 / 704995 particles in the four classes) cost 2.94 ns on the series against
  4.49 / 4.42 as drawn, and 3.21 against 3.17 on Weideman's form: the whole +40 % is divergence, and the series alone is
  7 % cheaper than Weideman's form on the device. Direction (a proposal beside W's): both forms are one Horner loop of 39
  to 40 complex steps on one argument (Weideman's Z = (L + iz) / (L - iz), the series' iz); one loop over per-lane
  coefficients (each lane selecting its table) with the two forms' cheap prologue and epilogue as the only branches would
  keep the instruction stream uniform; the cost to measure is the coefficient load (constant memory, divergent
  addresses).
- (b) W's finding 1 (`test/run_extracted_testsets.jl` does not resolve elements_tracking.jl's file-level `let ... global
  const TRANSITION_NODES`): the runner's header states it as a limit ("state ... a global a `let` block at file level
  assigned is absent here"); `needed_units` takes units of kind `:def` whose names the block reaches, and the parser
  does not give a file-level `let` whose body assigns `global` names those names. Direction: let
  `test/suite_structure.jl` name a file-level `let` block's `global` assignments as a `:def` unit's names (then the
  limit's sentence goes), or move the two constants out of the `let`.

### W: checked and found sound

- The term count (RV2-1): one level more (nu + 1), one function on both backends; on RV3's grid (every angle of the upper
  half plane, both signs of zr, |z| 5 to 1e4, the zone edges both sides at relative offsets 1e-12 to 1e-3, near the axis
  y 1e-14 to 1): at most 2.18 eps but the corner above (RV3-6), the zone 1.73 to 1.84 (base 15.5 to 30.8); device IR no
  dynamic call (`out/rv3_w_grid_W_preview.out`, the emulation `out/rv3_w_grid_cfplus1_eval.out` the same to the digit).
- The re-calibration: measured on a w within 2 eps where the validation samples it (|z| 5.5 to 124 at factor 8's edge),
  the convention (the measured factor rounded up to a power of two) applied; the moved edge on both arms (CUDA parity
  6.5e-13 relative, the Phase-12 injections caught); BigFloat's factor derived (its edge 1.39e-19: the 256-bit reference
  evaluates the exact difference on every instance, the exact answer to the problem the arm approximates).
- The near-round declaration re-read: on W's tracking the worst of 22 beams (eta 1.5e-4 to 0.19, 100 and 16.7 um, N
  2000, both arms) is 144.1 ulps (eta 0.02, py), so 1024 stays the rule's (`out/rv3_near_round_w_emul_Float64_*.out`); the
  witness "round at IP, alpha (F-118)" reads 1.0306 on the base and on W's tracking (`out/rv3_witness_nearround_*.out`);
  the moved blend row and the eta 3e-4 row (0.293 in the base's blend, 1.076 on the elliptic side) as W states; W's 37
  strong-beam rows of the set judged as the suite judges them on W's source, none red (`out/rv3_set_rows_strongbeam_W_*`).
- On `f6f610cf`: RV3-6's numbers in the docstring (2.61 eps at the fraction's x = 6 edge, the device 4.47 at the 2e8
  shortcut), RV3-7's comment (a coverage row; the zone's guard block (2b)), RV3-8's reading in the note's section 7,
  RV3-9's file removed; read on the commit.
- On `f6f610cf`: the 35 strong-beam rows of the set judged as the suite judges them (`probes/rv3_set_rows.jl`, 400
  particles, CUDA active, both arms), none red in either precision, the two wide rows among them
  (`out/rv3_set_rows_strongbeam_W_f6f610cf_{Float64,Float32}.out`).

## Unit D (`60aea5e1`, `f3cdddb3`, `8ce7fa79`, `2f3f04b6`, then `8b0be643` on D's branch, read before integration; the worktree equal to the branch head, `8b0be643` read exported)

### RV3-2 (Major, D; resolved before landing by `8ce7fa79`): a CPU-against-CUDA bound constant in the pitch blinded G at every pitch

- Brief: "the pitched frame's CPU-against-CUDA decision (does G still see a real CPU-CUDA defect there? plant one)".
- Code: `src/elements/misalignment.jl`, `_declared_class(::MisalignedElement, turns, tracked)`, the pitched frame's cause;
  `src/track/Track.jl`, `DeclaredClass`'s `cpu_cuda_scale` and `_declared_cpu_cuda_scaled` (from `8ce7fa79`).
- Claim, as found (`60aea5e1`, previewed on D's working tree at 03:00): the cause declared CPU-CUDA (16384, 16384) at
  any pitch sine above zero, while the difference it bounds is a quantum of ulp(sin pitch). A device-only defect planted on
  px (`probes/rv3_plant_g.jl`: the reader's CUDA arm the CPU arm's own series, px moved k ulps of its scale; N = 400) was
  caught by G on the base at k = 256 / 1024 / 4096 at pitches 1e-6 / 1e-4 / 1e-3 (Float64; 256 / 256 / 4096 in Float32)
  and on that tree at none up to 16384 at every pitch, the CUDA arm's X (exact 32768) blind too; the unpitched control at
  64 on both (`out/rv3_plant_g_Float64_n400_base.out`, `out/rv3_plant_g_base_Float32_n400.out`,
  `out/rv3_plant_g_D_preview_*`). Relayed by the coordinator at 03:05.
- Resolved: `8ce7fa79` scales the bound by ulp(sin pitch) / ulp(sin 10 mrad) and declares it only from a pitch sine of
  2^-14. Re-read on D's head (`out/rv3_plant_g_D_2f3f04b6_*_n400.out`), the first k G reads red: 256 at 1e-6 (no bound,
  envT), 256 at 1e-4 (bound 128), 4096 at 1e-3 (bound 2048), above 16384 at 9.9 mrad (bound 16384, as the base's envT
  512 gave), 256 on the 3 m quadrupole at 1e-5; the control 64; y 256 everywhere; both precisions. At or below the base's
  threshold at every pitch. The exact bound (32768) stays constant in the pitch: the exact B is not monotonic in it (RV2-9),
  so no scale follows from the data; the CUDA arm's X reads a px defect from 32768 (8192 on the base).

### RV3-3 (Major, D; resolved before landing by `f3cdddb3`): the scaled translation's witness was a dying beam

- Brief: "the translation's envX-scaled bound"; "RV2-10's gate at the turns read (one survival route? a dying beam still
  never read under a declared bound?)".
- Claim, as found (`60aea5e1`): unit F7's quadrupole (2.5 m, k1 2.5, nst 8, order 4, offsets 0.45 mm), made a row at 2
  turns, loses its displaced beam at its second turn (N 400: 400 -> 102, |y| to 0.55 m; N 2000: 2000 -> 575), while the
  survival check tracked the bare magnet (0.166 at 2 passes): the reader's verdict RED by the CPU arm's losses whatever
  the declaration, and F7's "envX about 400" its blow-up (`probes/rv3_translated_survival.jl`,
  `out/rv3_translated_survival_Float64_base.out`). The same blind spot inside the pitched frame's range: a 3 m quadrupole
  pitched 10 mrad in x and y loses its beam at its third turn while the check read 3
  (`out/rv3_pitch_beyond_Float64_n2000_base.excerpt.out`). Relayed at 02:52.
- Resolved: `f3cdddb3` tracks the placement wrap (`_lattice_survives(::MisalignedElement, turns)`,
  `_lattice_survives(::RefTilted, turns)`, `_rounding_magnets` keeping the wrap) for the set's turns and the declaration's
  gate alike, the misaligned magnet's frame causes gated with it; F7's row repinned to 1 turn. Its consequence is RV3-10.

### RV3-4 (Minor, D, pre-existing; resolved before landing by `f3cdddb3`): px and py of a translated strong magnet

- A 3 m sextupole of k2 20 offset 1 cm in x and y reads px 73.8 / py 76.2 ulps against C_A max(envX, 1) = 64 (Float32 up
  to 77.9), a 2 m quadrupole of k1 2.5 translated 0.25 to 0.6 mm in x and y px 113 to 173 ulps at N 400 (1.6 to 2.7 of the
  bound, A unshifted: 0.60 / 0.78), undeclared on the base (`out/rv3_translation_*_base.out`,
  `out/rv3_strong_quad_control_base.out`). `f3cdddb3` names (x, px, y, py) and adds the 2 m quadrupole at 0.45 mm as a
  row (t1 167.2 ulps, green on D's head, `out/rv3_set_rows_D_preview_Float64.out`).

### RV3-12 (Major, D; resolved before landing by `8b0be643`): the pitched frame's CPU-against-CUDA declaration silences G on every line holding a pitched magnet

- Brief: "the pitched frame's CPU-against-CUDA decision (does G still see a real CPU-CUDA defect there? plant one)"; the
  invariant "A check only counts while it executes".
- Code: `src/contracts/rounding_reader.jl` (D's head), `_rounding_g`: `blocking = [(op, d) for (op, d) in dec.members if
  _declared_cpu_cuda(d, T) !== nothing]`, then `unjudged(_rounding_line_member_reason(blocking, T))`;
  `src/elements/misalignment.jl`, the pitched frame's `cc = q >= _DECLARED_PITCH_CC_SCALE_MIN ? 16384 : nothing` (a
  CPU-CUDA bound from a pitch sine of 2^-14 = 6.1e-5, `8ce7fa79`).
- Claim: the fix of RV3-2 holds for one pitched element read alone; a line is judged by the member rule, under which any
  member whose declared class bounds CPU against CUDA makes G NOT JUDGED for the whole line (every element, every
  coordinate). Before D the pitched frame bounded no CPU-CUDA coordinate, so a misaligned lattice kept its G; on D's head
  every line holding a magnet pitched by 6.1e-5 or more loses it. A FODO cell (two quadrupoles of 0.5 m, k1 +-0.36,
  pitched +-p, offset 20 um, two 1 m drifts), Float64, N = 400, the reader's CUDA arm the CPU arm's series with px moved k
  ulps of its scale (`probes/rv3_plant_line.jl`; `out/rv3_plant_line_{base,D}_Float64.out`):

  | pitch p | 0 | 1e-5 | 1e-4 | 1e-3 |
  |---|---|---|---|---|
  | base: G, smallest k read red | judged, 256 | judged, 256 | judged, 4096 | judged, none up to 4096 |
  | D's head: G, smallest k read red | judged, 256 | judged, 256 | NOT JUDGED (any k) | NOT JUDGED (any k) |

  The sentence is loud ("G NOT JUDGED: CPU against CUDA: the line holds a member whose declared class bounds CPU against
  CUDA in Float64"), but the check does not run, on any coordinate of any element of the line. No row of the instance set
  is such a line (`probes/rv3_line_members.jl`, `out/rv3_line_members_{base,D}_Float64.out`: no set row has a declared
  member on either tree), so the suite and the backend script stay green; the element contract's G on a user's
  misaligned lattice (pitches of 0.06 mrad and more are ordinary alignment errors) is what stops.
- Direction: judge a line holding scaled CPU-CUDA members rather than refusing it (each coordinate bounded by the largest
  member bound in force, as the single element's is, the plain G elsewhere), or take RV2-12's alternative for the pitched
  frame (an envT that sees the quantum) instead of a declaration; and add the line to the planted-defect test.
- Status: resolved on D's branch by `8b0be643` (`cpu_cuda_line_floor`: a line holding a member whose CPU-against-CUDA
  causes all floor a line's G stays judged, each coordinate such a cause names within max(32 max(envT, 1), the member's
  bound as it applies); any other bounding member still NOT JUDGED; D's testset holds the FODO cell planted). Re-read on
  the commit exported (`git archive 8b0be643`): `probes/rv3_plant_line.jl` reads exactly the base's table in both
  precisions (G judged at every pitch; smallest k red 256 / 256 / 4096 / none up to 4096 at p 0 / 1e-5 / 1e-4 / 1e-3;
  `out/rv3_plant_line_D_8b0be643_{Float64,Float32}.out`). On the REAL CUDA arm, unplanted (the planted probes read the
  CPU arm's own series, zero by construction; `probes/rv3_line_real.jl`, the cell and the cell with 4 m drifts, pitches 0
  to 5e-3, 400 particles, 3 turns): G judged and green at every pitch in both precisions, on D's head and on the base
  alike, the CPU-CUDA differences identical on both trees (x / px up to 1380 / 1230 ulps of their scale at 5e-3, 271 /
  373 at 1e-3, carried by envT; `out/rv3_line_real_{D_8b0be643,base}_{Float64,Float32}.out`; GPU co-tenants in each
  header).

### RV3-10 (Minor, D; resolved before landing by `8b0be643`): the translation's scaled bound has no live witness, and the reader's scaled path never runs

- Brief: "the translation's envX-scaled bound (where else is a declared bound read ...)"; the invariant "A check only
  counts while it executes".
- Code: `src/contracts/rounding_reader.jl` (D's head), X's declared branch: `scaled = _declared_exact_scaled(...)`, envX run
  only where a reading exceeds the absolute bound, `scaled && e > _ROUNDING_X_C` (category C), the sentence "4096 x
  max(envX e, 1) = ..."; the row "quadrupole of 2.5 m, k1 2.5, order 4, at x and y offsets 0.45 mm (F7)", now 1 turn.
- Claim: with survival read through the wrap (RV3-3), F7's quadrupole is read at the one turn its beam lives, where its
  declared coordinates read at most 6.68 ulps (`out/rv3_set_rows_D_preview_Float64.out`: "worst t1 (6.681, 8.0)"): far
  under the absolute 4096 and under C_A itself. D's own scan of surviving translated beams reads envX at most 1.57 and
  d / max(envX, 1) at most 521 / 462, the set's at most 597 / 680 (`f3cdddb3`'s message); mine at most 300 / 320 ulps
  (d itself) with envX at most 1.73 (`out/rv3_translation_*_base.out`, the 67 of 81 instances whose beam survives). So no instance of the set or of either scan
  reads a translated coordinate above 4096, the branch that scales is never entered, and its category-C and printing lines
  are tested by no reader-level test (D's testset holds `_declared_exact_limit` on synthetic declarations only). F7's
  finding 1, the case for the scale, was the dying beam's second turn.
- Direction: either a reader-level test that drives a scaled cause past its absolute bound (a test kind, as
  `RoundingNudgeKick` does for the nudge) and the category-C branch, or the absolute bound restored with F7's finding
  closed as the dying beam it was (the owner asked for the scale to be "considered", answer 4).
- Status: resolved on D's branch by `8b0be643`: a reader-level test drives the scaled branch on a synthetic CUDA arm (F7's
  quadrupole at its second turn, the survival gate bypassed through `_ROUNDING_SURVIVAL`, y moved 32768 ulps: green with
  "within its declared class's 4096 x max(envX ..."; 2^24: red with "exceeds its declared class's 4096 x max(envX ...";
  red first with the scaling disabled, `D/out/scaled_branch_redfirst.out`), and the translation's why closes F7's
  finding 1 as a dying beam. Read on the commit, not re-run.

### RV3-5 (Minor, D; resolved before landing by `49e84d64`): the kicked body's quarter-turn B starts at 1.553 rad per body step, below the documented 1.56

- Code: `src/elements/lattice_magnets.jl`, `_DECLARED_QUARTER_TURN`'s note ("A body WITH KICKS ... turning 1.56 rad or more
  per body step is outside the declaration, a documented limit ... it reads B from 1.56") and the quarter turn's `why` ("A
  body with kicks at 1.56 rad or more per body step is outside every declaration ... more body steps take it below 1.56").
- Claim: a stepped body with a gradient (L 1, nst 2, order 2, k1 0.01 / 0.1 / 1) reads B undeclared from 1.553 rad per body
  step: 1.125 / 1.081 / 0.957 (Float64), 1.353 / 1.048 / 1.201 (Float32) at 1.553; 0.99 to 1.25 at 1.5555; 1.17 to 1.39
  at 1.558; A at 1.55 and below (0.85 to 0.99, 1.40 to 1.545: at most 0.98), px, both arms, N 2000
  (`out/rv3_quarter_below_*_n2000_base.excerpt.out`). Not a regression (the base's guard was 1.56 too, and the kicked body
  is now undeclared everywhere), but the documented range starts 0.007 rad above the onset and its remedy leaves that
  band B.
- Direction: state the limit from 1.55 (the measured onset) and the remedy as "at most 1.55 rad per body step".
- Status, on D's `8b0be643` (exported): D measured the onset densely and moved the documented edge and the remedy to
  "more body steps, to 0.6 rad per step or less, read A, at most 0.93 of C_A max(envX, 1)" (its scans: 2, 8 and 16 steps
  at 0.4 to 0.6 rad per step), and added a row at 0.6 rad with 16 steps. The remedy does not hold where the scans did not
  look: D's own 1.553-rad magnet (L 1, h 12.424, k1 0.1, order 2, a body of 12.4 rad per pass) re-stepped at the same h
  reads B undeclared at 11, 16 and 20 steps, 0.565 / 0.388 / 0.311 rad per body step (1.11 / 1.12 / 1.99 of C_A
  max(envX, 1), px 109 to 185 ulps, X red; at 8000 particles 11 steps reads 1.13), worse with more steps, until the many-steps declaration takes it at 32 steps
  (64 steps: 1.14, declared); A at 10, 12, 13 and 14 steps (0.90 / 0.78 / 0.97 / 0.996). The B follows the body's total
  angle per pass and its step count, not the angle per step: h 1 reads at most 0.33 from 2 to 31 steps, h 3 up to 0.95 (24
  steps), h 6 up to 0.98 (24 steps); h 25.6 (D's 0.8-rad, 16-step magnet) re-stepped to 22 and 32 steps reads A (0.78)
  and B under the many-steps declaration at 64 and 128 (1.31, 2.57). The same on the base
  (`out/rv3_kicked_point_base_F64_h12.out`: 1.109 / 1.122 / 1.990): the kernel's, pre-existing; the documented edge and
  remedy are D's. In Float32 (its many-steps edge 20) the same magnet reads B undeclared at 16 steps, 0.388 rad per step
  (1.02, px), and at 4 (1.02); 11 steps 0.975 (`out/rv3_kicked_remedy_D_8b0be643_Float32.out`). Past the many-steps
  edge that declaration holds x, px, y and z but not py: at 0.6 rad per step and 64 steps (h 76.8, 38 rad per pass)
  Float32 reads py 77.8 ulps against 64.0, X red (`out/rv3_kicked_point_D_8b0be643_F32_h76.8.out`; the many-steps
  declaration is not D's, the base not read).
  Float64, N 2000, CPU arm (`probes/rv3_kicked_remedy.jl`, `probes/rv3_kicked_point.jl`;
  `out/rv3_kicked_remedy_D_8b0be643_Float64.out`, `out/rv3_kicked_point_D_8b0be643_F64_h*.out`, the 8000-particle
  read `out/rv3_kicked_point_D_8b0be643_F64_h12_n8000.out`). Still open: state the
  limit by the body's total angle per pass and its step count (a multi-radian kicked body below the many-steps edge),
  and drop "more body steps" as its remedy below 32 steps.
- Status: resolved on D's branch before landing (`49e84d64`, `2d619513`; on main since `7fa7721f`): the limit stated by
  the body's total angle per pass and its step count, "more steps" dropped as its remedy, the set's row moved to 3 rad per
  pass in 8 steps; py past the many-steps edge measured (A, at most 0.24, on bodies to 3 rad per pass) and the 76.8-rad
  body named beyond the limit. Read on the commits; the numbers the text quotes are RV3-19's.

### RV3-19 (Note, D, on main `7fa7721f`; resolved before landing by unit P's `52020d86`): the kicked body's limit quotes one precision's worst, and B where its scan read A

- Code: `src/elements/lattice_magnets.jl` (`49e84d64`), the quarter turn's guard note: "below the many-steps
  declaration's edge of 32 steps a kicked body turning more than 3 rad per pass reads B (... A up to 4 rad per pass, at
  most 0.74 of C_A max(envX, 1); 1.00 at 6 rad with 24 steps in Float32; B at 12.4 rad ...)"; the cause's why: "reads B
  beyond about 3 rad per pass ... A up to 4 rad".
- Claim, from D's own scan (`D/out/kicktotal_*_n2000_*.out`, the SUM lines; the same as RV3's `kicked_point` reads): the
  worst per total angle over 2 to 31 steps is, Float64 / Float32, 0.64 / 0.45 at 0.5 rad, 0.24 / 0.27 at 1, 0.60 / 0.60
  at 2, **0.946 / 0.741 at 3** (24 / 4 steps), 0.45 / 0.54 at 4, **0.978 / 0.998 at 6** (24 steps), 0.41 / 0.32 at 8 with
  4 to 31 steps (81 / 67 at 2 steps, the quarter-turn band, 2 rad per body step), and B only at 12.4 rad (1.11 to 1.99 from
  8 steps / 1.02 to 2.29 from 16). So "at most 0.74 up to 4 rad" is the Float32 worst (Float64 reads 0.946 at 3 rad, 5 %
  under X), and "more than 3 rad per pass reads B" names 4 to 8 rad, which read A at 4 to 31 steps. Conservative as a
  limit (nothing is declared), but the onset it states is not the one measured, and the set's row at 3 rad in 8 steps
  sits next to a 0.946.
- Direction: quote both precisions ("A up to 8 rad per pass at 4 to 31 steps, at most 0.98 / 1.00; B at 12.4 rad from 8
  steps and at 2 steps in the quarter-turn band") or state the limit as the scanned range's edge (between 8 and 12.4 rad).

### RV3-20 (Minor, D, on main `7fa7721f`; resolved before landing by unit P's `52020d86`): the pitched frame's exact bound, 32768 at any pitch above zero, holds x, px and py of slightly pitched magnets where X alone would; only z needs it there

- Brief's line: the coordinator's relay of D's report ("the bounds that widened by the rule deserve your eye: pitched exact
  8192 -> 32768"); the invariant "A fix has a blast radius you did not measure".
- Code: `src/elements/misalignment.jl`, `_declared_class(::MisalignedElement, turns, tracked)`: the pitched frame's cause
  `(:x, :px, :py, :z)`, exact `(32768, 32768)` for any pitch sine above zero, while its CPU-against-CUDA bound is scaled
  by the quantum ulp(sin pitch) and declared only from a pitch sine of 2^-14 (RV3-2's resolution).
- Claim (`probes/rv3_pitch_ratio.jl` on main exported, N 400, CPU arm, the witness ratio d / (C_A(P) max(envX, 1)) per
  coordinate; quadrupoles 0.4 m k1 0.8 and 2 m k1 2.5, sextupoles 0.25 m k2 6 and 1 m k2 20, an octupole 0.3 m k3 300,
  pitched in x and in y; `out/rv3_pitch_ratio_main7fa7_{Float64,Float32}.out`, `out/rv3_pitch_ratio_coords_main7fa7_Float64.out`):
  below the CPU-against-CUDA threshold (pitch sines 1e-6, 1e-5, 3e-5, 6e-5) x, px and py read at most 0.31 of X's bound
  in Float64 and every coordinate at most 0.45 in Float32: the declaration is not needed there, and it holds them at
  32768, 500 times their reading (8192 on the base, the same shape); from 1e-4 py grows (0.92 on the y-pitched sextupole,
  554 / 614 ulps at 1e-3, 4.6e3 / 4.9e3 at 10 mrad), the B the cause exists for. But z in Float64 reads B on the strong
  magnets at every pitch, and not monotonically: the 2 m quadrupole 1.62 at 1e-6, 1.40 at 3e-5, 3.34 at 6e-5, 1.00 at
  1e-4 (0.23 at 1e-5); the 1 m sextupole 1.28 / 1.08 / 2.63; the octupole 1.11 at 6e-5 (the unpitched magnets, a 1e-12
  offset, at most 0.45). So the constant exact bound is needed on z in Float64 at any pitch, which is D's reason ("the
  exact B is not monotonic"), and not on x, px and py below about 1e-4: on every slightly pitched magnet X no longer reads
  x, px or py, where the scaled CPU-against-CUDA bound keeps G's sensitivity. (`probes/rv3_pitch_exact.jl`,
  `out/rv3_pitch_exact_main7fa7_*` and `out/rv3_pitch_dense_main7fa7_*`: the raw ulps behind it; a first reading of the
  two small magnets alone said "the B starts near 1e-3" for every coordinate, corrected here by the strong ones' z.)
- Also read (D's finding "in Float32 the pitched frame is declared on offset-only curved frames because of a spurious pitch
  sine"): a 1 m sector bend of 0.1 rad with only an x offset of 1e-5 or 1e-4 has pitch sine 7.45e-9 in Float32 (0 in
  Float64, 0 for the 3 m bend) and so takes the pitched cause, its py held at 32768 where it reads 1.7 to 2.4.
- Direction: split the cause's coordinates by pitch: z bounded at any pitch (Float64), x, px and py from a pitch sine of
  2^-14 (or scaled by the quantum); in Float32 all four from the threshold; and form the frame's pitch sine so that an
  offset-only frame reads 0 in Float32. Relayed to the coordinator for unit P, which the coordinator launched on RV3-19
  and RV3-20.

### D: checked and found sound

- RV2-10: the gate reads survival at the read's turns through one hook (`_ROUNDING_SURVIVAL`), the wrappers pass the turns
  and the tracked op on; on D's head every one of 16 magnets surviving fewer than 3 turns is declared at its turns and green
  at N 400, the base's two reds (a 3 m exact body of 64 steps, px 1.28; of 48 steps at k1 1.5, 1.08) among them
  (`out/rv3_survival_D_preview_Float64_n400.out`, `out/rv3_survival_Float64_n400_base.out`); the one-argument
  `_declared_class(op)` keeps 3 turns, so the dying drift-kick bodies' testset (`elements_tracking.jl`, "declare nothing")
  reads as before.
- The pitched frame's re-derived bounds hold on 20 kinds and strengths D's scan left out (a drift, a solenoid, a bend,
  thin magnets, short strong magnets, the PTC cavities), pitched 9.9 mrad: at most 7598 ulps from exact, 3584 CPU against
  CUDA, so 32768 / 16384 by the rule (`out/rv3_pitch_kinds_*_n2000_base.out`); beyond 10 mrad the B to 50 mrad reads at
  most 1934 on four magnets (`out/rv3_pitch_beyond_*`), D's limit documented, its beyond rows asserted undeclared.
- The face cause's removal: every faced rolled bend read (12, Float32, N 2000) stays declared by the misaligned curved
  element, z at most 201.7 ulps (`out/rv3_face_Float32_n2000_base.out`); the curved element's raised Float32 bound
  (65536) follows a B that is the misalignment's (the 3 m bend aligned reads 0.29, with a 1e-7 offset 83 times the bound,
  `out/rv3_curved_offset_*_n400_base.excerpt.out`).
- The kicked quarter turn's beyond row: undeclared on D's head, X reads B (envX about 1.0 to 1.2 on its coordinates, so
  "a design signal (category B)"); no row of the set has kicks at 1.56 rad per step or more
  (`out/rv3_set_regimes_Float64_base.out`).
- D's 86 rows of the set (pitches, offsets, translations, F7, RV2-10, RV2-12, quarter turns, tilts, faces, misalignments,
  survival) judged as the suite judges them on D's head, Float64, N 400, CUDA active: none red
  (`out/rv3_set_rows_D_preview_Float64.out`).

## Unit S (`b452b492`, `1b808792`, then `4ca610d3` on S's branch, read before integration, where time allowed)

### RV3-11 (Note, S; resolved before landing by `1b808792`): the dual rule's accuracy claims, read on a wider grid

- Code: `ext/OctopusForwardDiffRules.jl` (`efd1cefd`), the rule's comment: "in the upper half plane at most 6.7 eps of
  Float64 and 0.49 of Float32 from the 256-bit w' for |z| from 1e-3 to 1e4 ... second derivatives at most 12.8 / 6.7".
- Claim (`probes/rv3_dual_rule.jl`, w' by a dual of x -> w(x + i y) and w'' by a dual of duals against the 256-bit
  derivatives, 91 angles x 20 radii per band, |z| 1e-3 to 1e4; `out/rv3_dual_rule_S_preview.out`, the rule's file equal to
  the commit's): w' at most 8.60 eps of Float64 at (0.342, 0.9397) (|z| 1.0003, just inside the N = 48 derivative's
  region) and 7.62 at (0, 0.794) in the identity's; w'' at most 20.43 eps of Float64 at the same point, 8.82 of Float32 at
  (1.203, 0.3224); against the base's 2.6e8 / 2.0e16 at |z| 1e3 to 1e4 (`out/rv3_dual_rule_base.out`). The kick's
  Jacobian on RV2's grid: 1.03e4 eps at eta 0.001 (8.25e4 on the base), 861 at 0.01, 249 at 0.05, 42 at 0.2, 9.1 at 0.8;
  Float32 at or below the base's. The fix is sound; the comment's bounds are a grid's, short by 1.3 to 1.6 times on the
  |z| = 1 seam.
- Direction: quote the seam (8.6 / 20.4 eps of Float64) or the grid the numbers hold on.
- Status: resolved on S's branch by `1b808792` (no code change): the comment quotes 8.6 / 0.50 and 20.4 / 8.8 eps with
  the seam named, and the dual-rule testset reads RV3-11's three worst points and three rings at |z| = 1 - 1e-9, 1 + 1e-9
  and 1.0003, its bounds (16 / 1 on w', 32 / 16 on w'') unchanged. Read on the commit, not re-run.

### RV3-13 (Minor, S; resolved before landing by `4ca610d3`): a solenoid with multipoles at nst 1 loses the pi band's declaration it read within

- Brief's line: "S's ... solenoid".
- Code: `src/elements/solenoid.jl` (`b452b492`), `_declared_class(op::Solenoid{M,T,N})`: `N == 0 || return nothing`; its
  comment: "B at nst 2 from 1.5 to 6.0 rad per step ... growing with nst; A at nst 1, and at nst 2 below 1.5 rad per step"
  and "Its Strang loop applies 2 nst body maps (each with its two edge conversions) per pass, and their roundings add up
  past X".
- Claim: a solenoid with a quadrupole of 0.2 at nst 1 (L 0.8, ks = 2a / (L / 2) for a rotation `a` per body step) reads
  inside the band what the plain solenoid reads there, the band's own cause, and the base's declaration held it: on the
  base declared and green at 3.05 / 3.1 / 3.14 / 3.2 rad (worst 0.90 / 1.74 / 4.35 / 1.19 of C_A max(envX, 1), px 360
  ulps at most, under the band's 1024); on S's head the same readings, undeclared, X red at 3.1, 3.14 and 3.2 in Float64
  (5, 6 and 2 violations) and from 3.05 in Float32 (1.01 / 1.82 / 4.74 / 1.14). Outside the band nst 1 reads A in both
  precisions (0.29 to 1.00 at 1, 2, 2.9, 3.0, 3.3, 3.5 rad; Float32 0.997 at 2 rad). S's own scan shows the same:
  `S/out/s_solenoid_scan_summary.out`, "nst 1 kn (0.0, 0.2)", 4.35d / 4.84d at 3.14 (the declared column the base's). So
  the narrowing turns a multipole solenoid that the census's rule held (the band's bound over every turn read) into a
  red, and the limit's sentence "A at nst 1" holds outside the band only. Loud (X names it), not silent; no row of the set
  is such a magnet.
- Reproduction: `probes/rv3_solenoid.jl Float64|Float32 2000 nst1 0.8 <angles>` on S's head exported
  (`out/rv3_solenoid_S_F64_2000_nst1.out`, `out/rv3_solenoid_S_F32_2000_nst1.out`) and on the base
  (`out/rv3_solenoid_base_F64_2000_nst1.out`), CPU arm (X reads either arm; the CUDA arm not run).
- Direction: keep the band declaration where its bound holds (nst 1, the Strang loop's one kick between two half
  rotations: `N == 0 || op.nst == 1`, measured at the band's angles), or state in the limit that a multipole solenoid in
  the band reads B at every nst, nst 1 included.
- Status: resolved on S's branch by `4ca610d3` (the cause holds for `N == 0 || op.nst == 1` again). Re-read on the
  commit exported, with RV3-14's below.

### RV3-14 (Minor, S, pre-existing; resolved before landing by `4ca610d3`): the plain solenoid's B reaches past the band's upper edge

- Brief's line: "S's ... solenoid" (S's commit message: "the plain solenoid reads A outside the band at every angle (at
  most 1.00) and within its declared 1024 inside it").
- Code: `src/elements/solenoid.jl`, `_DECLARED_SOLENOID_PI_BAND = 0.1` (F2's onset scan of the third session: "B from
  3.1 to 3.15 ... and A again from 3.3"), unchanged by S.
- Claim: between the band's upper edge (pi + 0.1 = 3.2416) and F2's and S's next grid point (3.3) the plain straight
  solenoid reads B undeclared in Float64: L 0.8 at 3.25 rad per step px 69.7 ulps against 64.0 (8000 particles; 68.2 at
  2000, 1.066) and at 3.26 px 74.0 against 68.8 (1.075, both N); L 0.3 at 3.25 px 81.9 against 77.2 (1.06); 3.27 to 3.3
  read 0.72 to 0.997 (3.28: 0.997 / 0.998). The same on the base (`out/rv3_solenoid_base_F64_2000_plain08_edge.out`:
  1.066 / 1.075 at 3.25 / 3.26). Float32 reads A there (0.78 at 3.26). The lower edge holds (3.03: 0.85 to 0.91, both N).
  Inside the band the plain rows read within 1024 (3.14: 3.8 / 9.3 of the bound at L 0.8 / 0.3, px and py under 1024).
- Reproduction: `probes/rv3_solenoid.jl Float64 2000|8000 plain 0.8|0.3 <angles>` (`out/rv3_solenoid_S_F64_2000_plain08.out`,
  `out/rv3_solenoid_S_F64_8000_plain08_edge.out`, `out/rv3_solenoid_S_F64_2000_plain03.out`,
  `out/rv3_solenoid_S_F32_2000_plain08.out`), CPU arm.
- Direction: widen the band's upper side to where the scans read A (3.3, 0.16 from pi; the lower side holds at 0.1), or
  quote the edge's B as a documented limit; scan the edge at 0.01 rad before choosing.
- Status: resolved on S's branch by `4ca610d3`: S re-scanned the band at 0.01 rad (2.95 to 3.40, L 0.1 to 6 m, both
  precisions and arms) and moved it to pi - 0.13 .. pi + 0.16 (the lower side short too: B from 3.03 at L 0.3), its exact
  bound 1024 -> 16384 by the census's rule (3012 ulps of px / py on a 0.1 m solenoid at pi, red on the base as well). Re-read
  on the commit exported (`probes/rv3_solenoid_band.jl`, the plain solenoid and a quadrupole at nst 1, L 0.1 / 0.3 / 0.8 /
  2.0 m, at 3.00, 3.01 | 3.02, pi, 3.29, 3.30 | 3.31 to 3.35 rad per body step, N 2000, CPU arm;
  `out/rv3_solenoid_band_S_4ca610d3_{Float64,Float32}.out`): every instance outside the band A in Float64 (at most 0.987;
  one at exactly 1.000, a quadrupole at nst 1, L 2.0, 3.32 rad, py 64.0 ulps against 64.0), inside it declared and within
  16384 (L 0.1 at pi 2397 / 2571 ulps, L 0.03 3457 / 3368, Float64 / Float32); in Float32 one red outside, x 1.02 at 3.32
  rad (a quadrupole at nst 1, L 0.8): one of the six S names in the cause's comment as staying red (x is not the cause's
  coordinate). RV3-13's magnet and the 3.25 / 3.26 rows read declared and green there (S's `S/out/s_solenoid_rv3_after.out`).

### RV3-17 (Note, S; resolved before landing by `b896a66f`): the band's new bound is set by 0.1 m solenoids and applies to every solenoid in the band

- Code: `src/elements/solenoid.jl` (`4ca610d3`), the cause's exact bound `(16384, 16384)` on px and py (1024 before),
  "by the census's rule ... 3012 x 4 to a power of 2", from a 0.1 m solenoid at pi per body step.
- Claim: the reading inside the band grows as the solenoid shortens (at pi per body step, px / py ulps of their scale,
  Float64: L 2.0 130, L 0.8 348 / 435 (plain / a quadrupole at nst 1), L 0.3 964 / 1384, L 0.1 2397 / 2318, L 0.05
  2723, L 0.03 3457; `out/rv3_solenoid_band_S_4ca610d3_Float64.out`). The bound is the shortest magnet's: on solenoids of
  0.8 m and more, which the base held at 1024 (and which read at most 465 in either precision), it is now 35 times their
  reading. A 0.03 m solenoid turning pi per step (ks about 209 per metre) reads 3457, still within 16384. As RV3-15, one
  cause for magnets whose worst readings differ by 25 times.
- Direction: a guard reading the length (or ks, the quantity the reading scales with) that keeps 1024 on the long
  magnets and 16384 on the short ones; or state the cost in the cause's why.
- Status: resolved on S's branch by `b896a66f`: the band's cause split on |ks| (the
  edge's k y term, which the reading follows rather than L): up to 8.5 per m exact 2048 (worst 404 / 279), 8.5 to 140
  per m 16384 (3012 / 3008), above 140 per m undeclared with a beyond row (the 0.03 m solenoid at pi); red first by a
  planted 1000-eps defect on px and py of the plain kernel, green under the single 16384 on `4ca610d3`, red (2650 ulps
  against 2048) on a 2 m solenoid after. Re-read on S's rebased head `999b8340` exported (`probes/rv3_solenoid_band.jl`,
  `out/rv3_solenoid_band_S_999b8340_{Float64,Float32}.out`): every band instance declared and within its cause's bound
  (L 2.0 and 0.8 at pi, |ks| 3.1 and 7.9: px / py 130 and 348 ulps under 2048; L 0.3, 0.1, 0.05: up to 2723 under 16384),
  the 0.03 m solenoid at pi (|ks| 209) undeclared and X red (px / py to 3460 ulps), the edges as on `4ca610d3`.

### S: checked and found sound

- RV2-11: the suite's set reports a moved pin (`_rounding_instance_set`), the moved row judged at min(pinned, derived)
  turns and red by name in the turns testset; on F4's planted defect (RV2's prelude) the Float32 file judged every row and
  ran its other blocks green, the turns block red by name (7 rows) with one error inside a `@test` (the long magnet's own
  pin probe built through the refusing form): read in S's `S/out/s_pin_prelude_f32_fix.out`, not re-run.
- RV2-13 (a): w(Inf, Inf), w(-Inf, Inf) now (0, 0) in Float64 on both routes (NaN on the base), as in Float32; finite,
  NaN and far arguments unchanged (`out/rv3_s_edges_S.out` against `out/rv3_s_edges_base.out`). S's one-line change is in
  W's file (`SpecialMath.jl`), beside W's: the coordinator's merge.
- The reader's printing: `_rounding_fmt(1.2999999999999999e-73)` = `1.3e-73` (the base's printed every digit).
- The solenoid with multipoles a documented limit: S's own dense scan (`S/out/s_solenoid_scan_summary.out`: 19 step
  angles from 0.25 to 6 rad, L 0.8 to 6 m, nst 1 to 8, quadrupole and sextupole content, both precisions and arms, N 2000)
  reads B at nst >= 2 on most angles and inside the band up to 15 times the bound, so a bound by the rule would grow with
  nst; the plain solenoid reads within its 1024 inside the band. RV3 re-read nst 1 and the plain solenoid's edges only
  (RV3-13, RV3-14), on S's head exported (`git archive 1b808792`); the nst >= 2 scan not re-run.
- S's other commits read, not re-run: `eab57450` (the near-round moments' series sized to the precision: a compile-time
  branch keeps Float32 / Float64 and their duals at their old counts, bitwise unchanged by S's fingerprints; BigFloat
  sums 77 terms at 256 bits; `_near_round_moments_3_11` left at 25, reported by S), `9c8896e7` (the Forest-Ruth tripwire
  parses src/ and allow-lists the occurrences of `_FR_`: the trees of W, D and S each hold the same 21 occurrences, D's
  `_max_body_step` unchanged, so the allow-list survives the integration).

## The integrated tree

### Baseline: the base's two rounding files without CUDA

On the base exported (`git archive 04d71c19`), each file under the driver with the structural core beside it,
`CUDA_VISIBLE_DEVICES=`, 4 threads, NUMA node 1 (`probes/run_rounding_nocuda.sh`; the accounting excerpts by
`probes/suite_excerpt.py`: `out/suite_rounding_float64_base04d71c19_nocuda_excerpt.out`,
`out/suite_rounding_float32_base04d71c19_nocuda_excerpt.out`): both green, "every testset ran exactly once" (units
expected 37 / 32, exactly-once violations 0), wall 20.6 / 16.8 min; the reader's set judged 1164 + 1 Broken (the CUDA
half, skipped loudly) of 1165 in each precision, the declared classes 80 + 1 / 79 + 2 of 81; NAMED: CPU against CUDA NOT
RUN 291 in each, 5 other (the task-managed class point's two unjudged turns, a declared CPU-against-CUDA bound unread
without CUDA, RV-7 (c)'s category C, the 28 suite files not run). The reference the integrated tree's run is compared
with (`probes/suite_compare.py`).

### A preview of the integration: RV3's own merge of the three units' sources, without CUDA

Before the coordinator's integration, RV3 applied the three units' source diffs against the base (`git diff 04d71c19
<head> -- src test ext validation` of W's `b265a55d`, D's `8b0be643`, S's `4ca610d3`, in that order) to a copy of the
base export; two of S's hunks did not apply over D's (S's beyond row in `_rounding_declaration_beyond_rows` and its
witness-table entry for the widened band, with S's `_rounding_sig` line in `rounding_suite_judge`) and were merged by
hand, S's text over D's context. Not the coordinator's tree: an early reading of what the three units' changes do
together. Both rounding files, `CUDA_VISIBLE_DEVICES=` (`out/suite_rounding_float64_previewWDS_nocuda_excerpt.out`,
`out/suite_rounding_float32_previewWDS_nocuda_excerpt.out`, held to the base's by `probes/suite_compare.py`):

- Float64: both workers ok (3741 passes, 0 failed, 0 errored, 3 broken: the CUDA half's visible skips), 38 units, 0
  exactly-once violations, 21.7 min; every base row present, one new (D's survival-hook testset, 58 / 58), the set's
  judge 1228 + 1 of 1229 (1164 + 1 on the base), the declared classes 93 + 2 of 95, the turn pins 325 (299). The
  accounting testset failed 2 of 10 on its settings check only: the parent recorded `commit` de6813f7 and the workers
  3055bb5b, because the export sat under `result/` inside the main checkout, `pw_commit` (`git -C <dir> rev-parse HEAD`)
  read the enclosing checkout's HEAD, and unit W landed on main during the run. An artifact of where RV3 put the tree (the
  driver caught a real change of the recorded fact); it says one thing about the driver: a tree inside another checkout
  records that checkout's commit. The integrated tree's run is exported outside any checkout.
- Float32: green ("Testing Octopus tests passed"), 32 units, 0 exactly-once violations, 17.5 min; every base row present;
  the set's judge 1228 + 1 of 1229, the declared classes 81 + 3 of 84, the turn pins 325.
- NAMED: CPU against CUDA NOT RUN 307 per precision (291 on the base: the set grew by 32 rows per precision); the other
  named lines the base's plus the declared CPU-against-CUDA bounds without a CUDA reading (the many-steps, the quarter turn
  and the pitched frame in Float32; the quarter turn and the pitched frame in Float64).

### The integrated tree without CUDA: main `bc63cee7` (W, D and S landed), its source read on `999b8340`

The coordinator landed S by fast-forward: main `bc63cee7` is S's rebased head `999b8340` plus S's report (`git diff
--stat 999b8340 bc63cee7 -- src test ext validation` empty). RV3 ran both rounding files on `999b8340` exported to `/tmp`
(outside any checkout: `pw_commit` reads "unknown" in parent and workers alike), `CUDA_VISIBLE_DEVICES=`, 4 threads, NUMA
node 1, 06:41 to 07:20 (`probes/run_rounding_nocuda.sh`; `out/suite_rounding_float64_WDS999b8340_nocuda_excerpt.out`,
`out/suite_rounding_float32_WDS999b8340_nocuda_excerpt.out`, held to the base's by `probes/suite_compare.py`):

- Float64: "Testing Octopus tests passed"; core.jl ok (405 passes, 1 broken), rounding_float64.jl ok (3751 passes, 0
  failed, 0 errored, 3 broken), 38 testset units expected, 0 exactly-once violations, 21.0 min. Every base testset
  present and one new (D's survival-hook testset); the set's judge 1228 + 1 broken of 1229 (1164 + 1 on the base), the
  declared classes 103 + 2 of 105 (80 + 1 of 81), the turn pins 325 (299).
- Float32: green; rounding_float32.jl ok (3542 passes, 0 failed, 4 broken), 32 units, 0 exactly-once violations, 17.2
  min; every base testset present; the judge 1228 + 1 of 1229, the declared classes 91 + 3 of 94, the turn pins 325.
- Skips, named: CPU against CUDA NOT RUN 307 per precision (291 on the base: 32 rows more per precision), the CUDA
  halves' Broken; other NOT JUDGED lines 6 per precision (the base's 5, plus the declared CPU-against-CUDA bounds read
  without CUDA: the quarter turn and the pitched frame in Float64; the many-steps, the quarter turn and the pitched frame
  in Float32), and the 28 suite files the `only=` run does not run.
- Not run by RV3: the CUDA-active reads and the gate (the coordinator's), and unit P's delta (below), which lands after
  this tree.

### Unit P (`52020d86` on P's branch, on main `bc63cee7`; read exported, before it landed): RV3-19 and RV3-20

- RV3-20: the pitched frame split into "a pitched frame's face offset" (z; exact 8192 at any pitch in Float64, 4096 from
  2^-15 in Float32; P traced the z B to `_misalign_frames` forming L/2 - (L/2) cos p as a difference near L/2) and "a
  pitched frame's momenta" (x, px, py; exact 32768 from a pitch sine of 2^-15, one binade under 2^-14 because a 3 m
  octupole read py 1.08 at 6.1e-5; CPU-against-CUDA unchanged from 2^-14); the misaligned curved element's Float64 bound
  16384 -> 32768 (a pitched bend's x and px below 2^-15 now its alone). Re-read with RV3's probes on the commit
  (`out/rv3_pitch_ratio_P_{Float64,Float32}.out`, `out/rv3_pitch_exact_P_Float32.out`): below 2^-15 x, px and py
  undeclared and within X (at most 0.26 of C_A max(envX, 1) in Float64, 0.48 in Float32), z under the face-offset cause
  in Float64 at every pitch (1.6 to 3.3 of X, far under 8192), Float32 below 2^-15 undeclared and every coordinate within
  X; the Float32 offset-only 1 m bend takes no pitched cause (pitch sine 7.45e-9), its py read by X, green; no
  violation on any instance. Resolved.
- RV3-19: the limit's text states the measured onset (A up to 8 rad per pass at 4 to 31 steps, at most 0.978 / 0.998;
  B between 8 and 12.4 rad and at 2 steps from 8 rad), with Float32's missing points re-measured. Read on the commit.
  Resolved.
- P's two rounding files (its commit message: recorded in its next commit) and the gate were not read by RV3.

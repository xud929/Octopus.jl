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
| RV3-1 | Major | The wide Float64 strong beam's documented limit, beyond the near-round range, is the Float64 w's own error near the origin: with w correctly rounded the limit's witness (eta 0.3) reads 0.956 of the bound and every eta from 0.2 up A (0.49 to 0.96), against 3.0 to 7.2 on the tree; the note's "the cancellation, not the evaluator, sets the floor" holds pointwise, not for the reader's beam, and the proposed remedy (a near-axis quadrature) misses the cheaper one in W's own file | W |
| RV3-2 | Major, resolved before landing | The pitched frame's declared CPU-against-CUDA bound (16384 at any pitch) blinded G to a planted 4096-ulp device defect at a 1e-6 pitch the base caught at 256; unit D scaled the bound by ulp(sin pitch) (`8ce7fa79`) on the relay | D |
| RV3-3 | Major, resolved before landing | Unit F7's translated quadrupole, the scaled translation's planned witness row, loses 298 of 400 particles at its second turn: the survival check read the bare magnet; unit D tracks the placement wrap (`f3cdddb3`) on the relay | D |
| RV3-4 | Minor, resolved before landing | A translated strong magnet reads B on px and py, which the translation did not bound (pre-existing); unit D names them (`f3cdddb3`) | D |
| RV3-5 | Minor | The kicked body's quarter-turn B starts at 1.553 rad per body step, below the documented limit's 1.56 and its remedy "more body steps take it below 1.56" | D |
| RV3-6 | Note | Two accuracy claims of the Float64 w a wider grid reads past: 2.61 eps on the fraction's own x = 6, y = 1 edge (docstring: 1.95 on the whole region), the device 4.47 ulps of \|w\| from the host at the x + y > 2e8 shortcut (docstring: within 3.2 eps) | W |
| RV3-7 | Note | The new tails row is declared (bound 1024): it read 23.5 ulps on the base's w and 8.4 on W's, so it cannot see w's zone; the zone's guard is the Faddeeva testset's points | W |
| RV3-8 | Note | The Float64 factor 8 is measured through W's w: the observed 3.32 falls to 2.50 with w correctly rounded and the sweep's force error from 8.07e-12 to 1.14e-12; 8 sits above both (sound) | W |
| RV3-9 | Note | A stale NFS copy of W's runner committed as evidence (`W/probes/.nfs000000005f0aa96600013138`) | W |

(Counts, the remaining units' parts and the integrated tree follow below as each is done.)

## Unit W (`4a15e55e` on W's branch, read before integration; its source identical to the working tree RV3 previewed)

### RV3-1 (Major, W): the wide Float64 strong beam's documented limit is, beyond the near-round range, the Float64 w's own error near the origin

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

### RV3-6 (Note, W): two accuracy claims a wider grid reads past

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

### RV3-7 (Note, W): the tails row is declared, so it cannot guard w's zone

- Code: the row "strong beam near round, eta 0.001, narrow (the reader's beam to 6 sigma, w's continued fraction zone)",
  eta 0.001 below 0.2: declared, px and py bounded by 1024.
- Claim: it read 23.52 ulps on the base's w (RV2's `rv2_w_reach_rows.out`) and 8.41 on W's; the narrow beams read at most
  11.3 at any eta on W's tracking (`out/rv3_near_round_w_emul_Float64_*.out`): a w 40 times worse in the zone stays green
  there. W's commit says it is green on the base and "kept as a guard"; the zone's guard is the Faddeeva testset's (2b)
  points (red on the base, 22.6 eps at (46.3, 44.7)).
- Direction: call it a coverage row in its comment, the zone guarded by (2b).

### RV3-8 (Note, W): the Float64 factor 8, measured through W's w

- Code: `src/elements/strong_beam.jl`, `_near_round_conditioning_factor(::Type{Float64}) = 8.0`; the theory note's
  section 7.
- Claim: the validation at factor 8 (W's tracking emulated on the base, `out/rv3_near_round_validation_w_emul.out`, CUDA
  active, exit 0; W's own run the same): observed 3.32 (ratio 0.41), the outer series response error 9.58e-12 against the
  exact side's 2.81e-12, CUDA parity 6.5e-13; with the host's w correctly rounded
  (`out/rv3_near_round_validation_factor8_rounded_nocuda.out`): 2.50, 2.12e-12, the sweep's force relative error 1.14e-12
  against 8.07e-12. So a quarter of the measured factor is still w's error, 8 sits above both readings (the convention
  holds) and the balance falls at about 0.74 of the edge, inside the blend: conservative. Sound; recorded so the note can
  say what the 3.32 holds.

### RV3-9 (Note, W): a stale NFS file committed as evidence

- `docs/history/simplification_batch_s4_2026_12_13_evidence/W/probes/.nfs000000005f0aa96600013138` (21 lines, an old copy
  of W's `run_logged.sh`, an NFS placeholder of a file deleted while open) is in `4a15e55e`. Direction: drop it at
  integration.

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

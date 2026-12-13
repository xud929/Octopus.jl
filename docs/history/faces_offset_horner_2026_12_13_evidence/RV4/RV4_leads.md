# Reviewer RV4: leads on the faces' offset and Horner loop session (2026-12-13, read-only)

The session's independent review (`docs/HANDOFF.md` section 8: one reviewer over units F and H, at xhigh, before the
gate; briefs `result/faces_offset_horner_2026_12_13/briefs/{common,brief_RV4,brief_F,brief_H}.md`). Format of
`docs/comprehensive_audit.md` and of the fourth session's `../simplification_batch_s4_2026_12_13_evidence/RV3/RV3_leads.md`:
each lead with its id, severity, the brief's line and the code anchor, the claim, the reproduction and its output, the
suggested direction (never a patch). Probes in `probes/`, outputs in `out/` (first lines of each: the command, the
pinning, the tree, the GPU's co-tenants). Every Julia run through `result/faces_offset_horner_2026_12_13/bin/jl-RV4` (a
depot of its own) by `probes/run_logged.sh`, `numactl --cpunodebind=1 --membind=1`; bulk logs in
`result/faces_offset_horner_2026_12_13/RV4/`, excerpts here (`probes/rv4_excerpt.py`). Baselines on the session's base
`465e4705` (a detached worktree under `/tmp/claude-octopus-fh/RV4/base`); a unit's work before it landed read from its
agent worktree (named in each output's header with its HEAD) or through a prelude installing its variant in the probe's
process only. No file outside this directory changed.

## Summary

| id | severity | one line | unit |
|---|---|---|---|
| RV4-1 | Minor | The red-first test's 256-bit reference is the tree's own frames compiled in BigFloat, which run the new `_misalign_matrix_delta`: a defect in the delta that both arms share passes it. Planted: the `:bmad` delta composed in MAD-X's order (the faces moved sideways by 0.44 mm on a 3 m quadrupole pitched 1 mrad and rolled 0.3) passes 4074 of its 4075 assertions (the one failure Float32 rounding noise, 2.90e-10 against 2.33e-10), "Misalignment maps", the curved-girder identity and "PTC consistency"; the cross term dropped passes all 4075 and is caught by "PTC consistency" alone. An independent 512-bit reference reads both at 1e9 to 1e15 ulps | F |
| RV4-2 | Minor | (pre-existing, fixed by F's form, not pinned) A straight magnet with a z offset alone reads B on z undeclared on the base: z formed as (L/2 + dz) - L/2, an ulp of L/2 on dz; up to 31.9 / 55.3 of C_A max(envX, 1) (Float32 / Float64; 23.4 on a 10 m quadrupole at z_offset 1e-3, 6.0 on 3 m); on F's tree every one of the 150 instances per precision of the same scan reads z within X (at most 0.56). F's test pins no z offset | F |
| RV4-3 | Note | (pre-existing, H's file; not caused by any variant) On the elliptic kick's own Faddeeva arguments the device's Float64 w reads up to 4.15 eps of \|w\| from the host's (at z = (1.198, 0.0264), Weideman's form), above the docstring's "within 2.6 eps of \|w\|" (W's grid) and the 4 eps bound of the suite's block (2c), which holds on its own grid; each arm is within 4.2 eps of the 256-bit w there, inside the docstring's "within 5.0 eps" | H |
Counts so far: 0 Critical, 0 Major, 2 Minor, 1 Note. (The review continues; this table is updated as leads are
reproduced.)

## Unit F (read on its agent worktree, wip commit `297ae792`, before it landed)

### RV4-1 (Minor, F, on F's `297ae792`): the red-first test's reference shares the new delta

- Brief's line (brief_RV4, item 1): "Is the new form exact where it claims to be, on geometry F did not use"; the
  lessons "A check that shares code with what it checks inherits its defects" (`docs/experiences.md`, "A verification
  that nudges every input at once cannot see a narrowed term") and "A regression test that has never been shown to fail
  on the defect it guards proves nothing" (`docs/comprehensive_audit.md`, Absolute Rules).
- Code: `src/elements/misalignment.jl` at `297ae792`: `_misalign_matrix_delta` (W - I from sines and versines, the
  product's delta composed as A + B + A B in `_misalign_matrix`'s order) and its use in `_misalign_frames` /
  `_misalign_frames_from` (`o_in = Ac (d + Wd Xen)`, `o_out = -Q_ex' Ac (d + Wd Xex)`); the axes `Q` still come from `W`.
  The new testset "A pitched frame's faces' offsets are formed from small quantities, within a few ulps of their 256-bit
  values" (`test/suite/elements_tracking.jl`) compares each offset with `compile_runtime(_cross_backend_in_precision(s,
  BigFloat))`, the same `_misalign_matrix_delta` evaluated in 256 bits, and the on-axis particle's z with the same
  compiled BigFloat element; its curved and girder block likewise; the curved-girder identity
  (`test/suite/lattice_machine.jl`, "Nested lines have length, ...", item (4)) compares the two frame routes, both of
  which take the same `Wd`.
- Claim: the test reads the rounding of the new form, not its geometry. A delta that is wrong in exact arithmetic is
  wrong identically in both arms, and the axes (from `W`) and the offsets (from `Wd`) can then disagree without any
  assertion of the testset noticing.
- Reproduction (two planted defects, this process only, `probes/rv4_plant_delta_order.jl` and
  `probes/rv4_plant_delta_cross.jl`, each through the extraction runner's `OCTOPUS_EXTRACT_PRELUDE` on F's worktree, and
  through `probes/rv4_frames.jl`, whose reference is independent: 465e4705's frame composition evaluated in 512 bits on
  the arm's T-rounded parameters, the delta never used):
  - (a) the `:bmad` delta composed in MAD-X's order (`R_z R_x R_y`), the axes kept in Bmad's: with a roll and a pitch
    the faces move sideways at first order in their product, 4.4e-4 m on a 3 m quadrupole pitched 1 mrad in x and y
    and rolled 0.3 (`out/frames_Fpreview_plant_order.excerpt.out`: oxy 1.28e15 ulps of the offsets' size in Float64,
    2.39e6 in Float32; on F's tree unplanted 0.43 / 0.27, `out/frames_Fpreview_297ae792.excerpt.out`). F's testset:
    **4074 passed, 1 failed** (`out/extracted_Fpreview_plant_order.excerpt.out`: Float32, `:bmad`, "bend offset,
    pitched, rolled", 2.897e-10 against the bound 2.328e-10, the rounding of a reassociated sum, not the 1e-5 m
    geometric error); "Misalignment maps" and the curved-girder testset green; "PTC consistency" **50 of 50 green**
    (`out/extracted_Fpreview_plant_order_ptc.excerpt.out`: its misalignment cases are MAD-X's convention).
  - (b) the delta of a product without its cross term (`_m3d(A, B) = A + B`): the offsets miss every product of two
    angles (1.1e9 ulps of the offsets' size on the same quadrupole, `out/frames_Fpreview_plant_cross.excerpt.out`). F's
    testset **4075 of 4075 green**, "Misalignment maps" and the curved-girder testset green; only "PTC consistency" red
    (1 of 2: the MAD-X `*_mis_all` cases) (`out/extracted_Fpreview_plant_cross.excerpt.out`).
  - Control: the same four testsets green on F's tree unplanted (`out/extracted_Fpreview_control_ptc.excerpt.out` for
    "PTC consistency" and F's testset).
- The code itself is right: on 1826 geometries per precision (straight magnets of 0.2 to 30 m, pitches 1e-9 to 20 mrad in
  x, y and both, with roll, offsets, `dz`, both conventions, `:madx` and `:bmad` with `ref_tilt`, curved bodies, thin
  elements, straight and curved girders) every axis entry reads within 1.4 eps of the independent reference and every
  offset of a pitched straight magnet within a few ulps of its own size (below).
- Direction: give the test a reference that does not run the delta: the delta itself against `_misalign_matrix(BigFloat,
  ...) - I` (exact enough at 256 bits) entrywise, both conventions, all three angles nonzero and the `:madx` `ref_tilt`
  conjugation; or the faces' offsets against the difference of the two faces (the base's composition) in BigFloat; and
  show it red on the two planted defects. The `:bmad` order has no external pin (`_misalignment_wrap`'s docstring: "the
  `:bmad` branch ... is not pinned by a reference case"), so this is its only guard.

### RV4-2 (Minor, F; pre-existing on the base, fixed by F's form, not pinned): a z offset alone reads B undeclared

- Brief's line (brief_RV4, item 1): "offsets with pitch", "Is any route that builds a frame left on the old form?"; the
  invariant "A fix's neighbours are where the next defect is".
- Code: on the base `_misalign_frames` forms `Ob = C + Ac d` (z: L/2 + dz) and `o_in = Ob + Ab Xen` (z: (L/2 + dz) - L/2):
  the same cancellation as the pitched faces', an ulp of L/2 on the offset, with no pitch at all. No declaration covers
  it (`_frame_pitch_sine` is 0; the translation's guard reads the transverse offsets only).
- Reproduction (`probes/rv4_read.jl`, scan `zoff`, unit P's reader at 2000 particles, every turn up to 3, CPU arm):
  - base, Float64 (`out/read_base_zoff_mixed_Float64_n2000_cpu.excerpt.out`): RED undeclared on z at 3 m (z_offset 1e-6:
    392 ulps of z's scale, 5.97 of C_A max(envX, 1); 1e-2: 6.15; MAD-X's convention at 1e-3: 3.03), at 10 m (23.4 at
    1e-6 and at 1e-3, 1548 ulps), at 30 m (32.0 at 1e-3, 2065 ulps), an octupole of 3 m 6.1; Float32
    (`out/read_base_zoff_mixed_Float32_n2000_cpu.excerpt.out`): 6.0 at 3 m, 23.4 at 10 m, 31.9 at 30 m. With a small
    pitch beside the offset the base declares z (the face offset's cause), so only the unpitched rows are undeclared. The
    frames (`out/frames_base.excerpt.out`, "offsets only"): the faces' z 5504 ulps of dz from exact on a 10 m magnet at
    dz 1e-3 (Float64), 4608 (Float32).
  - F's tree (`297ae792`): every instance of the same scans (150 per precision: z offsets alone and with pitch, pitch
    with roll, with offsets below 0.1 mm and `dz`, `:madx` and `:bmad` with `ref_tilt`, on 0.4 to 30 m magnets) reads z
    within X, at most 0.561 (Float64, 30 m, z_offset 1e-2) and 0.465 (Float32); none above 1 (134 / 64 on the base)
    (`out/read_Fpreview_zoff_mixed_*_n2000_cpu.excerpt.out`). The frames' z of a z offset alone is now dz exactly
    (`out/frames_Fpreview_297ae792.excerpt.out`).
- Direction: name the fixed B in F's report (no declaration to remove: none covered it), and pin it red-first: a z offset
  alone on a long straight magnet (10 m, both conventions, both precisions), its faces' z exactly the offset (the base
  reads 5504 ulps of it) or its reader row within X (the base 23.4).

## Unit H (read through its probes' variants, installed in RV4's process on the base, before it landed)

### RV4-3 (Note, H's file; pre-existing on the base, unchanged by every variant read): the device's distance from the host on the kick's own arguments

- Brief's line (brief_RV4, item 2): "the bitwise-equality claim on a grid H did not use ... host and device".
- Code: `src/math/SpecialMath.jl`, `faddeeva_w_upper_reim`'s docstring ("the device against the host within 2.6 eps of
  `|w|` on a grid of `|z|` from 1e-4 to 1e9 ... and 4.47 at the fraction's `x + y > 2e8` shortcut on a wider one (RV3-6),
  each within 5.0 eps of the 256-bit w"); `test/suite/elements_tracking.jl`, block (2c) of "The Faddeeva function both
  backends evaluate", `worst <= 4` on a 181 x 61 polar grid.
- Claim: on the arguments the elliptic Float64 kick hands w (F6's 110 x 12 um beam, 1e6 particles, both arguments,
  `probes/rv4_w_bitwise.jl`, grid "beam") the device reads 4.148 eps of `|w|` from the host at z = (1.19732, 0.0264068)
  (Weideman's form, the PTX backend's contractions); the ring at `|z|` = 1 3.853, the polar grid 2.862, 1e6 random points
  of [-8, 8] x [0, 8] 3.364; below the axis (the reflection, outside the kick's domain) 35.7. Each arm is within 4.2 eps
  of the 256-bit w on the worst point's neighbourhood (`probes/rv4_w_devpoint.jl`, `out/w_devpoint_base.out`: device
  2.71, host 1.61 at the point; on 810 sampled points of a 1e-3 patch the device 4.15 and the host 4.22 at most), so the
  docstring's "within 5.0 eps of the 256-bit w" holds and the 2.6 is its grid's; block (2c)'s bound of 4 holds on its
  own grid and would not on this one. Every variant of H read on the device (`uq`, below) is bitwise the base's device
  result here, so nothing moves.
- Reproduction: `out/w_bitwise_base_control_device.out` (the base, its own function and RV4's copy of it, device
  against host per grid), `out/w_devpoint_base.out`.
- Direction: none required; if H's change touches the docstring, the device-host figure on the kick's own arguments
  (4.15) is the one a reader of the kick needs.

## Checked and found sound (so far)

- F's frames (`297ae792`), `probes/rv4_frames.jl` against the independent 512-bit reference, 1826 cases per precision
  (`out/frames_base.excerpt.out` against `out/frames_Fpreview_297ae792.excerpt.out`, the WORST lines per group):
  - the axes `Q` unchanged in kind: within 1.40 eps (Float64) and 1.20 (Float32) of the reference on every case, as on
    the base (1.40 / 1.20);
  - pitched straight magnets (0.2 to 30 m, pitches 1e-9 to 20 mrad, x, y, both, roll 0.3 and -1e-3, `ref_tilt`, both
    conventions): the faces' z within 16.4 ulps of its own size at worst (a 30 m magnet at 3e-5 with a 0.1 mm offset,
    where the exit's z is a difference of L p^2 / 4 and p dy, 0.46 ulps of L p^2), against 4.5e15 on the base (z 0 for
    an exact 1.5e-16 at 1e-9); the transverse offsets within 2.18 / 2.34 ulps of their size (3.12 / 2.34 on the base);
  - offsets alone (x, y, z) and a roll alone: exact (0 ulps); thin elements: unchanged (0);
  - curved bodies (1 to 10 m, 1e-3 to 0.3 rad, pitched, rolled, both conventions): the offsets within 1.8 / 2.4 ulps of
    their size transversely and 29.4 / 50.7 on z (a rolled 10 m bend at 1e-6, where z is a near-cancelling sum), against
    1e6 to 1e11 on the base: the same form reaches them;
  - straight girders: within 1.1 / 2.0 ulps transversely and z within 1.7 / 2.2 ulps of its size, pitched alone; with a
    0.1 mm offset beside a 1e-8 pitch under `:madx` and `ref_tilt` 0.3, z's exact value is L vers(p) (1.75e-16 m: the
    offset's own term cancels in exact arithmetic) and the conjugation's rounding, eps p |d|, reads 168.7 / 1662 ulps of
    it (6.6e-30 / 3.5e-20 m, far below any beam's scale);
    curved girders still read 1e6 to 1e9 ulps transversely and on z against this reference, which takes the girder's
    design frames as rounded to T (their non-orthogonality is part of its problem and not of F's form): not judged here.
- H's candidate variants `p` and `b` (H's `probes/h_variants.jl`, snapshot of 11:50) and `q` and `uq` (snapshot of
  12:25), each installed by `Core.eval` in the probe's process on the base: the Float64 w bitwise the base's on the host
  on every grid of `probes/rv4_w_bitwise.jl`
  (`out/w_bitwise_Hvariant_{p,b}_host.out`: 333500 polar points, every angle x |z| 1e-8 to 40; 103675 within 64 ulps and
  1e-15 to 1e-3 of |z| = 1; 3276 on both sides of each zone edge, both signs of x; 644 special arguments, signed zeros,
  subnormals, Inf and NaN; 1e6 random; 1e6 of the elliptic kick's own two arguments; each also through the reflection
  below the axis), signed zeros and NaN payloads as bits. The probe's discrimination checked: H's `a_lead` (a leading
  zero) differs on 15 points (30 comparisons: each point in the upper and the reflection grids), each the sign of a zero
  imaginary part at x = -0 (`out/w_bitwise_Hvariant_a_lead_host.out`),
  as H's own comment predicts; on the device `uq` is bitwise the base's device result on every grid
  (`out/w_bitwise_Hvariant_uq_device.out`; the series' region device against host bitwise above the axis, 0 of 1.2e6
  points differing), and `p`'s ForwardDiff digests (first and second derivatives of w on 7158 points, the kick's Jacobian
  on 400 particles) equal the base's (`probes/rv4_w_dual.jl`, `out/w_dual_{base,Hvariant_p}.out`); and the probe's base
  copy (`probes/rv4_wbase.jl`) is bitwise the base tree's on the host and on
  the device (`out/w_bitwise_base_control_{host,device}.out`).

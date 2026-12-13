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
| RV4-1 | Minor, resolved on F's branch (`a801bff3`) | The red-first test's 256-bit reference is the tree's own frames compiled in BigFloat, which run the new `_misalign_matrix_delta`: a defect in the delta that both arms share passes it. Planted: the `:bmad` delta composed in MAD-X's order (the faces moved sideways by 0.44 mm on a 3 m quadrupole pitched 1 mrad and rolled 0.3) passes 4074 of its 4075 assertions (the one failure Float32 rounding noise, 2.90e-10 against 2.33e-10), "Misalignment maps", the curved-girder identity and "PTC consistency"; the cross term dropped passes all 4075 and is caught by "PTC consistency" alone. An independent 512-bit reference reads both at 1e9 to 1e15 ulps | F |
| RV4-2 | Minor, resolved on F's branch (`a801bff3`) | (pre-existing, fixed by F's form, not pinned) A straight magnet with a z offset alone reads B on z undeclared on the base: z formed as (L/2 + dz) - L/2, an ulp of L/2 on dz; up to 32.3 / 31.9 of C_A max(envX, 1) (Float64 / Float32, a 30 m quadrupole; 23.4 on a 10 m one at z_offset 1e-3, 6.0 on 3 m); on F's tree every one of the 150 instances per precision of the same scan reads z within X (at most 0.56). F's test pins no z offset | F |
| RV4-3 | Note | (pre-existing, H's file; not caused by any variant) On the elliptic kick's own Faddeeva arguments the device's Float64 w reads up to 4.15 eps of \|w\| from the host's (at z = (1.198, 0.0264), Weideman's form), above the docstring's "within 2.6 eps of \|w\|" (W's grid) and the 4 eps bound of the suite's block (2c), which holds on its own grid; each arm is within 4.2 eps of the 256-bit w there, inside the docstring's "within 5.0 eps" | H |
| RV4-4 | Major, resolved on F's branch (`a801bff3`; RV4-9) | (pre-existing B, exposed by the removal F's brief plans) A misaligned beam line whose members bend reads B on x and px that no cause covers (the curved element's guards a misaligned lattice magnet with h != 0, not a line): on the base and on F's `297ae792` a 3 m girder of two bends reads up to 47 of C_A max(envX, 1) in Float64 with an offset alone, 3.7 to 80 pitched; in Float32 it is RED undeclared already on the base (25.5 offset alone; 4.1 to 31.7 pitched below a pitch sine of 2^-15). In Float64 the same instances read "ok" only because the face offset's z-only cause (fired by any pitch, and by a rounding-noise pitch sine of an offset-only girder) makes the girder a line with a declared member, and the member rule turns X off on every coordinate: removing that cause turns them RED | F |
| RV4-5 | Minor, resolved on F's branch (`a801bff3`; RV4-8) | (for F's re-read of the misaligned curved element, `(:x, :px, :z)`, 32768 / 65536) F's form fixed the offsets of curved bodies: a 1 m bend of 0.1 rad with an offset alone reads 0.05 to 0.09 of X (base 2.2 to 9.1, the bound's census instances), a girder of that one bend 0.08 to 0.14 (base RED 2.0 to 9.1); the 3 m bend's z 75.5 ulps at worst (1.14 of X; base 1440); x and px of pitched and rolled bends unchanged (up to 3150 / 4343 ulps). The cause's guard "any offset or roll" and its z now hold many instances far inside X | F |
| RV4-6 | Note | H's decision reproduced independently (one process per arm, the arms interleaved over 3 rounds, 100 turns a call): the wide 1 mm beam 3.020 (tree) against 3.057 (`uq`) ns per particle per slice, +1.2 %, spreads 0.006 / 0.016, so slower beyond the spread as H measured on the device clock; elliptic -27.5 %, nearly round -20 / -19 %; the px hashes of all six processes equal per fixture (1e6 particles, 110 turns, the device bitwise); `q`, `qc`, `p`, `pc`, `uq` bitwise the base's w on the device on every RV4 grid, `p`, `q`, `uq`, `b` on the host; `qc` and `pc` differ on the host only in the NaN payload at a NaN argument (17 points). The rule applied as written | H |
| RV4-7 | Note, resolved on F's branch (`d16ea61d`: `axes_turn`) | (F's `a801bff3`) `_declared_class(::MisalignedElement, turns, tracked)` rebinds its argument `turns` (the survival turns judged) to a Bool, `turns = !(_is_identity3(elem.qin) && _is_identity3(elem.qout))`, after its last use: correct today, a later `turns` below it reads the Bool | F |
| RV4-8 | Minor, resolved on F's branch (`d16ea61d`: the factor stated in the `why`, the quantity not found) | (F's `a801bff3`) The curved cause's Float32 bound, 65536 -> 32768 from its worst instances (3074 on a 1 m bend, 4913 on a girder), now holds a 3 m bend of 0.3 rad pitched below a pitch sine of 2^-15 that reads 5.3 to 17.6 ulps of x and px (0.08 to 0.27 of X; P's 5110 / 4233 on the base, the offsets' share F's form removed): a factor of about 1900, where a declared bound replaces X's; F's `why` names the worst instances only | F |
| RV4-9 | Note, resolved on F's branch (`d16ea61d`: stated in the `why`) | (F's `a801bff3`, the answer to RV4-4) A misaligned beam line holding a bend is one op of several element specs, so its curved cause is a line member and the member rule turns X off on every coordinate of the girder (its verdict "ok, declared: members 1" at every offset and pitch, both precisions), not only on x, px and z at 32768: the new set row's own comment says so; on the base X judged Float32 curved girders (RED) | F |
| RV4-10 | Minor | (F's `d16ea61d` / `e506d49a`; the worst instance of the narrowed Float32 bound) On a curved frame pitched from 2^-15 up the curved cause and the pitched frame's momenta merge, and px takes the larger bound: 65536 on the base in Float32, 32768 on F's tree. There px reads up to 10460 ulps (Float32, 400 particles; 11850 in Float64), 3.1 / 2.8 times inside where the census rule asks four (65536). F's `why` states the shortfall, but in Float32 the narrowing creates it; in Float64 it is the base's (13250). The momenta's `why` still gives its 3 m bend as 6629 / 5633 ulps. RV4's denser grid (22 pitches) reproduces F's worst to the ulp and finds none higher, but readings jump from 36 to 7022 ulps between neighbouring pitches | F |

Counts so far: 0 Critical, 1 Major, 5 Minor, 4 Notes. (The review continues; this table is updated as leads are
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

### RV4-4 (Major, F; pre-existing B, exposed by the planned removal): a misaligned beam line whose members bend reads B on x and px that no cause covers, and X reads it in Float64 only once the face offset's cause is gone

- Brief's line (brief_RV4, item 1): "the misaligned beam line's floor-plan frames"; "every instance it declared still
  declared or within X"; F's brief item 3 (remove the face-offset cause where z reads within X); the lessons "A
  declaration on an element changes how every line holding it is judged" and "A unit that removes one of two merged
  causes re-reads the declaration that remains".
- Code: `src/elements/misalignment.jl`, `_declared_class(::MisalignedElement, turns, tracked)`: the misaligned curved
  element's cause is guarded by `inner isa LatticeMagnet && !iszero(inner.h)`, so a misaligned `BeamLine` (a
  `MisalignedElement{CompositeLine}`, `_misalign_frames_from`) holding bends never takes it; the face offset's cause
  (`(:z,)`, Float64 8192 at any pitch sine above zero) does, whenever `_frame_pitch_sine` is above zero: any pitch, and
  an offset-only girder whose composed design axes leave a rounding-noise sine (Float64). `src/contracts/rounding_reader.jl`,
  `_rounding_declared_of`: a girder is an instance of several element specs, so its declaration is a line member, and
  "the line holds a declared member: X not judged" on every coordinate (`_rounding_read`, the exact check NOT JUDGED).
- Claim: the girder's x and px read B with no cause naming them (the same mechanism as the misaligned curved element's:
  the frame change's axes at the bend angle's scale, here the girder's composed floor-plan axes). Float32 reports it RED
  already on the base; Float64 reads "ok" only through the member rule, which a z-only declaration switches on for x and
  px; removing the face offset's cause makes every such Float64 instance RED undeclared.
- Reproduction (`probes/rv4_read.jl`, scans `girder` and `girderoff`, 2000 particles, every turn up to 3, CPU arm;
  `probes/rv4_girder_decl.jl` for the declarations):
  - base, Float64 (`out/read_base_girderoff_Float64_n2000_cpu.excerpt.out`): a 3 m girder (SBend 1 m 0.05 rad, drift
    0.5 m, SBend 1.5 m 0.1 rad) with x_offset 1e-7 / 1e-4, y_offset 1e-4, z_offset 1e-3: x and px 46.7 to 47.8 of C_A
    max(envX, 1), verdict "ok, declared: members 1"; a girder of one bend (1 m, 0.1 rad) with the same offsets: RED,
    declared none, 2.0 to 9.1; the bend itself, misaligned alike: declared by the curved element, 0.09 to 9.1. Pitched
    (`out/read_base_girder_Float64_n2000_cpu.excerpt.out`): 9.3 to 80 on x and px, every one "ok, members 1".
  - base, Float32 (`out/read_base_girderoff_Float32_n2000_cpu.excerpt.out`, `..._girder_Float32_...`): the 3 m girder
    RED undeclared with an offset alone (25.4 to 25.6), and pitched below a pitch sine of 2^-15 (8 of 16 rows RED, 4.1 to
    31.7); a girder of one bend RED at x_offset 1e-7 / 1e-4 and MAD-X's convention (1.3 to 4.6).
  - F's `297ae792` (`out/read_F297_girderoff_Float64_n2000_cpu.excerpt.out`, `out/read_F297_scans_*`): F's form fixes the
    one-bend girder (0.08 to 0.14) but not the 3 m girder, whose x and px are its composed axes' (46.9 with an offset
    alone, 10.4 rolled, 3.7 to 80 pitched; Float32 2.6 to 46 pitched, RED below 2^-15 as on the base); still "ok,
    members 1" in Float64 through the face offset's member. The declarations are the same on both trees
    (`out/girder_decl_{base,F297}.out`: the girder's own pitch sine 1e-8 to 4e-5, the face offset (and from 2^-15 the
    momenta) declared, members 1 in Float64; in Float32 the face offset bounds nothing below 2^-15, members 0, so X
    judges and reads RED).
  - No row of the instance set is a misaligned line with bending members, so the suite stays green either way.
- Direction: before (or with) the removal, give a misaligned line whose members bend a cause of its own on x and px
  (the curved element's, extended to `MisalignedElement{CompositeLine}` with a bending member, or a sibling cause; its
  bound by the census rule on girders of 1 to several bends, both conventions, offsets, rolls and pitches, both
  precisions), add such a girder to the instance set as its witness, and state in the report which instances the
  removal turns from "members" to judged; the spurious pitch sine of an offset-only composed girder is a sibling of D's
  Float32 offset-only finding (P's finding 3).

### RV4-5 (Minor, F): the misaligned curved element's cause now holds offset-only bends reading far inside X

- Brief's line (brief_RV4, item 1, and F's brief item 3): "Re-read the merged bounds the cause shared a coordinate with
  (the misaligned curved element's z ...)"; the lesson "A bound taken from the worst instance of a cause applies to its
  best".
- Code: `_declared_class(::MisalignedElement)`, "a misaligned curved element (any offset or roll of a curved frame)",
  `(:x, :px, :z)`, exact (32768, 65536), guarded on any motion of a curved frame.
- Claim: F's form removes the offsets' share of this cause's B. On `297ae792`: a 1 m bend of 0.1 rad with x_offset 1e-7
  / 1e-4, y_offset 1e-4, z_offset 1e-3 or MAD-X's convention reads 0.05 to 0.09 of X (base 2.2 to 9.1, from
  `out/read_base_girderoff_Float64_n2000_cpu.excerpt.out`, "bend 1 m 0.1 itself"); unit D's `curvedoffset` scan
  (`out/read_F297_curvedoffset_*_n2000_cpu.excerpt.out`, 42 instances per precision) reads at most 11.7 (Float64, 893
  ulps, offsets of 1 cm on a 0.5 m bend of 1e-3 rad, where the translation's cause applies) and 2.87 for a 1e-7 offset
  (base 38.6, 2649 ulps), Float32 18.2 (1532 to 2049 ulps, the drift-kick bend at any offset, the unexplained Float32
  term of the cause's row); the 3 m bend's z at most 75.5 ulps (1.14 of X at a 6.2e-5 pitch; base 1440); pitched and
  rolled bends' x and px unchanged (1 m 0.1 rad: 9.0 to 27.7 of X, 3150 ulps at 1e-3; 3 m 0.3 rad: up to 49.0; Float32
  up to 67.9, 4343 ulps).
- Addendum (read on F's working tree at 12:45, the cause rewritten, before it was committed): its new `why` says "An
  offset alone on a curved frame reads at most 19 ulps in Float64 (its axes the identity there), held at 32768: a split
  on whether the axes turn is the next step". Unit D's 0.5 m bend of 1e-3 rad with an offset alone does not: on
  `297ae792` it reads px 200.3 to 201.5 ulps of its scale, 2.86 to 2.87 of C_A max(envX, 1), at every offset of the scan
  (x 1e-7 to 1e-3, y 1e-4, z 1e-3; 2000 particles, `out/read_F297_curvedoffset_Float64_n2000_cpu.excerpt.out`), the
  same bend aligned 2.97 ulps (0.046; `probes/rv4_read.jl` scan `alignedbends`,
  `out/read_F297_alignedbends_Float64_n2000_cpu.excerpt.out`), and its axes are not the identity (pitch sine 2.17e-19:
  `(Ac Aex)' Ad` rounds at the bend angle's scale). The statement is a 400-particle or a subset's reading at best; a
  split on "the axes turn" by an exact identity test would leave this instance undeclared at 2.87 of X.
- Direction: F's re-read of this cause on the census rule, both precisions, the best instances included: the guard
  (any offset, or a roll and a pitch only), the coordinate z (75.5 ulps against a bound of 32768) and the Float64 bound
  (893 to 3150 ulps now against 32768) stated or narrowed; the drift-kick Float32 term kept as the row says; the
  offset-alone figure in the `why` read at 2000 particles on unit D's whole scan (201.5 ulps, not 19).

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

### RV4-6 (Note, H, on main `2a0dcdd2`): the decision reproduced; the rule applied as written

- Brief's line (brief_RV4, item 2): "Reproduce the decisive timings (interleaved, co-tenants stated) and the
  bitwise-equality claim on a grid H did not use"; "If H did not [adopt]: are the numbers that decided it sound?".
- Code: no `src/` file changed (`git diff 465e4705 2a0dcdd2 -- src test ext validation` empty); H's variants in
  `H/probes/h_variants.jl`, its device clock in `H/probes/h_cost_gpu_events.jl` (CUDA events around the strong beam's
  kernel launched as `track!` launches it).
- Claim, reproduced by another method: one process per arm (`probes/rv4_w_cost.jl` through `probes/rv4_w_cost.sh`: the
  base tree, or the base with H's `uq` installed by `Core.eval` before anything compiled), the arms interleaved tree,
  uq, tree, uq, tree, uq, W's fixtures and measure but 100 turns a timed call (the host's per-call state H found, about
  3 ms, under 0.1 % of a call), the GPU idle before every process and no other compute process during any
  (`out/cost_tree_uq_r*.excerpt.out`, headers and "apps" lines). Medians of the round medians, ns per particle per slice
  (tree / uq, the rounds' range): wide 1 mm 3.020 [3.019, 3.025] / 3.057 [3.051, 3.067], **+1.2 %, slower beyond either
  spread**; elliptic 1 slice 4.434 / 3.215 (-27.5 %); 5 slices 4.323 / 3.162 (-26.9 %); near round eta 0.001 6.426 /
  5.160 (-19.7 %), 0.01 7.262 / 5.898 (-18.8 %); sorted elliptic 2.962 / 2.979 (+0.6 %). H's device clock read the wide
  beam +1.1 % (2.907 / 2.940) and these ratios to within 1 %. The px hash after 110 turns is one per fixture over all six
  processes: the device's kick under `uq` is the tree's to the bit on 1e6 particles.
- The bitwise claim on RV4's grid (`probes/rv4_w_bitwise.jl`, 3.4e6 points per grid set above, every point also through
  the reflection): `p`, `q`, `uq`, `b` bitwise the base's w on the host, `q`, `qc`, `p`, `pc`, `uq` on the device
  (`out/w_bitwise_Hvariant_*_{host,device}.out`); `qc` and `pc` differ from the base on the host at 17 points, every one a
  NaN argument whose NaN result carries another payload (the base and the variants both return NaN; outside the
  physics); `p`'s ForwardDiff first and second derivatives and the kick's Jacobian digest-equal to the base's.
- Not reproduced: the host cost (H: `uq` +5.8 ns a call in the series' region, the CPU kick within the spread). RV4's three
  interleaved host rounds ran while unit F's ten scans shared NUMA node 1: the tree's own per-call medians spread from
  49.9 to 82.8 ns between rounds (`out/costhost_tree_uq_r*.excerpt.out`), wider than the effect; not a reading.
- The rule as written: the owner's "faster on the elliptic, near-round and wide beams alike" and the coordinator's
  reading (every fixture faster beyond the spread) both fail on the wide beam for every variant H read; not adopted, no
  `src/` change, the measurement recorded. Sound. One remark for the owner's next reading (no lead): the wide beam's
  particles all take the series, where the tree's loop is already one uniform loop, so no unified loop can be faster
  there by construction; the rule as worded admits only variants that do not touch the series' lanes.

## Unit F's answer, `a801bff3` (read on its branch, a detached worktree of the commit, before it landed)

What it changed against RV4-1 to RV4-5, and what RV4 read on it:

- RV4-1 resolved: the testset now holds the delta entrywise to `_misalign_matrix(BigFloat, ...) - I` and the offsets to
  the base's difference of the faces in 256 bits. Both planted defects through the committed testset, extracted
  (`out/extracted_Fa801_plant_{order,cross}.excerpt.out`): **416 and 611 of 4147 assertions red**; unplanted 4147 of
  4147 green (`out/extracted_Fa801_control.excerpt.out`).
- RV4-2 resolved: block (3) pins a z offset alone (3, 10 and 30 m, dz 1e-6 and 1e-3, both conventions and precisions) to
  `oin == (0, 0, dz)`, `oout == (0, 0, -dz)`.
- RV4-4 resolved by the curved cause's extension to a misaligned line holding a bend (`_holds_bend`, methods for
  `CompositeLine` and `RefTilted`; only the thin crab and RF cavities take a turn-modulation wrap, so a `TurnModulated`
  bend cannot occur) and a set row "girder of two bends, 3 m, x_offset 1e-4 (RV4-4)"; see RV4-9 for what the member rule
  makes of it.
- RV4-5 resolved: the guard is the frame's axes turning (an exact-identity test of `qin` and `qout`), the `why` quotes the
  0.5 m bend's 201 ulps as an offset alone whose axes round off the identity, which stays declared; see RV4-8 for the
  Float32 bound.
- The routes the removed z cause reached and the extended curved cause reaches, judged on `a801bff3` as the suite judges
  them (`probes/rv4_read.jl` and unit D's `d_read.jl`, 2000 particles, every turn up to 3, CPU arm, both precisions;
  `out/read_Fa801_*_n2000_cpu.excerpt.out`): 686 instances (girders of two bends and of one bend, straight girders,
  offsets alone, rolls, pitches 1e-8 to 1e-3, both conventions; the aligned and misaligned bends; P's two bends and a
  10 m bend pitched; z offsets alone and with pitch on 0.4 to 30 m magnets; pitch with roll, offsets below 0.1 mm and
  dz, `ref_tilt` under both conventions; unit D's 42 curved offsets; every misaligned single-op row of the set): **no
  verdict RED** but the scan's 20 m straight girder, whose beam dies at its third turn from a 2.9e-5 pitch on every
  tree (the reader's losses check, the fixture's, not judged). On `297ae792` (the frames identical to `a801bff3`'s, the
  declarations the base's) the straight readings behind those verdicts: z at most 0.455 / 0.763 of X (above).
- The frames' code is the wip's (`_misalign_matrix_delta`, `_misalign_frames`, `_misalign_frames_from` byte-identical
  between `297ae792` and `a801bff3`), so the frames' and the derivatives' readings above stand.

### RV4-7 (Note, F, `a801bff3`): an argument rebound to another meaning

- Code: `src/elements/misalignment.jl:399` `function _declared_class(elem::MisalignedElement, turns::Integer, tracked)`
  reads `turns` as the survival turns judged at `:403` (`_lattice_survives_declared(tracked, turns)`) and passes it on
  at `:404`; at `:471` it is rebound, `turns = !(_is_identity3(elem.qin) && _is_identity3(elem.qout))`, and read as a
  Bool at `:472`. No closure captures it (no `Core.Box`), and nothing after `:471` reads the survival count, so the code
  is correct; a later edit reading `turns` below `:471` (the cause's turn count is the literal 3 beside it) would get the
  Bool.
- Direction: another name (`axes_turn`).

### RV4-8 (Minor, F, `a801bff3`): the curved cause's Float32 bound holds a 3 m bend reading 1900 times below it

- Brief's line (item 1): "against its best instances (A bound taken from the worst instance of a cause applies to its
  best)"; the coordinator: "the narrowed Float32 bound 65536 -> 32768 against its best and worst instances".
- Code: the cause "a misaligned curved element or beam line holding a bend (its frame's axes turn)", `(:x, :px, :z)`,
  exact (32768, 32768); `_rounding_declared_of`: a declared instance's bounds replace X's on its coordinates.
- Claim: the worst Float32 instances (a 1 m bend of 0.1 rad pitched 1e-8, px 3074 ulps; F's girder 4913) set 32768 by the
  rule; the 3 m bend of 0.3 rad (k1 0.2, 8 steps at order 4) pitched below a pitch sine of 2^-15, where this cause alone
  holds x and px, reads 5.3 to 17.6 ulps (0.08 to 0.27 of C_A max(envX, 1); `out/read_Fa801_curvedmixed_Float32_n2000_cpu.excerpt.out`,
  pitches 1e-8 to 4e-5, and F's own new set row at 2e-5, 7.6 / 16.1), so a px or x defect up to 32768 ulps on that
  magnet passes X in Float32. On the base the same magnet read 4233 / 5110 (unit P), which the cause existed for; F's
  form removed that share, the bound followed the 1 m bend instead. In Float64 the same 3 m bend reads 531 to 2924 ulps
  (a factor 11 to 62), the 0.5 m bend of 1e-3 rad with an offset alone 201 (163).
- Direction: as the fourth session's lesson asks, find the quantity the reading follows (here not the bend angle alone:
  the 1 m bend of 0.1 rad reads 3074, the 3 m one of 0.3 rad 17.6, in Float32) and split or scale on it, or state the
  factor between the bound and the best instance in the `why` (as unit F7 did for the translation's guard), with the 3 m
  bend's Float32 reading as the named best instance.

### RV4-9 (Note, F, `a801bff3`): the girder's curved cause turns X off on all of its coordinates

- Code: `src/contracts/rounding_reader.jl`, `_rounding_declared_of`: an instance of several element specs (a `BeamLine`
  compiles to one `MisalignedElement{CompositeLine}`, its spec count the members') never is a "declared instance"; its
  declaration is a line member, and `_rounding_read` then writes "exact check NOT JUDGED ... the line holds a declared
  member" for every coordinate. F's set row comment: "a line whose member is declared, so G judges it and X does not".
- Claim: the extension gives every misaligned line holding a bend, at any offset or pitch whose axes turn, the verdict
  "ok, declared: members 1" with X off on y, py, z and pz too (both precisions, `out/read_Fa801_girders_*`: 21 of the
  22 curved-girder instances of RV4's scans; the 22nd, an x offset under MAD-X's convention, has axes exactly the
  identity, nothing declared, and X reads it within, 0.106 / 0.066), where the cause names x, px and z at 32768; on the base X judged Float32
  curved girders (and read RED on x and px). The bound F derived for girders (px 7260 / 4913) is consumed by no X
  reading. The member rule is the reader's design (a line's members), not F's; this states its price for the new
  members.
- Direction (owner or a later session): a misaligned line whose wrap is its only declared op could be read as a declared
  instance (its bounds replacing X's on x, px and z, X kept on the rest); until then the `why` could say that the cause
  silences X on a girder.

### RV4-10 (Minor, F, `d16ea61d` / `e506d49a`): the narrowed Float32 bound is also the merged px bound of a curved frame pitched from 2^-15 up, 3.1 times its worst reading where the census rule asks four

- Brief's line (item 1): "declarations vs the census rule on dense scans"; the coordinator: "the narrowed Float32 bound
  65536 -> 32768 against its best and worst instances" (RV4-8 is the best; this is the worst).
- Code: `src/elements/misalignment.jl`, `_declared_class(::MisalignedElement, turns, tracked)`: the curved cause
  `(:x, :px, :z)`, exact (32768, 32768), Float32 65536 on the base; the pitched frame's momenta `(:x, :px, :py)`, exact
  (32768, 32768), from a pitch sine of 2^-15. `src/track/Track.jl`, `_declared_per_coordinate`: a merged declaration
  bounds a coordinate by the larger of the causes naming it. On a curved frame pitched from 2^-15 up both causes merge,
  so px's bound is max(32768, the curved cause's): 65536 on the base in Float32, 32768 on F's tree.
- Claim: F's narrowing takes its census from the instances where the curved cause alone holds x and px (pitched below
  2^-15 or not pitched: 3074 / 4913 ulps, so 32768). But the cause also sets the merged bound above 2^-15. There the
  worst reading is 10460 ulps in Float32 at 400 particles. The rule gives 41840, rounded up to 65536, which is the base's
  bound. F's `why` states the shortfall ("a factor 2.8 / 3.1 inside it where the rule asks four ... a finding of unit F")
  but keeps 32768. In Float64 the merged 32768 already fell short on the base (13250, so the rule gives 65536). The
  momenta cause's `why`, which bounds the same px, still says "Both bounds by the census's rule ... unit P's denser
  scan ... reads no more: px 3480 / 4216 on straight magnets, 6629 / 5633 on a 3 m bend". It names no particle count.
  At 400 particles that 3 m bend reads 13250 / 11250 on the base and 11850 / 10460 on F's tree.
- Reproduction: `probes/rv4_read.jl` scan `curvedabove`. It covers the 3 m bend of 0.3 rad (k1 0.2, 8 steps at order 4)
  pitched in y, the 1 m bend of 0.1 rad pitched in x, and the 3 m girder of two bends pitched in x and y. Each runs at 22
  pitches from 3.06e-5 through the 2^-15 and 2^-14 binades to the 10 mrad edge, with 400 particles, every turn up to 3,
  on the CPU arm (`out/read_{base,Fe506}_curvedabove_{Float64,Float32}_n400_cpu.excerpt.out`).
  - On F's `e506d49a` the worst px is 11850 ulps (Float64, pitch 1.2e-4) and 10460 (Float32, 2e-3), which are 185.1 /
    163.5 of C_A max(envX, 1) against the bound 32768. These are F's figures to the ulp; the denser grid finds none
    higher.
  - On the base the worst is 13250 (Float64, 2e-3) and 11250 (Float32, 10 mrad).
  - No verdict is RED on either tree (264 instances).
  - The readings jump with the pitch. On F's tree in Float64 they read 36 ulps at 4.5e-5, 7022 at 5e-5, 82.7 at 7e-5 and
    11850 at 1.2e-4. A grid of 22 pitches does not find the worst, which is the gap the rule's factor four covers.
- Direction: keep 65536 in Float32 where the causes merge (the curved cause's old bound, or both causes at 65536 by
  the rule on the 3 m bend; in Float64 the same), or have the owner accept the 2.8 / 3.1 margin and record it where
  the rule's exceptions live. State in the momenta cause's `why` the particle count its 3 m bend figure reads at, or
  replace it with the 400-particle readings.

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
- F's `297ae792` on the census's terms for z (`probes/rv4_read.jl`, scans `long`, `dense`, `girder`, `curved`, 2000
  particles, every turn up to 3, CPU arm; `out/read_F297_scans_*`): on 334 straight instances per precision (straight
  magnets of 10, 20 and 30 m and a 30 m drift pitched in x, y and both at 32 pitches from 1e-9 to 10 mrad, dense through
  2^-15 to 2^-14; P's five strongest 3 m magnets on the same grid; a 3.5 m straight girder, both conventions) z reads at
  most 0.455 of C_A max(envX, 1) in Float64 (a 30 m quadrupole at 4e-5) and 0.763 in Float32 (a 20 m sextupole at 2e-5,
  the smallest headroom found), none RED; P's z readings were 1191 / 957 ulps on 3 m magnets and 2317 on 10 m, and the
  base's 3.5 m girder read z 9.6 to 11.5 of X in Float64. The 20 m girder of the scan loses particles at its third turn
  from a 2.9e-5 pitch on both trees (its 8 m drifts: a dying beam, not judged).
- A dual-seeded misalignment through F's delta (`probes/rv4_frames_dual.jl`, `out/frames_dual_{F297,base}.out`): the
  ForwardDiff derivatives of the six faces' offsets with respect to x_pitch (at 0 and 1e-4), y_pitch, tilt and z_offset,
  both conventions, against a central difference of the base's composition in 256 bits: within 2.2e-16 relative on
  `297ae792` as on the base, except one MAD-X y-pitch component at 1.18e-11 on both trees (the same on the base).
- A misaligned beam line whose design axes turn through a patch and hold no bend (quadrupole, drift, `PatchSpec(angle_y=0.05,
  dz=0.01)`, quadrupole; offsets 1e-7 and 1e-4, a roll of 0.01, a 1e-6 pitch, both conventions; `probes/rv4_read.jl`
  scan `girderpatch`, `out/read_{base,Fa801}_girderpatch_*`): `_holds_bend` is false there, and every instance reads
  within X on `a801bff3` (at most 0.98 in Float64, the roll; 0.94 in Float32), the 1e-6 pitch's z 2.2 of X on the base
  (declared then by the faces' offset) 0.21 now: the curved cause need not reach patches.
- F's `d16ea61d` beyond row for the pitched frame's momenta, re-read (`probes/rv4_read.jl` scan `beyond`, 400 particles,
  CPU arm; `out/read_{base,Fa801}_beyond_*`; the frames of `a801bff3` are `d16ea61d`'s): the 1 cm quadrupole at a pitch of
  10.1 mrad reads py undeclared, 2293 / 3354 ulps (35.8 / 52.4 of X, Float64 / Float32), RED as a beyond row must; the
  old rows read green on F's tree (the 0.4 m quadrupole and the 1 m sextupole at 10.1 mrad, their px and py inside the
  translation's 4096; the sextupole's base B was z, 90 to 135 ulps, the faces' offset); a 0.25 m sextupole at 50 mrad
  reads py 25500 / 21000 ulps against the translation's 4096 on the base and on F's tree alike, RED by its declared class
  (the documented limit beyond 10 mrad, as F's text states); the 1 cm quadrupole at 9.9 mrad, inside, declared and green.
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
- Both rounding suite files with CUDA hidden (`CUDA_VISIBLE_DEVICES=`, as on CI's runners), on F's trees, each from a
  detached worktree under `/tmp/claude-octopus-fh/RV4/`, pinned to node 1 (`probes/run_suite.sh`,
  `out/suite_rounding_nocuda_d16ea61d.excerpt.out`, `out/suite_rounding64_nocuda_e506d49a.excerpt.out`):
  - `d16ea61d`, `only=rounding_float64,rounding_float32`: `core.jl` ok (26 units, 405 passes, 1 broken: the CUDA
    coverage status's loud skip), `rounding_float32.jl` ok (7 units, 3654 passes, 4 broken, 17.9 min);
    `rounding_float64.jl` failed: `MethodError: no method matching _declared_cpu_cuda(::Nothing, ::Type{Float64},
    ::Symbol)` at line 174 (the sextupole pitched 1e-6 declares nothing since the faces' offset cause went), the file
    stopping there, 3 of its units done and 9 not run (the accounting's 9 exactly-once violations, 46 units expected);
    the same error F's `e506d49a` names from its own CUDA-active run, so the CUDA-hidden arm reads it alike.
  - `e506d49a` (a test-only change of `rounding_float64.jl`; `src/` is `d16ea61d`'s, so the Float32 run above stands for
    it), `only=rounding_float64`: green, `rounding_float64.jl` ok (13 units, 3861 passes, 3 broken: the CUDA arms' loud
    skips, every class point "CPU against CUDA NOT RUN: no CUDA arm"), `core.jl` ok (26 units, 405 passes, 1 broken), 39
    units expected, exactly-once violations 0, 21.0 min wall; the 28 other suite files named NOT RUN. Not a gate.
  - Neighbours of the fix: every other caller of `_declared_cpu_cuda` and `_declared_exact` under `test/` reads a
    declaration that still exists on F's tree (the faced bend's translation and curved cause, `rounding_float64.jl`
    line 43; the strong beam's nearly round cause, `elements_tracking.jl` line 4877; the aligned bend's own, line 571),
    or guards `nothing` (`common.jl` lines 719 to 728).
- F's `src/` against the base (the diff `465e4705..e506d49a` over `src`, `ext`, `validation`, `profiling`, `examples`):
  four files, `misalignment.jl`, `rounding_reader.jl` (the set's comments and three rows, the beyond row's 1 cm
  quadrupole), `beam_line.jl` and `ref_tilt.jl` (one `_holds_bend` method each). `_misalign_matrix_delta` and
  `_misalign_frames` have one caller, the misalignment's `compile_runtime` on the host (`misalignment.jl:715`, `:729`).
  No kernel reaches them, so no device IR changed, and every backend tracks with the same compiled frame tuples.
  `_holds_bend` reaches every runtime op whose frame turns by curvature: the lattice magnet with `h != 0` (sbend,
  rbend, both bend models), through a misalignment, a design roll and nested lines. A patch's design rotation is not a
  bend, and it reads within X (above). The member rule (`_rounding_declared_of`) and the verdicts are unchanged. Main's
  `af65c5b6` changes nothing under `src/`, `ext/`, `test/` or `validation/` against the base, so unit H's evidence
  leaves the code as it was.

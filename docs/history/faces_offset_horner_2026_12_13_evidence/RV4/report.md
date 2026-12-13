RV4 final report: review of the faces' offset and Horner loop session (2026-12-13). Evidence only; nothing pushed, main untouched.

My branch is worktree-agent-aaebbb49b836f7790, head 839ecc72, rebased onto main af65c5b6. The leads file is docs/history/faces_offset_horner_2026_12_13_evidence/RV4/RV4_leads.md, with probes in probes/ and excerpts in out/ beside it. I read F through e506d49a, its current head. No gate ran.

## Summary table

| id | severity | one line | unit |
|---|---|---|---|
| RV4-1 | Minor, resolved (a801bff3) | The red-first test's 256-bit reference ran the new delta itself, so a defect in the delta passed it. A delta in the wrong order passed 4074 of 4075 assertions; one with the cross term dropped passed all 4075. On a801bff3 the committed testset reads them red: 416 and 611 of 4147 failed. | F |
| RV4-2 | Minor, resolved (a801bff3) | A z offset alone read B on z undeclared on the base: up to 32.3 / 31.9 of X on a 30 m quadrupole. F's form fixes it (at most 0.56), and block (3) now pins it. | F |
| RV4-3 | Note, pre-existing | In H's file, device and host Float64 w differ by up to 4.15 eps of \|w\| on the elliptic kick's own arguments. The docstring says 2.6 and the suite's bound is 4. Each arm is within 4.2 eps of the 256-bit w. | H |
| RV4-4 | Major, resolved (a801bff3; see RV4-9) | A misaligned beam line holding bends read B on x and px that no cause covered. Full text below. | F |
| RV4-5 | Minor, resolved (a801bff3, RV4-8) | The curved cause, guarded on "any motion", held offset-only bends far inside X. F now guards on the frame's axes turning. A 0.5 m bend of 1e-3 rad with an offset alone stays declared at 201 ulps, and F's `why` quotes it. | F |
| RV4-6 | Note | I reproduced H's decision (details below). | H |
| RV4-7 | Note, resolved (d16ea61d) | The argument `turns` was rebound to a Bool; F renamed it `axes_turn`. | F |
| RV4-8 | Minor, resolved (d16ea61d) | The Float32 bound 32768 holds a 3 m bend of 0.3 rad pitched below 2^-15 that reads 5.3 to 17.6 ulps, about 1900 times below the bound (Float64: 11 to 62 times). F now states the factor in the `why`. | F |
| RV4-9 | Note, resolved (d16ea61d) | A girder's curved cause is a line member, so the member rule turns X off on all of its coordinates. F now says so in the `why`. | F |
| RV4-10 | Minor, NEW, open | The narrowed Float32 bound (65536 down to 32768) is also the merged px bound of a curved frame pitched from 2^-15 up. There px reads up to 10460 ulps (Float32) and 11850 (Float64): 3.1 / 2.8 times inside the bound where the census rule asks four. Details below. | F |

**RV4-10 in more detail:**
- F's `why` states the shortfall but keeps 32768.
- In Float32 the narrowing creates it: on the base the merged bound was 65536.
- In Float64 the shortfall is the base's own (13250 ulps there).
- The pitched-momenta cause's `why` still gives "6629 / 5633 on a 3 m bend", with no particle count. At 400 particles that bend reads 13250 / 11250 on the base.
- Reproduction is scan `curvedabove` in `probes/rv4_read.jl`: 22 pitches from 3.06e-5 to the 10 mrad edge, 400 particles, CPU arm, 264 instances. It reproduces F's worst figures to the ulp and finds none higher. No verdict is RED.
- Readings jump between neighbouring pitches, for example 36 ulps at 4.5e-5 and 7022 at 5e-5. A finite grid cannot bound the worst, and that gap is what the rule's factor four is for.
- Direction: keep 65536 where the two causes merge, or have the owner accept the margin and record it with the rule's exceptions. Also give the momenta `why` its particle count.

## Critical leads
None.

## Major lead (in full)

**RV4-4 (Major; pre-existing B that F's planned removal exposed; resolved on a801bff3)**
- **Code:** `_declared_class(::MisalignedElement)` guarded the curved cause on `inner isa LatticeMagnet && !iszero(inner.h)`, so a misaligned `BeamLine` holding bends never took it.
- **What masked it in Float64:** the face-offset cause (z only, 8192) fired whenever the frame's pitch sine was above zero. That includes rounding-noise sines on offset-only girders. A girder is several element specs, so its declaration counted as a line member, and the member rule turned X off on every coordinate.
- **Claim:** x and px read B with no cause naming them. Float32 was already RED undeclared on the base. Float64 read "ok" only through the member rule, so removing the face-offset cause turns those instances RED.
- **Reproduction (scans `girder` and `girderoff`, 2000 particles, every turn up to 3):** a 3 m girder (SBend 1 m 0.05 rad, drift 0.5 m, SBend 1.5 m 0.1 rad).
  - Float64: with an offset alone, x and px read 46.7 to 47.8 of C_A max(envX, 1); pitched, 3.7 to 80. The verdict was "ok, members 1" on the base and on 297ae792.
  - Float32: RED undeclared on the base at 25.5 with an offset alone, and 4.1 to 31.7 pitched below 2^-15.
  - No instance-set row covered this case.
- **Resolution in a801bff3 / d16ea61d:**
  - `_holds_bend` now covers lattice magnets with h != 0, misalignments, `RefTilted` and `CompositeLine`.
  - The cause is guarded on turning axes, and a set row "girder of two bends, 3 m, x_offset 1e-4 (RV4-4)" was added.
  - Across 686 instances of the routes involved (girders, bends, z offsets, mixed, curved offsets, the set's misaligned rows; both precisions) no verdict is RED. The one exception is my scan's own 20 m straight girder, whose beam dies on every tree (a fixture problem, not judged).
  - The price is RV4-9: X is off on every coordinate of such a girder.

## Counts
0 Critical, 1 Major (resolved), 5 Minor (4 resolved, RV4-10 open), 4 Notes (RV4-7 and RV4-9 resolved; RV4-3 and RV4-6 are informational).

## Other checks, found sound
- **F's frames** against an independent 512-bit reference, 1826 geometries per precision:
  - Q within 1.40 / 1.20 eps.
  - Pitched straight z within 16.4 ulps of its own size (the base was off by up to 4.5e15).
  - Transverse offsets within 2.18 / 2.34 ulps.
  - Offsets alone and rolls alone are exact.
- **Census check on 334 straight instances per precision (10–30 m magnets, dense pitch grid):** z at most 0.455 / 0.763 of X, none RED.
- **ForwardDiff** derivatives through the new delta match the base's within 2.2e-16.
- **Patch girder** within X (at most 0.98).
- **New beyond row:** the 1 cm quadrupole at 10.1 mrad reads RED undeclared, as a beyond row must.
- **Device IR:** F's delta and frames run only in `compile_runtime` on the host, so no device IR changed. H changed nothing under src/.
- **Neighbours of F's e506d49a test fix:** every other test caller reads a declaration that still exists, or guards against `nothing`.
- **H's decision (RV4-6):** reproduced with one process per arm, 3 rounds interleaved.
  - Wide beam: 3.020 (tree) against 3.057 (`uq`) ns per particle per slice, +1.2 %, spreads 0.006 / 0.016.
  - Elliptic −27.5 %; near-round −19.7 % and −18.8 %.
  - Px hashes equal across all six processes.
  - Bitwise against the base's w on my grids:
    - On the device: `q`, `qc`, `p`, `pc`, `uq`.
    - On the host: `p`, `q`, `uq`, `b`.
    - `qc` and `pc` differ on the host only in the NaN payload at NaN arguments.
  - `p`'s ForwardDiff digests equal the base's. H applied the owner's rule as written.
- **Rounding suite files with CUDA hidden (`CUDA_VISIBLE_DEVICES=`, as on CI), on F's trees:**

| tree | file | result | units | passes | broken | time |
|---|---|---|---|---|---|---|
| d16ea61d | rounding_float32 | ok | 7 | 3654 | 4 | 17.9 min |
| d16ea61d | rounding_float64 | failed: MethodError in `_declared_cpu_cuda(::Nothing, …)` at line 174, 9 units not run | 3 done | – | – | – |
| e506d49a | rounding_float64 | ok, 0 exactly-once violations | 13 | 3861 | 3 | 21.0 min |
| e506d49a | core | ok | 26 | 405 | 1 | – |

The d16ea61d failure is the defect F's e506d49a fixes. In both runs the CUDA halves skip loudly. These were `only=` runs, not a gate; the 28 other suite files were not run.

## Not covered
- **Item 3:** the integrated tree's suite accounting. The coordinator had not said the tree was complete, and F had not landed on main when I stopped.
- **H's host cost:** not reproduced. Node 1 was loaded by F's runs.
- **Full gate:** not run.
- **`validation/tracking_backend_consistency.jl`:** not run by me.
- **CUDA arm (G):** not run on my census scans; CPU arm only. F's frames are shared by both backends.
- **Curved girders:** their design-frame reference against 512 bits was not judged. It reads 1e6–1e9 ulps because the reference takes the design frames as rounded to T.
- **Rounding_float32 on e506d49a:** not re-run. e506d49a changed only `rounding_float64.jl`, so the d16ea61d run stands for it.

My /tmp detached worktrees are removed. /tmp/claude-octopus-fh/F/tree_e506 is F's and was left in place.

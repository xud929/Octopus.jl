## Unit F report (the faces' offset and Horner loop session, 2026-12-13): a pitched frame's faces' offset formed from small quantities

Branch `worktree-agent-aaab01931cbbe187b`, rebased onto main `bb638e9b`, which changed only docs, so there were no conflicts. I pushed nothing and did not touch the ledger or main. The checks below ran on 517a5148. The rebased e0554fa8 has the same src/, test/, ext/ and validation/ (`git diff --stat` empty).

**Commits, oldest first:**
- **674dc1bb** `fix(elements): a misaligned frame's faces' offsets formed from small quantities, the faces' offset cause removed, the curved cause on turning axes and girders`
- **fd6a1377** `fix(contracts): the pitched frame's beyond row a 1 cm quadrupole, the curved cause's why names its member rule and its best instances`
- **a73252a3** `test(rounding): the pitched frame's cpu-against-cuda bound read as nothing where no cause is declared`
- **e0554fa8** `fix(elements): a pitched curved frame's px declared at 65536, beyond a quarter of the merged 32768`
- **b0b580b6** `docs(history): unit f's probes, census excerpts and checks on 517a5148`. Contents: `F/probes/` (f_frames.jl, f_read.jl, f_summarize.py, f_qresidue.jl, f_qjoin.py, f_evidence.py) and 19 excerpts in `F/out/`, each under 61 kB. Bulk logs are in `result/faces_offset_horner_2026_12_13/F/`.

### 1. What changed
**The frames.** `_misalign_frames` and `_misalign_frames_from` now form each face's offset from its design face from small quantities:
- entrance: `o_in = Ac (d + (W − I) X_en)`;
- exit: `o_out = −Q_ex' Ac (d + (W − I) X_ex)`.

The design faces are `C + Ac X` exactly, by the arc's homogeneity; for a line, `Aref` is a rotation. `W − I` comes from the new `_misalign_matrix_delta`:
- each rotation is `I + E`, with `E` built from the sine and from the versine `2 sin²(a/2)`;
- a product's delta is composed as `A + B + A B`, in `_misalign_matrix`'s order;
- the MAD-X ref_tilt conjugation is `R'(W − I)R`.

The axes Q are unchanged. The pitched faces' s-offset is now `(L/2)·2 sin²(p/2)`, and a z offset alone is exactly dz.

**The frames, measured against 256 bits** (`F/out/frames_base_and_new.out`). Magnets 0.2–30 m, pitches 1e-8–10 mrad, both conventions, with roll and ref_tilt:

| Quantity | 465e4705 | Now |
|---|---|---|
| z offset error | up to 8.1e15 ulps of its own size (0 at p = 1e-8 in Float64; 0 in Float32 below ~3e-4) | ≤ 5.73 ulps of L p² (≤ 4.7 of its own size) |
| on-axis z after one pass, 10 m magnet, ulps of the default beam's z scale (Float64 / Float32) | 1230 / 1053 | ≤ 0.4 / 0.7 |
| curved-body and girder offsets | up to 1.4e16 ulps of their own size | ≤ 3.5 ulps |

The theory note `docs/theory/misalignment_and_patch_maps.md` gains §5.1 with these numbers.

**Declarations** (census rule: CPU arm at 2000 particles on the full scan; curved bodies and girders also at 400; both arms on the set rows, lines and candidates):

| Cause | Before | After | Basis |
|---|---|---|---|
| "a pitched frame's face offset (z)" | F64 8192 any pitch, F32 4096 from 2^-15 | **removed** | z within X everywhere: ≤ 0.41 of C_A max(envX,1) to 3 m, ≤ 0.58 on 6–30 m straight magnets. Both arms, z CPU-against-CUDA ≤ 25 ulps (G 0.78). Not the last cause naming its todo row. |
| curved element, renamed "a misaligned curved element or beam line holding a bend (its frame's axes turn)", x/px/z | 32768 / 65536 | **32768 / 32768** | Guard narrowed to axes not exactly the identity (RV4-5): identity-axes instances read ≤ 0.20 / 0.41 of X. Extended to girders holding a bend (RV4-4). Worst x/px where it alone holds them: bends 5871 / 3074, girders 7260 / 4913 ulps (400 particles). z ≤ 113 / 90 (1.7 / 1.37 of X), so z stays named. |
| new: "a pitched curved frame's px (…pitch sine from 2^-15 up to 10 mrad)" | — | **65536 / 65536** | RV4-10: px reads 11850 / 10460 where the curved and momenta causes merge at 32768, factor 2.8 / 3.1 where the rule asks 4. The base had 13250 / 11250 there. x reads ≤ 7527 / 6258. |
| pitched frame's momenta (32768; CPU-against-CUDA 16384·q) | unchanged | unchanged | why text corrected with particle counts |
| translation (4096·envX) | unchanged | unchanged | |

**Instance set** (`_rounding_instances`):
- Rows added:
  - `sbend L 1 angle 0.1 nst 4, x_pitch 1e-8`
  - `sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y_pitch 2e-5`
  - `… y_pitch 2e-3`
  - `girder of two bends, 3 m, x_offset 1e-4 (RV4-4)`
- Beyond row: two rows replaced by `quadrupole of 1 cm y_pitch beyond the 10 mrad edge`, which reads py 2573 / 3021 ulps (40 / 47 of X), undeclared. The old 0.4 m quadrupole and 1 m sextupole read no violation once z was fixed: their base B was z, and the translation's 4096 holds their px and py.
- Witness table: the face-offset entry is removed, the curved key renamed, the new cause added.

`_holds_bend` methods for `RefTilted` and `CompositeLine` were placed beside their types in `ref_tilt.jl` and `beam_line.jl`, a 2-line edit to each; neither file is owned by another unit.

**Instances the removal turns from "members" (X off) to judged:**
- straight misaligned lines pitched below 2^-15 in Float64: ≤ 0.18 of X;
- curved girders whose axes are exactly the identity: ≤ 0.46.

Other curved girders now take the curved cause.

### 2. Red first
The new testset is "A pitched frame's faces' offsets are formed from small quantities, within a few ulps of their 256-bit values" (elements_tracking.jl). Its references do not run the delta (RV4-1):
- the delta entrywise against `_misalign_matrix(BigFloat) − I`;
- the offsets against 465e4705's face-difference composition in 256 bits;
- the on-axis pass;
- the Float32 offset nonzero at a pitch of 1e-4;
- a z offset alone equal to dz exactly (RV4-2);
- curved bodies and girders.

| Run | Result |
|---|---|
| on 465e4705, delta installed by a prelude | 3048 pass / **1099 fail**, including all 24 z-offset cases |
| RV4's planted delta, wrong composition order | **416 fail** |
| RV4's planted delta, cross term dropped | **611 fail** |
| final tree | **4147 / 4147** |

The two pitched-frame testsets now also show a planted z defect read by X below and above 2^-15 in both precisions; that case was the face offset's on the base.

### 3. Moved pins and blast radius
- RV2-9 case "3 m quadrupole pitched 1e-7": its Float64 expectation was dropped; it is now undeclared and within X.
- `rounding_suite_pitched_frame`: z is declared by no cause; below 2^-15 nothing is declared at all.
- Offset-only bend test: in Float64 it is now undeclared (identity axes) and within X.
- `ccbound` (rounding_float64.jl:174) made nothing-safe.
- lattice_machine girder test (4): its call passes the delta.

Checked and green: "Misalignment maps", "PTC consistency" (50/50), "Nested lines…" (48/48) extracted, and the full elements_tracking file. Not run: `ptc_elements` "Distributed RF roll controls…" (≤ 2e-16) and `large_lattice_execution` "Large physical assemblies…" (atol 2e-15); the full gate covers them.

`validation/lattice_magnet_fingerprint_digests.tsv` was **not run**. Expected to move: `quad_misaligned` (pitch 1e-4), `sbend_misaligned` (curved offset), and `whole_line` if it holds them. Likely bitwise: `drift_misaligned` and `quad_b0_misaligned_o4` (offset and tilt only).

### 4. Checks on 517a5148 (detached /tmp tree, NUMA node 1, jl-F)
| Run | Accounting | Wall | Per file (testsets / passes) |
|---|---|---|---|
| `only=rounding_float64,rounding_float32,elements_tracking`, CUDA active | 184 units, **0 exactly-once violations** | 26.9 min | core 26/406, elements_tracking 138/12275, rounding_float64 13/3881, rounding_float32 7/3675; 0 fail, 0 error, 0 broken |
| same, `CUDA_VISIBLE_DEVICES=` | 184 units, **0 violations** | 22.8 min | 405 / 11851 / 3879 / 3672 passes; broken 1 / 31 / 3 / 4, all named CUDA skips |
| `validation/tracking_backend_consistency.jl`, `OCTOPUS_REQUIRE_GPU_CONTRACT=1` | 8/8 contract checks passed; 311 + 311 instances within G on CPU/CPU and CPU/GPU; 0 NOT JUDGED; 2 CPU-only rows per precision | 16.2 min | — |

- The declared-bounds tripwire is green: 13 / 11 causes read, each bounding a coordinate.
- The GPU had no co-tenants at the start of each run.

Earlier runs:
- **a801bff3**: the two beyond rows red, 16 units not run.
- **d16ea61d**: line-174 MethodError, 9 units not run.
- **e506d49a**: green with CUDA, 27.4 min; I stopped its no-CUDA run at 10 min when RV4-10 arrived.

### 5. Findings not fixed
1. **RV4-8, best instance.** The curved cause's 32768 holds a 3 m bend of 0.3 rad pitched below 2^-15 that reads 5.3–17.6 ulps in Float32 (factor ~1900) and 531–2924 in Float64. The quantity the reading follows was not found:
   - not the bend angle;
   - not the axes' rounding residue: ≤ 0.6 eps on 108 curved instances per precision, rank correlation 0.01 / 0.43 (`F/out/axes_residue_vs_reading.out`).

   The factor is stated in the cause's why. It needs a todo row.
2. **RV4-9.** On a misaligned line the curved cause is a member's declaration, so the reader's member rule turns X off on every coordinate of the girder. This is stated in the why. It needs a todo row: reading a line whose wrap is its only declared op as a declared instance.
3. **Beyond 10 mrad**, the momenta's quantum exceeds the translation's bound: a 0.25 m sextupole pitched 50 mrad reads py 2.55e4 / 2.10e4 against 4096·envX, red by its own declared class (`F/out/beyond_candidates_n400.out`). This is the documented limit, now visible through the translation.
4. **The spurious pitch sine of an offset-only composed girder is not removed** by the offsets' form, because it comes from the axes: 2.8e-17 in Float64 and 1.5e-8 in Float32 on the 3 m two-bend girder (`F/out/q_identity.out`). It is a sibling of unit P's finding 3.
5. **Census probe fixture.** The multipole of 20 m, k1 0.02, k2 0.5, nst 24 loses particles at turn 3, so its rows are red by losses on both trees. Not a frame defect.

### What did not run
- the full gate;
- `lattice_magnet_fingerprint.jl`;
- suite files other than rounding_float64, rounding_float32, elements_tracking and core.jl (no separate `only=core` run);
- the both-arm census at 2000 particles on the full pitch scan (CPU arm only there; both arms at 400 on the set rows, lines and candidates).

Scratch: `/tmp/claude-octopus-fh/F/` (small files). All my detached trees are removed.

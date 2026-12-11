# Unit UF report (saved by the coordinator from the unit's final message, 2026-12-11)

The faces and the dipole fringe now read b0 + kn[1], PTC's total BN(1). The red test failed on 94781b4 (31 of 49),
it passes 49 of 49 on the unit's tree, and no existing pin or committed digest moved. No full gate ran.

Branch `worktree-agent-a1a0412c98500e34e`, fast-forwarded to `94781b4`, then one commit, `67b1a4d`
`fix(elements): the pole faces and the dipole fringe read b0 + kn[1], ptc's total bn(1)`. Nothing pushed.

## PTC convention, read in the source (MAD-X 5.03.06 `libs/ptc/src` ; Bmad `forest/code`)
- SBEND dipole: `POTTILT%K(1)=POTTILT%B0+POTTILT%K(1)` Sn_mad_like.f90:1626 ; :1716; stored as `BN(1)` by
  `S2%BN(I)=flip*S1%K(I)/FAC(I)` at :2744 ; :2852.
- Faces: `fringe_TEAPOTr` Sh_def_kind.f90:11267 ; :14019 calls `FACE(EL%P,EL%BN,EL%H1,X,k)`, which through the generic
  `FACE` (:444 ; :776) resolves to NEWFACER (:3650 ; :5358), not FACER as the note cites; NEWFACER reads BN(1) too;
  `FRINGE_dipoleR` `B=EL%CHARGE*BN(1)` :3800 ; :5511; `wedger` `B1=EL2%P%DIR*EL2%P%CHARGE*EL2%BN(1)` :13020 ; :16256.
- Either body: `SSECH1R` (:10467 ; :12890); the faces read BN(1) in both. Straight kinds: `EDGER` (:4207 ; :5929)
  passes the same BN. Multipole fringe: `MULTIPOLE_FRINGER` keeps only AN(1) at J=1 under BEND_FRINGE (:3471 ; :5180).
- Apart from FACER/NEWFACER nothing reads differently from the note. Evidence `out/ptc_lines.out`.

## The change
`_bend_strength(b0::T, kn::NTuple{N,T}) = N >= 1 ? b0 + kn[1] : b0`; a magnet with only one of the two nonzero sees it
bit for bit as before. Readers re-walked: `_entrance`, `_exit` (`_face_c`, `_fringe_dipole_exact`, `_fringe_dipole_sad`,
`_fringe_dipole_sad_soft`, `_wedge_after_rot`, `_wedge_before_rot`), `_face_pair_is_identity` (the compile's geometry
bit), `_sad_soft_edge_unmeasured` (read by `_cross_backend_rounding`); `drop1` still leaves kn[1] to the dipole fringe.
At total zero (kn[1] = -b0) the face pair is the identity and left out, as in the `:drift_kick` twin; PTC's BN(1)=0
gives the field-free ROT_XZ/WEDGE pair there too. No other file copies the old rule. Docs: the docstring cites PTC
in both copies; the compile comment on the dual b0 rewritten; theory note dual-b0 paragraph rewritten and section 6.3
gains "Which dipole the faces see"; the comment on test (h) updated.

## Red, then green
Testset in `test/suite/elements_tracking.jl` after the face-pair testset. Red on detached 94781b4 with the final test:
18 pass, 31 fail (`out/red_test_base.out`): `_bend_strength(0.08, (0.02,))` = 0.08; twins (b0 0.08, kn[1] 0.02, h 0.1,
nst 64, order 4) differ in px by 2.0e-6 with faces 0.05, 1.0e-9 to 2.3e-6 across edge/face-curvature/SAD/every-fringe
variants; a dual b0 of value 0 reads 4.81e-6 in x (1.03e-5 max) from the Float64 element, which jumps by the same
between b0 = 0 and +-1e-7; total-zero faces still read b0; CUDA arm red as well. Green on 67b1a4d: 49 of 49
(`out/green_test_fixed.out`), tolerances about twice the measured:

| check | measured | tolerance |
|---|---|---|
| twins, dipole only | 9.8e-13 (face-free control's integration difference) | 2e-12 |
| twins, with a gradient | 4.5e-11 (same cause) | 1e-10 |
| dual against Float64 element | 1.1e-17 (1.7e-18 face-free) | 1e-15 |
| continuity in b0 | 1.7e-15 | 1e-12 |
| total-zero faced against faceless | bitwise | bitwise |
| CUDA `:exact` against CPU `:drift_kick` (RTX 4500 Ada, Float64, 2000 particles, 3 turns) | 2.9e-12 | 1e-11 |
| CUDA `:exact` against CPU `:exact` | 4.8e-18 | 1e-15 |

## Blast radius
Census `probes/census_b0.py`, `out/census_b0_all.out`: six suite call sites with b0 and kn[1] both nonzero. Moved
(property tests, green): `elements_tracking.jl:2345` symplecticity sweep "bend with normal dipole error"; :9691 the
curved-frame content grid's `kn=(0.02,)` row. Not moved: :6804, :6809, :6815, :6821 (no faces or edge);
`Contracts.jl:5061-5085` (`:drift_kick`); MAD-X translations (`:drift_kick`); `sad_fringe_bbscl_comparison.jl` (no kn);
the effectiveness contract's probes (kn[1] = 0). No pin, digest or committed number moved.

## Fingerprint
344 committed digests reproduced on both trees (`stored`). Four cases added: `sbend_b0_kn1_faces`,
`sbend_b0_kn1_faces_dk`, `sbend_b0_kn1_nofringe`, `sbend_b0_kn1_total_zero_faces`. `compare` base vs UF (cuda, 232 s
and 222 s): 352 bitwise, 8 differ: the two faced `:exact` cases, CPU and CUDA, both precisions:
`sbend_b0_kn1_faces` x 4.44e-6, px 1.38e-6, y 3.16e-6, py 8.95e-7, z 5.7e-7; `sbend_b0_kn1_total_zero_faces` x 3.52e-3,
px 4.83e-3, z 1.04e-3; the `:drift_kick` twin and the faceless magnet bitwise. Table gains 16 rows (earlier rows
unchanged), header addendum; `stored` against it 360 equal.

## Backend consistency
`validation/tracking_backend_consistency.jl` (OCTOPUS_REQUIRE_GPU_CONTRACT=1, N = point): 205 Float64 and 203 Float32
instances within their classes on CPU/CPU and CPU/GPU; 8 contracts passed, 0 failed; 28 + 28 regime rows NOT JUDGED
(unmeasured by design); wall 790 s against 1800 s.

## Suite files (driver, CUDA active, one at a time)

| run | file | core.jl | wall |
|---|---|---|---|
| only=elements_tracking | ok: 122 units, 9259 pass, 0 skip, 30.5 min | red on "Architecture integrity" (the uncommitted-to-index evidence dir UF/ not in docs/README.md) | 31 min |
| only=ptc_elements | ok: 233 pass, 1.3 min | ok: 398 pass, 4.8 min | 5.5 min |
| only=madx_ptc | ok: 161 pass, 1.8 min | ok | 5.5 min |
| only=cuda | ok: 928 pass, 12.1 min | ok | 12.8 min |

(The last three ran with the untracked evidence directory moved out of the tree.)

## Not run
No full gate; no other suite file; elements_tracking not re-run with the evidence set aside.

## Surprises (reported, not fixed; recorded in the theory note as observations)
1. PTC's exact bend reaches NEWFACER, an exact-form face-curvature map that also updates x and z; Octopus's `_face_c`
   and the theory note's section 6.3 step 2 implement FACER's expanded form. No PTC comparison sets h1/h2: unverified.
2. The multipole fringe without BEND_FRINGE: its j = 1 term sums kn[1] without b0 while PTC's reads BN(1).
   Reproduction: b0 0.08, kn (0.02, 0.3), `bend_fringe=false`, `fringe=:multipole`: the `:exact` and `:drift_kick`
   twins differ by 3.2e-8 (`out/uf_twins_fixed.out`, last row). MAD-X translations unaffected (b0 folded into kn[1]).

## Files
Committed `docs/history/simplification_batch_s1_2026_12_11_evidence/UF/` (`probes/`, `out/`). Scratch
`/tmp/claude-octopus-sb1/UF/` (`fp_base/`, `fp_new/` ~110 MB raw arrays; `out/` full logs).

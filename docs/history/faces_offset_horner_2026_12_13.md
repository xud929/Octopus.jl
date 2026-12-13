# The pitched faces' offset and the Horner loop (2026-12-13): unit F, unit H, the review

A small code batch of two owner items the rounding simplification batch's fourth session left
([record](simplification_batch_s4_2026_12_13.md), section 7), chosen by the owner at this session's interview in place of
plan step (10), which moves to the next session ([handoff](../HANDOFF.md) of `465e4705`, section 8). Evidence:
[`faces_offset_horner_2026_12_13_evidence/`](faces_offset_horner_2026_12_13_evidence/README.md). Predecessor:
[the fourth session](simplification_batch_s4_2026_12_13.md).

## 1. The interview and CI run 531

Section 1 of the handoff of `02ed0a53` verified (`main` level with `origin/main` at `02ed0a53` after a fetch, the tree
clean, the main checkout and `paper-cpc` the only worktrees, no job running, the GPU idle), with two differences: CI run
531 (id 49133303639, `02ed0a53`) was still running at the interview, and `/tmp` had 9.9 GB free, not about 8. CI run 531
came back green after the interview: 59 min 54 s, the rounding files 25.0 and 14.0 min on the runner against run 530's
15.9 and 16.0 (`lattice_machine.jl`, untouched, 26.6 against 15.8: the runner's variance carries most of Float64's
rise), `mpi.jl` 46.2; recorded in the ledger archive's CI table (`f147fea3`). The last session's `/tmp` scratch was
removed then.

The owner's answers, one interview (after a question on what the "small code batch" was): (1) both items in one
session, in place of step (10): unit F, a pitched frame's faces' longitudinal offset formed from small quantities,
`(L/2) 2 sin^2(p/2)` (item (4) of the row "Kernel rewrites proposed by the simplification batch's fourth session");
unit H, RV3-18's single Horner loop over per-lane coefficient tables for the Float64 w(z); (2) the Horner loop adopted
only on a clear win, faster on the elliptic, near-round and wide beams alike with w's accuracy against the 256-bit grid
unchanged, otherwise the code kept, the measurement recorded and the near-origin series' 40% accepted; (3) the faces'
offset the first rewrite, the others after step (10); (4) one unit per item (F at high, H at xhigh with the GPU's
priority) and one reviewer at xhigh; the push on a green full gate; agent worktrees and depots; the old scratch removed
after CI run 531; (5) the Perlmutter harness not run, carried.

## 2. The work

Base `465e4705` (the approval and the evidence directory indexed). Each unit in an agent worktree from `origin/main`
fast-forwarded to the base, a depot of its own (`result/faces_offset_horner_2026_12_13/bin/jl-<unit>`), its CPU work
pinned to a NUMA node (H on node 0, the GPU's; F and the reviewer on node 1). Briefs:
[`common`, `brief_F`, `brief_H`, `brief_RV4`](faces_offset_horner_2026_12_13_evidence/coordinator/).

### 2.1 Unit F (high): a misaligned frame's faces' offsets formed from small quantities

[Report](faces_offset_horner_2026_12_13_evidence/F/report.md), commits `674dc1bb`, `fd6a1377`, `a73252a3`, `e0554fa8`,
evidence `b0b580b6`. `_misalign_frames` and `_misalign_frames_from` form each face's offset from its design face from
small quantities, `o_in = Ac (d + (W - I) X_en)` and `o_out = -Q_ex' Ac (d + (W - I) X_ex)`: the design faces are
`C + Ac X` exactly by the arc's homogeneity, and `W - I` comes from `_misalign_matrix_delta` (each rotation `I + E` with
`E` from the sine and the versine `2 sin^2(a/2)`, a product's delta `A + B + A B` in `_misalign_matrix`'s order, MAD-X's
`ref_tilt` conjugation `R' (W - I) R`). The axes are unchanged. A pitched straight magnet's faces' s-offset is now
`(L/2) 2 sin^2(p/2)` and a z offset alone is dz exactly. Against 256 bits (magnets of 0.2 to 30 m, pitches 1e-8 to 10
mrad, both conventions, roll, `ref_tilt`): the faces' z offsets were up to 8.1e15 ulps of their own size (0 at a pitch
of 1e-8 in Float64, 0 in Float32 below about 3e-4) and are within 5.73 ulps of L p^2; an on-axis particle's z after one
pass of a 10 m magnet 1230 / 1053 ulps of the default beam's z scale, now at most 0.4 / 0.7; curved bodies' and girders'
offsets up to 1.4e16 ulps of their size, now within 3.5. The theory note
[`misalignment_and_patch_maps.md`](../theory/misalignment_and_patch_maps.md) gains section 5.1.

Declarations, by the census's rule (the CPU arm at 2000 particles on the whole scans, curved bodies and girders at 400
too, both arms on the set's rows, the lines and the candidates):

| cause | before | after | basis |
|---|---|---|---|
| a pitched frame's face offset (z) | Float64 8192 at any pitch, Float32 4096 from 2^-15 | removed | z within X everywhere, at most 0.41 of C_A max(envX, 1) to 3 m and 0.58 on straight magnets of 6 to 30 m; CPU against CUDA at most 25 ulps (G 0.78) |
| a misaligned curved element, now "... or beam line holding a bend (its frame's axes turn)", x, px, z | 32768 / 65536, any offset or roll | 32768 / 32768, the axes not exactly the identity; misaligned lines holding a bend included | identity axes read within X (at most 0.20 / 0.41); worst where it alone holds x and px: bends 5871 / 3074, girders 7260 / 4913 ulps; z at most 113 / 90 (1.7 / 1.37 of X), kept named |
| a pitched curved frame's px (pitch sine from 2^-15 to 10 mrad), new | (the merged 32768) | 65536 / 65536 | RV4-10: px 11850 / 10460 where the curved and momenta causes merge (the base 13250 / 11250), x at most 7527 / 6258 |
| the pitched frame's momenta; the translation | 32768 (CPU against CUDA 16384 q); 4096 envX | unchanged | the momenta's `why` given its particle counts |

The instance set gains four rows (`sbend L 1 angle 0.1 nst 4, x_pitch 1e-8`; `sbend L 3 angle 0.3 k1 0.2 nst 8 o4,
y_pitch 2e-5` and `... 2e-3`; `girder of two bends, 3 m, x_offset 1e-4 (RV4-4)`); the pitched momenta's two beyond
rows, whose B on the base was z, replaced by a 1 cm quadrupole pitched beyond the 10 mrad edge (py 2573 / 3021 ulps, 40 /
47 of X, undeclared); the witness table follows. Instances the removal turns from "members" (X off) to judged: straight
misaligned lines pitched below 2^-15 in Float64 (at most 0.18 of X) and curved girders whose axes are exactly the
identity (at most 0.46). Red first: the testset "A pitched frame's faces' offsets are formed from small quantities,
within a few ulps of their 256-bit values" (`elements_tracking.jl`), its references not running the delta (RV4-1: the
delta entrywise against `_misalign_matrix(BigFloat) - I`, the offsets against the base's difference of the faces in 256
bits), with the on-axis pass, the Float32 offset nonzero at 1e-4, a z offset alone exactly dz (RV4-2), curved bodies and
girders: on the base with the delta installed 3048 pass and 1099 fail (every z-offset case), on the reviewer's two planted
deltas 416 and 611 fail, on the final tree 4147 of 4147. Moved pins: the RV2-9 case at 1e-7 (now undeclared and within
X), `rounding_suite_pitched_frame` (z declared by no cause), the offset-only bend (undeclared in Float64), the
CPU-against-CUDA helper made to read a missing declaration as no bound (`a73252a3`, after its MethodError). F's own
intermediate runs found two of these: on `a801bff3` the two old beyond rows red (16 units not run), on `d16ea61d` the
helper's MethodError (9 units not run). Checks on `517a5148` (`src/`, `test/`, `ext/` and `validation/` equal to
`e0554fa8`'s), a detached tree under `/tmp`: `rounding_float64`, `rounding_float32`, `elements_tracking` and core whole
with CUDA active (184 units, 0 exactly-once violations, 26.9 min) and with CUDA hidden (184 units, 0 violations, 22.8
min, the broken counts the named CUDA skips); `validation/tracking_backend_consistency.jl` with
`OCTOPUS_REQUIRE_GPU_CONTRACT=1` 8 of 8 (311 + 311 instances within G, 16.2 min); the declared-bounds tripwire green
(13 / 11 causes read, each bounding a coordinate).

### 2.2 Unit H (xhigh): one Horner loop for the Float64 w(z), measured, not adopted

[Report](faces_offset_horner_2026_12_13_evidence/H/report.md), evidence commits `2a0dcdd2`, `7e7b39d9`; no `src/` file
changed. Baseline on the base (the GPU otherwise idle): W's cost probe reproduced (elliptic 4.41 / 4.31 ns per particle
per slice at 1 / 5 slices against 3.16 / 3.12 on Weideman's form alone; near round 6.45 / 7.39 against 6.33 / 6.71; wide
3.00 against 3.29), the reviewer's sorted probe likewise. Variants installed in the real kernel by top-level `@eval`
(both backends recompiled), timed by CUDA events (median of five interleaved round medians, spreads 0.006 to 0.043 ns):
one loop with an `ifelse` between the two forms' constants per step (`a`; the series padded at the END with a zero, so
its 40th step is the tree's epilogue product and the series lanes do the tree's arithmetic), the prologue and epilogue
branch-free (`b`), a table indexed by the lane's form (`c`), the prologue on every lane (`p`, `pc`), Weideman's
arithmetic shared between prologue and epilogue (`q`, `qc`, `q2`), the steps written out (`u`, `uq`), and the tree's
two loops written out without unifying (`tu`, attribution only). On the device clock every unified variant is faster on
the elliptic beam (`q` 3.109 against 4.319, -28%; `uq` 3.100) and the nearly round beams (`uq` -20% and -19%; `q` -1.1%
and -8.3%), and **every one is slower on the wide 1 mm beam** (tree 2.907; `q` 2.951, +1.5%; `uq` 2.940, +1.1%; `u`
2.925, +0.7%; repeated: tree 2.901, `uq` 2.937), beyond the spread: the wide beam's particles all take the series, so
its warps never diverged and any per-lane selection adds work to each step. By the owner's rule nothing is adopted; the
40% is accepted. `p`, `pc`, `q`, `qc` and `uq` are bitwise the tree's w on the host and on the device on W's dense
grids (the series, Weideman's form, the fraction and its shortcuts, the reflection, |z| = 1 stepped by ulps, signed
zeros) and bitwise in the real kernel's px and py after 170 turns on all six fixtures; `a`, `c`, `u` and `q2` differ on
the device in Weideman's region (the NVPTX backend contracts |L - iz|^2 or the epilogue's denominator differently; `u`
5.18 eps from the 256-bit w against the tree's device 4.49). Host cost per call, one thread: series region tree 54.96 ns,
`q` 55.87, `uq` 60.75 (+10.5%); the CPU kick within the run-to-run spread for every variant. Findings: the device's
distance from the host on the tree, 3.573 eps of |w| at |z| = 1 stepped by ulps (the docstring's 2.6, the suite's
bound 4; the reviewer's RV4-3: 4.15 on the elliptic kick's own arguments); a host-side state of about 3 ms per `track!`
call that came and went between blocks of a long probe process (the wall clock only); `uq`'s near-round gain
unexplained (`tu` shows writing the steps out alone is slower).

### 2.3 The lattice-magnet fingerprint (coordinator)

Unit F named `validation/lattice_magnet_fingerprint.jl` not run (not part of the suite or CI; its committed digest table
is a pin). The coordinator ran it on the base (`bb638e9b`, the source of `465e4705`) and on F's tree (`b0b580b6`), each
from a detached worktree under `/tmp` in a depot of its own, CUDA active, the GPU otherwise idle
([`coordinator/run_fp.sh`](faces_offset_horner_2026_12_13_evidence/coordinator/run_fp.sh), outputs
[`fingerprint/`](faces_offset_horner_2026_12_13_evidence/fingerprint/)): the base reproduces all 360 stored digests; F's
tree moves 12 arrays and keeps 348 bitwise: `quad_misaligned` (pitched 1e-4), `sbend_misaligned` (a curved frame moved)
and `whole_line` (it holds both), Float64 and Float32, CPU and CUDA; `drift_misaligned` and `quad_b0_misaligned_o4`
(offsets and tilt only) bitwise. Worst over 3 turns, ulps of the coordinate's scale, CPU, Float64 (Float32):
`quad_misaligned` z 48 (10), x 13 (8); `sbend_misaligned` x 10 (117.5), z 5 (289); `whole_line` z 29 (114). G within on
all 182 CUDA cases on both trees; X on `whole_line` within on both, its z toward the 256-bit result (Float64 17.16 ->
12.66, Float32 35.39 -> 11.64 ulps of the element-boundary scale, CPU). The 12 rows re-recorded from F's tree with an
addendum in the table's header; `stored` on F's run against the new table: 360 equal.

## 3. The review

Reviewer RV4 (xhigh, node 1; [leads](faces_offset_horner_2026_12_13_evidence/RV4/RV4_leads.md),
[report](faces_offset_horner_2026_12_13_evidence/RV4/report.md)), launched with the units, read F's working tree and
commits as they came (a wip commit, then `a801bff3`, `d16ea61d`, `e506d49a`) and reproduced H's measurement; its leads
went to F through the coordinator while F ran. 10 leads: 0 Critical; 1 Major, RV4-4 (a misaligned beam line holding
bends read B on x and px that no cause covered: Float32 RED undeclared already on the base, 25.5 of X with an offset
alone; Float64 "ok" only because the face offset's z-only cause made the girder a line with a declared member, so the
planned removal would have turned it RED); 5 Minor (RV4-1, the red-first test's 256-bit reference ran the new delta
itself, so a delta composed in the wrong order passed 4074 of 4075 assertions and one without its cross term all of
them; RV4-2, a z offset alone read B undeclared on the base, up to 32 of X on a 30 m magnet, fixed by F's form but not
pinned; RV4-5, the curved cause held offset-only bends far inside X; RV4-8, the narrowed Float32 curved bound 1900 times
above its best instance; RV4-10, a pitched curved frame's merged px bound inside the rule's factor four); 4 Notes
(RV4-3, the Float64 w's device-host distance on the kick's own arguments, pre-existing; RV4-6, H's decision reproduced in
one process per arm, wide +1.2%, elliptic -27.5%, near round -19.7 / -18.8%; RV4-7, an argument rebound to a Bool; RV4-9,
a girder's curved cause silences X on all its coordinates through the reader's member rule). All but RV4-3 and RV4-6
resolved on F's branch before it landed, RV4-10 by a fourth commit after the reviewer's final report (`e0554fa8`). Checked and found sound: F's frames against an independent
512-bit reference on 1826 geometries per precision (the axes within 1.40 / 1.20 eps, a pitched straight magnet's z
within 16.4 ulps of its own size, the base up to 4.5e15; transverse offsets within 2.34 ulps; offsets alone and rolls
alone exact), the derivatives through the new delta (within 2.2e-16 of the base's), 334 straight instances per precision
of magnets to 30 m on a dense pitch grid (z at most 0.455 / 0.763 of X), a girder turning through a patch (within X, at
most 0.98), the new beyond row, F's frames host-only (no device IR changed). Not covered: the CUDA arm of its census
scans, H's host cost (node 1 loaded), the integrated tree.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The owner's "clear win" read as: on every fixture of W's cost probe the median below the tree's by more than the
  run-to-run spread, the arms interleaved, the co-tenants stated, the host cost not worse beyond noise; accuracy
  unchanged read as bitwise identical w on host and device, or within 0.05 eps per region of the current against the
  256-bit w (H's brief).
- RV4-4 fixed in the session by unit F (a declaration by the census's rule, the owner's standing answer that a
  declaration is decided in session on a measurement), before the face offset's cause was removed, rather than carried.
- RV4-10 relayed to F after the reviewer's final report (the rule's factor four applied, not a new decision).
- RV4-9 (the member rule's price on girders) stated in the cause's `why` and carried as a row: changing how the reader
  judges a line is a reader design, not this batch's.
- RV4-8 (the curved cause's best instance 1900 times below its Float32 bound): the quantity the reading follows not
  found in a short measurement; the factor stated in the `why` and carried in a row.

## 5. Measurements

Each unit's report carries its tables with probes and outputs. Timings on a shared machine (up to three units' Julia
processes, the GPU shared; H had its timing priority, and each GPU timing names its co-tenants: none in H's decisive
runs). The rounding files' minutes in F's runs on `517a5148`: the three files and core 26.9 min with CUDA active, 22.8
hidden; the reviewer's runs with CUDA hidden `rounding_float32` 17.9 min, `rounding_float64` 21.0.

## 6. The gate

Run by the coordinator on the commit carrying this record (the session's final tree: unit F's code, the re-recorded
fingerprint table and the ledger), from a detached worktree under `/tmp` in the coordinator's depot
(`coordinator/run_gate.sh`): `only=core`, then the full gate in its parallel form, CUDA active, 4 threads; beside it,
both rounding files whole with CUDA hidden (`coordinator/run_cpu_only_both.sh`, NUMA node 1, a depot of its own). The
logs: `result/faces_offset_horner_2026_12_13/gates/`. The push followed only a green gate (the owner's answer 4); the
result is in the next handoff's section 1 and the next ledger touch, CI's run of the push owed to the next session.

## 7. Questions for the owner (the next handoff asks them)

1. The next session: plan step (10), the turn-modulation redesign's design note, as decided at this interview.
2. The Horner loop's trade, if the wide-beam condition is revisited: `uq` is bitwise the tree on both backends, -27 to
   -28% on the elliptic Float64 GPU kick and -19 to -20% near round, +1.1 to 1.3% on the all-series wide beam and +10.5%
   per host call in the series region (`q`: -27 / -28%, -1.1 / -8.3%, +1.5%, host within 1 ns). Keep the rule's verdict
   (recommended unless the elliptic kick's cost matters in production), or adopt `uq` or `q` in a small batch?
3. The reader's member rule on misaligned girders (RV4-9): read a misaligned line whose wrap is its only declared op as
   a declared instance (its bounds replacing X's on x, px and z, X kept on the rest), in a later batch?
4. Carried: the Perlmutter harness.

## 8. Ledger

- `docs/todo.md`: the plan of record (this session in step (10)'s place, step (10) next); "Moderate cancellations the
  rounding triage found" (the faces' offset on z no cause); "A misaligned curved element's frame change rounds beyond the
  exact bound" (the cause's guard, girders, bounds, the pitched curved px, RV4-8, RV4-9); "The near-origin series costs
  the elliptic Float64 GPU kick 40% by warp divergence" (accepted by the rule, one owner question); "Kernel rewrites
  proposed by the simplification batch's fourth session" (item (4) done); two rows opened: "A misaligned line's declared
  wrap silences X on all its coordinates" (RV4-9) and "Small observations of the faces' offset session" (seven items).
  No row closed: each row the session touched keeps open items.
- `docs/history/todo_ledger_archive.md`: CI run 531 (`f147fea3`).
- `docs/experiences.md`: "A cause that one member of a line declares can hide what no cause names", "A fix for
  divergent warps is paid by the warps that never diverged", and four small lessons.
- `docs/design/rounding_simplification.md`: the "as landed" line names this session.
- `docs/README.md`: this record; the evidence directory indexed wholesale (`465e4705`).
- `validation/lattice_magnet_fingerprint_digests.tsv`: the moved rows re-recorded with an addendum (section 2.3).
- `docs/HANDOFF.md`: the handoff of step (10), awaiting approval; the superseded one copied to
  `result/handoff/2026-12-13_faces_offset_horner.md`.

## 9. Not verified

- The full gate's result at the time of writing (section 6); CI's run of the push.
- The reviewer's census scans read the CPU arm (both arms at 400 particles on the set's rows, the lines and the
  candidates; F's frames are host-only and feed both backends alike); a curved girder's design frames against 512 bits.
- H's host cost was not reproduced by the reviewer (node 1 loaded by F's runs); the CPU kick's cost differences were
  within run-to-run spreads of 3 to 33 ns per particle per slice at 4 threads, so no host change was resolved.
- RV4-8's quantity (what the curved cause's best instances follow) not found; RV4-9's reader change not made (rows).
- The Perlmutter harness (carried).

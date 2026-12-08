# Plan step 7: thick magnets bend or straight at compile, the GPU timing survey, the SAD-style dipole fringe, and the owner's answers to plan step 6's questions (2026-12-07/08)

**Status (2026-12-08): done; the survey is recorded in section 5 and the full gate in section 6 (green).** Plan step 7
of the owner's decisions of 2026-12-04/05 ([record](owner_decisions_2026_12_05.md), decision 16; the
`../todo.md` row "Thick multipole magnets pay about 2 ns per particle-element for the untaken bend arm inside
the `nst` loop"), carried out under the handoff the owner approved on 2026-12-07 in one interview
(`../HANDOFF.md`, section 8), and beside it, sharing its review and gate, the work of the owner's answers to
plan step 6's fifteen question groups ([record](rounding_classes_2026_12_07.md), section 6). One answer
differed from the session's recommendation: the luminosity's type (section 1).

Probes, logs, unit reports, patches, the reviewers' leads and the survey's raw output are kept untracked
under `result/plan7_2026_12_07/` and `/tmp/claude-octopus-plan7/` (the owner's usefulness rule of
2026-09-15); every number below is quoted from a unit's report, a reviewer's leads or the survey's TSVs there.

## 1. The interview and CI run 517

The handoff's state was verified as recorded (`main` level with `origin/main` at `e3eb90d`, the tree clean,
the worktrees the main checkout and `paper-cpc`, no job); the one difference was CI run 517 (id 47826525819)
on `e3eb90d`, still running at 13:20 UTC; it completed green at 13:47:35 UTC (six shards and the accounting
job). The owner approved the handoff and answered every question in one interview (`../HANDOFF.md`,
section 8): plan step 6's fifteen groups; the SAD fringe spelled `bend_fringe_model = :exact | :sad`; the
survey a committed table and script with no timing pin, (a) with a structural tripwire; the setup of the
handoff's section 4; the push after the green gate; the answers' work beside plan step 7. The owner's own
answer on the luminosity (the session had recommended widening every luminosity to Float64): a solver's type
is defined when it is constructed, a solver whose type disagrees with the beams' is refused, the untyped form
takes the beams' type, and kicks, moments and the luminosity run in that one type, so Float32 beams give a
Float32 luminosity; a non-finite luminosity warns once by name.

## 2. The units

Seven units at effort high (SF at xhigh) in agent worktrees at `e3eb90d`, each running Julia through a
wrapper with a depot of its own (`result/plan7_2026_12_07/bin/jl-<unit>`), integrated in its own commit;
units SF, MA and RC edit `src/elements/lattice_magnets.jl`, so SF's worktree was moved onto the integrated
tree to adapt its rows before it landed. In the order integrated:

**Unit GH** (`6b7667c`), the owner's answers 4d, 14, 15. The `:lattice` Green's aspect warning prints once,
from rank 0, under MPI (each rank records the aspect, the collide's end agrees it by one `_mp_allmax!` taken
only for `:lattice` at P > 1; on `e3eb90d` 2 warnings at 2 ranks, 4 at 4). A run-artifact table,
`/pic_mesh_cells`: per window and collision label the solves, the solves the cross-turn Green cache decided,
the mean requested and effective cells and the min/mean/max ratio of effective to requested cell per axis,
recorded where each route settles a mesh (CPU and CUDA; the suite's fixture reads 1.25 on a first window,
1.15 to 1.35 held), `/beam_references` and the new table sharing one set of row-cursor functions
(`_ra_column_table_*`). The slice-interpolation harness's header names the early beam-beam relaxation and a
late slope (turns >= 100) sits beside the whole-run slope; plan step 6's 142 runs recomputed from their
per-turn files: the cache lowers the late slope by 15 to 27 % (the whole-run slope 12 to 24 %), a + b/N holds
with the same b and a 4 to 5 times lower (0.7 to 1.1e-6 per turn at grid 64), matched cells and node =
slice pair uncached hold (`validation/README.md`; the slice-interpolation note's sections 11 and 11.1).

**Unit AE** (`0948e87`), the owner's answers 10, 11, 12. Every certified dispersion route reports
`graph_error_aposteriori`, the Newton-Kantorovich radius at the graph's actual raw residual with its
evaluation and scaling rounding bounded (theory (D32), section 8.10); `PhysicalOptics` gains `h_error` ((D33),
the rounding of forming h included) and the a-posteriori graph, eta and h errors, formed through another
certified route by the triangle inequality where the primary's own radius fails; the coasting (D24) eta has
its error ((D34)); a value with no bounded error carries the seventeenth reason, `:error_not_bounded` (the
design note's addendum). The guarantee's values are unchanged bit for bit (1361 rows); at the suppressed point
the a-posteriori error of eta_x is 0 to 9.0e-15 m against the guarantee's 3.0e-10 m; over 3840 displaced
graphs of 40 stable maps (D32) covers the distance to the nearest invariant graph on its 2315 available rows
(worst 0.99999964); the D12 weak cavity's primary has no a-posteriori radius (theta 2.88) and its eta is in fact
2.5e-7 m off (sigma_min(J) = 1.1e-7), stated through Newton's graph at about 5e-7 m. The PTC finite-length
cavities take `RFCavitySpec(; voltage, e0, mc2, charge | reference)` and `CrabCavitySpec(; voltageX,
voltageY, ...)`, their strengths derived at compile by the thin ring cavity's functions (bitwise the strength
route in Float64), followed by a ramp through the recompile route (equal to the thin cavity's strength at
every program energy); a plain nonzero strength beside a ramp is refused by name with the voltage remedy.

**Unit RC** (`802e91b`), the owner's answers 7, 8, 9, 9b. A `CrossBackendRounding` class holds a bound per
precision (`ulp_bound`, `ulp_bound_float32`; `nothing` = unmeasured, a Float32 reader NOT JUDGED), each its own
measurement times four up to a power of two (the x4 rule kept); the regime table builds in either precision;
no coordinate declared bitwise parts in Float32; the Float32 bounds are the Float64 ones or smaller except a
field-free magnet's pole faces, 1.46e6 Float32 ulps (bound 8388608, no digit guaranteed). The point names
its RNG state (`_cross_backend_point_rng()`; a reader at another state NOT JUDGED); the judged particle counts
are one table by reader name and the gate's run line reads `OCTOPUS_CONTRACT_N=gate`;
`validation/lattice_cells.jl` judges its CUDA leg at 1024 particles. The half crossing angle is measured to
0.05 rad (a second range above 0.03 rad, 65536 from 9863.25 at 0.05, 8179 at SuperKEKB's 41.5 mrad); a nearly
round strong beam has its own regime (edge 0.01 on the kernel's roundness at every collision point). The
first judged lattice cell broke the line rule (the DBA cell at 2 turns, px 149 ulps against the largest
member's 128); RC replaced it by the sum of the members' bounds, which the review then showed is not a bound
either (section 3).

**Unit SV** (`8c1b8b5`), plan step 7 (b), the driver. `profiling/gpu_element_survey.jl` derives every
registered kind from the registry and measures it or excludes it with a reason read from the metadata
(`:thin_strong_beam`, a stored kernel measured through its owner's one-slice row; `:phase_space_reset`, the
survey's own per-turn restore), under a coverage tripwire in the script (red when a kind is dropped); option
rows (non-default tracking methods, the BBSCL case L elements at nst 1 order 2 and nst 4 order 4, the bend
with and without its fringe and with drift_kick, the soft quadrupole fringe, the one-slice strong beam, a flat
12.5 mrad crossing strong beam, radiation with excitation, the SAD fringe); each arm a phase-space reset then
K = 16 copies, timed per turn through `execute!` on CUDA, per element (X - B)/(K N) with B the reset alone and
a 16-drift arm beside every row; a coordinate digest; registers, spills, static SASS, FP64-class and MUFU
counts from a PTX dump through CUDA.jl's ptxas and nvdisasm; the gate's CUDA arm runs every row at N = 4096,
K = 1 (about 160 s). Observations at N = 65536: `patch` is the one kernel that spills (255 registers); an
identity `Linear6D` costs 1.76 ns per particle-element against the drift's 0.34; a 1 GeV electron accelerating
cavity tracked a 275 GeV proton beam without a word (an owner question, section 7).

**Unit SS** (`2b71dc4`), the owner's answers 1 to 4. Re-measured on `e3eb90d`: no typed solver was refused
anywhere, and Float32 beams under PIC and Gaussian-PIC solvers of either type returned a Float64 luminosity.
Every solver records where its type came from (`type_source`, `:chosen` or `:derived`);
`_resolve_solver_type` refuses a typed solver of another type than the beams' by name with two working
remedies and rebuilds an untyped one in the beams' type, on every route (the task before its guard,
admission, policy and every collective; its preflight; `configuration_report(task, beam1, beam2)`; every
public `collide!` method, CPU and CUDA, under two tripwires over `methods(collide!)`); kicks, moments and the
luminosity run in that type (the seven sites that made the luminosity Float64 now use the working type); a
non-finite evaluated luminosity warns once per task and collision, by name, on rank 0; the solver's
configuration, report and collision receipt carry `numeric_type`, a TOML snapshot writes an untyped solver with
`numeric_type = "derived"`; the PIC backend contract records `beam_precision`. Measured: the soft-Gaussian
Float32 CPU/CUDA gap 1.93e-7 of a plane's largest value (it was within one ulp under Float64 moments), pinned
at 1e-6; F-29's extreme fixture overflows Float32 coordinates without a `min_sigma` floor (it stayed finite
only through the old widening). Supersedes plan step 5b's answer 3 in part and plan step 6's decision R2-1.

**Unit SF** (`d158afd`), plan step 7 (c). `bend_fringe_model = :exact | :sad` on every kind that declares
`bend_fringe` (refused by name otherwise; inert when `bend_fringe = false`, a once-warning where it cannot
act; under `:sad` a face with `fint * hgap != 0` refused, SAD's hard edge having no FINT/HGAP term), selected at
compile by a `FRINGE` bit from one table under a tripwire against the bits the face code reads; the face map
`_fringe_dipole_sad` is SAD's as BBSCL's `mbcore_KO` applies it. Theory: section 6.3.3 of
`../theory/lattice_hamiltonian_and_conventions.md`: the exact flow of one generator, so exactly symplectic;
against PTC's exact map it drops py from the entrance angle and adds a b b1^2 y^4 term, differing at fourth
order in x, y, py and fifth in z, exact in delta. `validation/sad_fringe_bbscl_comparison.jl` against BBSCL's
own translation units (a host harness run once with nvcc, its 288 rows stored): each face 1.0 ulp (bound 4),
the whole bend without faces 5 (32), with faces 507 (2048, Octopus's own angled-face composition, the same
under `:exact`), BBSCL against a 256-bit evaluation of the map 38.7 (256), symplecticity 1.7e-18 per face; the
order scan's slopes 4.00 and 5.00. Its class rows equal their `:exact` twins in both precisions. GPU cost per
bend: the two faces 1.920 ns under `:exact`, 0.451 under `:sad`. `:exact` magnets bitwise unchanged.

**Unit MA** (`ab1ae6f`), plan step 7 (a). `LatticeMagnet` gained a ninth type parameter, `BEND = !(b0 ==
0)`, set at compile, and `_body_step` a method per value, so a straight magnet compiles without
`_lattice_bend` (a quadrupole's typed IR 1503 to 223 statements), under a structural tripwire over the
registry's kinds (red with `e3eb90d`'s runtime branch injected back). The first form kept the CPU bitwise and
moved 47 of 132 CUDA fingerprint arrays by up to 46.5 ulps of scale: the untaken branch had been a block
boundary keeping the drift's `x + px/ps0 L` as two roundings on the device, and without it the device fused
them. `_mul_rn` spells that rounding (a plain product on the host, `llvm.nvvm.mul.rn` on the device through
`CUDA.@device_override` in `src/track/phase6d_track.jl`) in the straight body drift only. Three arrays still
moved; the review found more (section 3).

A CPU checkpoint of the ten suite files the first five units shared (`2b71dc4`, CUDA hidden: 477 testset
units each once, green, 27.3 min) preceded the review.

## 3. The independent review, its fix units and the neighbour audit

Two reviewers at xhigh, read-only, each in a worktree moved to the integrated tree (`ab1ae6f`), from the code
against the owner's decisions: R1 on MA, SF and RC; R2 on SS, GH, AE and SV (leads
`result/plan7_2026_12_07/units/R1_leads.md`, `R2_leads.md`).

**R1** found two defects. R1-6: (a) was not bitwise on CUDA beyond the three arrays MA had named:
straight-frame bodies with a dipole inside the nst loop at order 4 moved z by 45 to 61 ulps of scale, an open
set (the device contracts across the whole kernel). R1-1: the line-sum rule was not a bound: a thin
quadrupole (k1l = 100, k1sl = 0.1) then a 0.01 m drift derived 24 and measured x 512 ulps, so the element
contract failed correct kernels (a large intermediate scale mapped onto a small output; the old max rule
failed it too). Nits R1-2 to R1-5 (stale "bitwise" texts, Float64-only tripwire device rows, a near-round
Float32 bound below the elliptic one, an effectiveness pin on `bend_fringe_model` that could not fail). R1
also re-derived SF's map term by term against BBSCL and the order slopes on its own BigFloat scan.

**R2** found no defect in SS, GH, AE or SV: every one of the 22 `collide!` methods applies the type rule; at 2
ranks every rank refuses a mistyped solver without a hang and the overflow warning prints once from rank 0
for all four solvers; `/pic_mesh_cells` is written from the rebuilt solver on CPU and CUDA alike; on its own
witness near a synchro-betatron resonance the new dispersion bounds covered every row (worst 0.21) and the 10
unbounded rows read `:error_not_bounded`. Gaps: R2-1 (a mixed Float32/Float64 pair runs in the promoted type,
and its refusal text was wrong), R2-2 (the PTC voltage route follows a ramp only by recompiling the line, 117
against 76 ms/turn measured once, and a thin voltage-only cavity in the same line is refused there), R2-3 (no
check compares a cavity's declared reference with the beam's, species included), R2-4 (the CPU spectral solver
still solves in a Float64 workspace on Float32 beams); nits R2-5 to R2-8.

Fix units, each on the integrated tree, under decisions the coordinator wrote into their briefs:

- **FXA** (`e8f386a`, R1-2, R1-3, R1-6): a magnet with a dipole runs `e3eb90d`'s body step verbatim, the
  runtime `b0 == 0` test included, so its device kernel is the recorded one by construction, and
  `_lattice_bend` is `e3eb90d`'s again; only a magnet with no dipole takes the branch-free path with the drift
  spelled by `_mul_rn`. The fingerprint harness is committed (`validation/lattice_magnet_fingerprint.jl`, the
  stored `e3eb90d` digests): 344 of 344 arrays bitwise against `e3eb90d` on CPU and CUDA, Float64 and Float32
  (R1-6's cases, the misaligned sbend, the fused 20-element line, the knob b0 sweep, SF's `:exact` bends, seven
  untouched controls). One residual, recorded, not fixed (section 7): the 81-element case L kernel moves on
  CUDA (R1 measured it per particle against `e3eb90d`, 1,048,576 particles: 12.2 ulps of scale after one turn,
  2.2e-15 relative; 70 after 20 turns at nst 1, 1.3e-14; 97.5 at nst 4 order 4, 1.7e-14; about 98 % of the
  particles differ after 20 turns); with `e3eb90d`'s runtime branch restored in every body step it equals
  `e3eb90d` in every digit, so it is the device's contraction of the straight path in that kernel. The tripwire's
  device rows run in both precisions.
- **FXB** (`d2b453a`, R1-1, R1-4, R1-5): a composed line judged only where a row of the regime table measures
  it (matched by compiled values, ignoring task-bound state); the six lattice cells, the misaligned line, the
  `cuda.jl` sub-lines and two-beam line and the backend script's composed line measured as rows, so every
  reader judged on `ab1ae6f` is judged again; the near-round Float32 bound 64; the `bend_fringe_model` pin
  measured against a gap-withdrawn baseline.
- **FXC** (`cf759f0`, R2-1, R2-5, R2-7, R2-8): the mixed-pair refusal names both beams' types; the overflow
  called non-finite (CPU Inf, CUDA PIC NaN); a mesh every rank settles (`:node`, `:source_slice`) counted once
  in `/pic_mesh_cells` (96, 144, 192 solves at P = 2, 3, 4 against the undivided 48 before); an untyped solver
  reads `(type = :unresolved, source = :derived)` until it meets beams.

**The neighbour audit** (the same reviewers, a second pass on `e8f386a`; `R1_leads2.md`, `R2_leads2.md`)
closed every lead on its own probes (R1: an independent fingerprint, 76 of 76 arrays bitwise; R2: the mesh
counts equal at 1, 2 and 4 ranks on `:slice_pair`, `:node` and `:source_slice`, 52 neighbour testsets green)
and found: R1-7 (the one-rounding-member exemption fails as R1-1 did: two opposite thin quadrupoles judged at
16, measured 512 to 768), R1-8 (pre-existing: a translated magnet took its inner class with no limit on the
offset, a sextupole at 1 cm reading 128 against 64, and a misaligned row's key also stood for other offsets),
R2-9b, R2-10, R2-11. Two more fix units:

- **FXD** (`64bc50e`): the `:source_slice` count pinned at P > 1; differing solver types named in the refusal;
  a resolved solver written to the TOML snapshot typed in its own type (a bit-equal read-back).
- **FXE** (`e4459e8`): a line of more than one member that is not all bitwise or untouched judged only through
  a measured row; every misalignment frame carrying an offset (pitch and roll included, the pivot shift
  counted) reads it against `_ROUNDING_EDGE_TRANSLATION = 1e-4` m and, above it to 1e-2 m, a second measured
  range bounded by 1024 in both precisions (so practical misalignments, a 1 m sextupole pitched 10 mrad
  included, are judged), NOT JUDGED beyond; lines keyed with their frames.

A third, short pass on `e4459e8` checked FXD and FXE (section 6 names its outcome).

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The cut into seven units, and integration in arrival order; SF's worktree moved onto the integrated tree to
  adapt its class rows to RC's per-precision mechanism before it landed.
- (a)'s bitwise criterion held, not relaxed: the first device result that moved was restored by spelling the
  base's rounding (`_mul_rn`), and when the moved set proved open, bends were returned to the base's body
  step verbatim. The one residual (case L's 81-element kernel, section 3) is accepted for this push and put to
  the owner (section 7, question 1), with the push authorized at the interview; reverting it is keeping the
  runtime test for straight magnets too, which gives the speed-up back.
- RC's line-sum rule (a measured violation) taken, then replaced after R1-1 and R1-7 by measured rows: a line
  of several members that is not all bitwise is judged only where it was measured, and every reader that was
  judged before stays judged through a row of its own.
- The translation edge given a second measured range to 1 cm rather than leaving practical misalignments NOT
  JUDGED beyond 100 um.
- SV's open questions: the gate smoke runs every survey row (about 160 s), and the recorded survey alternates
  the trees base, merged, base, merged (two passes each).
- SS's choices kept: a given value an untyped solver's conversion would make Inf or zero refused at compile;
  the overflow warned once per task and collision.
- Frozen design notes amended by dated addenda, never rewritten (section 8); the run-artifact addendum, written
  in this batch, was corrected before the push when FXC changed the mesh counts.

## 5. The survey

`profiling/gpu_element_survey.jl` (unit SV), run 2026-12-08 01:46 to 03:40 UTC on this host (an NVIDIA RTX 4500
Ada, sm_89, Julia 1.12.4) by `result/plan7_2026_12_07/survey/run_survey.sh`: one copy of the driver (the
merged tree's) including Octopus from each tree's `src/`, the base a `git archive` of `e3eb90d` and the merged
tree `4eb95a9` (clean), alternated base, merged, base, merged; every process pinned to the GPU's NUMA node
(`numactl --cpunodebind=0 --membind=0`) under the GPU lock, no other GPU process in any pass; N = 1,048,576,
K = 16 copies per line, 10 turns after 2 of warm-up, 5 repeats, the per-element cost (X - B)/(K N) with B the
phase-space reset alone. Another user's 30-core CPU job ran through pass 1 (load 33 to 36); pass 2 ran at load
3 to 5. The two passes of a tree agree within a few per cent on every kernel-bound row. Every row's CUDA
coordinate digest is equal on both trees and in both passes (the survey's lines of 16 copies; the case L
kernel's residual of section 3 is an 81-element line), and a CPU pass of every row (N = 512, K = 16) gave equal
digests on both trees for all 49 shared rows. Instruction counts are the fused kernel's static SASS (ptxas
-v, nvdisasm), FP64 the DFMA, DMUL, DADD, DSETP, DMNMX and MUFU class. The TSVs, logs and kernel dumps:
`result/plan7_2026_12_07/survey/` (untracked). No timing or instruction count is pinned in the suite (the
owner, 2026-12-07); the driver's gate smoke keeps every row running.

| row | kind | base ns/pe (p1, p2) | merged ns/pe (p1, p2) | merged/base (p2) | regs base -> merged | SASS base -> merged | FP64 base -> merged | digest |
|---|---|---|---|---|---|---|---|---|
| aperture | aperture | 0.131, 0.128 | 0.128, 0.128 | 0.99 | 66 -> 66 | 3968 -> 3968 | 929 -> 929 | equal |
| chromaticity_kick | chromaticity_kick | 0.736, 0.742 | 0.740, 0.746 | 1.00 | 178 -> 178 | 9296 -> 9296 | 3514 -> 3514 | equal |
| corrector | corrector | 0.678, 0.686 | 0.679, 0.686 | 1.00 | 80 -> 80 | 13104 -> 13104 | 5091 -> 5091 | equal |
| crab_cavity | crab_cavity | 0.938, 0.944 | 0.950, 0.975 | 1.03 | 100 -> 100 | 18496 -> 18496 | 7619 -> 7619 | equal |
| crab_dispersion | crab_dispersion | 0.031, 0.043 | 0.032, 0.040 | 0.94 | 52 -> 52 | 1056 -> 1056 | 128 -> 128 | equal |
| drift | drift | 0.177, 0.188 | 0.178, 0.192 | 1.02 | 120 -> 66 | 41888 -> 3512 | 17206 -> 832 | equal |
| gaussian_strong_beam | gaussian_strong_beam | 3.748, 4.088 | 3.745, 4.021 | 0.98 | 166 -> 166 | 11696 -> 11696 | 5119 -> 5119 | equal |
| hkicker | hkicker | 0.018, 0.015 | 0.019, 0.014 | 0.90 | 52 -> 52 | 864 -> 864 | 65 -> 65 | equal |
| kicker | kicker | 0.018, 0.014 | 0.018, 0.014 | 1.05 | 52 -> 52 | 864 -> 864 | 65 -> 65 | equal |
| line | line | 2.766, 2.762 | 0.811, 0.811 | 0.29 | 206 -> 117 | 6632 -> 2400 | 1828 -> 156 | equal |
| linear6d | linear6d | 0.820, 0.819 | 0.825, 0.825 | 1.01 | 56 -> 56 | 3552 -> 3552 | 576 -> 576 | equal |
| linear6d variant 1 | linear6d | 2.307, 2.307 | 2.315, 2.300 | 1.00 | 92 -> 92 | 2480 -> 2480 | 18 -> 18 | equal |
| lorentz_boost | lorentz_boost | 0.273, 0.276 | 0.273, 0.278 | 1.01 | 248 -> 248 | 4424 -> 4424 | 1425 -> 1425 | equal |
| lumped_radiation | lumped_radiation | 0.323, 0.316 | 0.321, 0.326 | 1.03 | 220 -> 220 | 68120 -> 68120 | 10303 -> 10303 | equal |
| lumped_radiation Damping6DMap | lumped_radiation | 0.349, 0.354 | 0.348, 0.350 | 0.99 | 94 -> 94 | 5600 -> 5600 | 1928 -> 1928 | equal |
| lumped_radiation Diffusion6DMap | lumped_radiation | 0.023, 0.020 | 0.023, 0.019 | 0.91 | 230 -> 230 | 65504 -> 65504 | 8313 -> 8313 | equal |
| marker | marker | -0.000, -0.004 | -0.000, -0.005 | 1.27 | 36 -> 36 | 600 -> 600 | 0 -> 0 | equal |
| momentum_dispersion | momentum_dispersion | 0.032, 0.028 | 0.032, 0.030 | 1.09 | 52 -> 52 | 1056 -> 1056 | 128 -> 128 | equal |
| multipole | multipole | 2.449, 2.442 | 0.484, 0.493 | 0.20 | 166 -> 86 | 70720 -> 6888 | 29017 -> 2208 | equal |
| octupole | octupole | 2.533, 2.528 | 0.572, 0.570 | 0.23 | 170 -> 98 | 71936 -> 7888 | 29465 -> 2656 | equal |
| patch | patch | 0.830, 0.830 | 0.837, 0.828 | 1.00 | 255 -> 255 | 5312 -> 5312 | 1782 -> 1782 | equal |
| quadrupole | quadrupole | 2.400, 2.396 | 0.427, 0.433 | 0.18 | 164 -> 80 | 70248 -> 6536 | 28825 -> 2016 | equal |
| rev_lorentz_boost | rev_lorentz_boost | 0.204, 0.200 | 0.201, 0.207 | 1.04 | 252 -> 252 | 3336 -> 3336 | 1040 -> 1040 | equal |
| rf_cavity | rf_cavity | 0.849, 0.824 | 0.856, 0.824 | 1.00 | 92 -> 92 | 17688 -> 17688 | 6547 -> 6547 | equal |
| sbend | sbend | 4.806, 4.807 | 4.810, 4.803 | 1.00 | 172 -> 172 | 139824 -> 139824 | 58429 -> 58429 | equal |
| sextupole | sextupole | 2.440, 2.439 | 0.469, 0.476 | 0.20 | 166 -> 86 | 70720 -> 6888 | 29017 -> 2208 | equal |
| solenoid | solenoid | 0.455, 0.461 | 0.466, 0.461 | 1.00 | 208 -> 208 | 6664 -> 6664 | 2434 -> 2434 | equal |
| thin_accelerating_cavity | thin_accelerating_cavity | 0.696, 0.689 | 0.693, 0.686 | 1.00 | 212 -> 212 | 10288 -> 10288 | 3056 -> 3056 | equal |
| thin_crab_cavity | thin_crab_cavity | 0.450, 0.459 | 0.450, 0.457 | 1.00 | 174 -> 174 | 4160 -> 4160 | 1009 -> 1009 | equal |
| thin_dipole | thin_dipole | 0.035, 0.033 | 0.035, 0.031 | 0.93 | 56 -> 56 | 1056 -> 1056 | 129 -> 129 | equal |
| thin_multipole | thin_multipole | 0.082, 0.088 | 0.082, 0.084 | 0.95 | 128 -> 128 | 1496 -> 1496 | 329 -> 329 | equal |
| thin_quadrupole | thin_quadrupole | 0.057, 0.063 | 0.058, 0.056 | 0.90 | 96 -> 96 | 1280 -> 1280 | 227 -> 227 | equal |
| thin_rf_cavity | thin_rf_cavity | 0.844, 0.838 | 0.850, 0.846 | 1.01 | 222 -> 222 | 13304 -> 13304 | 4417 -> 4417 | equal |
| thin_sextupole | thin_sextupole | 0.080, 0.082 | 0.080, 0.084 | 1.03 | 128 -> 128 | 1496 -> 1496 | 329 -> 329 | equal |
| vkicker | vkicker | 0.018, 0.014 | 0.019, 0.014 | 1.00 | 52 -> 52 | 864 -> 864 | 65 -> 65 | equal |
| xy_coupling | xy_coupling | 0.123, 0.129 | 0.123, 0.128 | 0.99 | 72 -> 72 | 2440 -> 2440 | 706 -> 706 | equal |
| caseL drift 2 m | drift | 0.175, 0.179 | 0.178, 0.183 | 1.02 | 120 -> 66 | 41888 -> 3512 | 17206 -> 832 | equal |
| caseL quad nst1 o2 | quadrupole | 2.397, 2.398 | 0.443, 0.450 | 0.19 | 164 -> 80 | 70248 -> 6536 | 28825 -> 2016 | equal |
| caseL quad nst4 o4 | quadrupole | 7.066, 7.062 | 3.078, 3.067 | 0.43 | 202 -> 92 | 137256 -> 10192 | 57372 -> 3984 | equal |
| caseL sext nst1 o2 | sextupole | 2.442, 2.437 | 0.469, 0.476 | 0.20 | 166 -> 86 | 70720 -> 6888 | 29017 -> 2208 | equal |
| caseL sext nst4 o4 | sextupole | 7.587, 7.587 | 3.603, 3.592 | 0.47 | 206 -> 94 | 137872 -> 10928 | 57948 -> 4560 | equal |
| caseL bend fringe | sbend | 4.776, 4.775 | 4.778, 4.776 | 1.00 | 172 -> 172 | 139824 -> 139824 | 58429 -> 58429 | equal |
| caseL bend no fringe | sbend | 2.853, 2.853 | 2.857, 2.854 | 1.00 | 124 -> 124 | 54864 -> 54864 | 21936 -> 21936 | equal |
| caseL bend nst4 o4 | sbend | 4.777, 4.774 | 4.782, 4.775 | 1.00 | 172 -> 172 | 139824 -> 139824 | 58429 -> 58429 | equal |
| caseL bend drift_kick nst4 | sbend | 6.159, 6.154 | 5.735, 5.730 | 0.93 | 172 -> 174 | 167072 -> 110312 | 68370 -> 44525 | equal |
| caseL bend sad fringe | sbend | (new) | 3.305, 3.304 | | -> 174 | -> 121880 | -> 49662 | new |
| caseL quad soft fringe | quadrupole | 5.707, 5.702 | 3.751, 3.748 | 0.66 | 162 -> 100 | 95480 -> 31568 | 40564 -> 13651 | equal |
| gaussian_strong_beam flat crossing | gaussian_strong_beam | 27.568, 27.683 | 27.542, 27.682 | 1.00 | 166 -> 166 | 11696 -> 11696 | 5119 -> 5119 | equal |
| lumped_radiation excitation | lumped_radiation | 2.224, 2.216 | 2.245, 2.252 | 1.02 | 220 -> 220 | 68120 -> 68120 | 10303 -> 10303 | equal |
| gaussian_strong_beam ns=1 | gaussian_strong_beam | 1.323, 1.463 | 1.322, 1.435 | 0.98 | 166 -> 166 | 11696 -> 11696 | 5119 -> 5119 | equal |

Reading it: every straight lattice magnet drops to a fifth of its cost (quadrupole 2.396 to 0.433 ns per
particle-element, sextupole 2.439 to 0.476, octupole 2.528 to 0.570, multipole 2.442 to 0.493; the `:line` cell
of quadrupoles 2.762 to 0.811; at nst 4 order 4 a quadrupole 7.06 to 3.07; the soft-edge quadrupole fringe 5.70
to 3.75), its kernel from about 70,000 static SASS instructions to about 6,500 and its registers from 164 to
80; a drift-kick bend (its dipole in the kick, b0 = 0 in the map) 6.15 to 5.73; bends with b0 in the map are
unchanged by construction (4.81, the same kernel); the exact drift's kernel shrinks twelvefold (41,888 to 3,512)
while its time does not move (0.18 ns: it was never instruction-bound); every other kind within the run's
spread with identical instruction counts. The SAD fringe's bend costs 3.30 ns against 4.78 with PTC's exact
faces. Beyond plan step 7: the patch is the one kernel that spills (255 registers, 1628 bytes of spill stores
and 2092 of loads, both trees); an identity `linear6d` costs 0.82 ns and its variant 2.31; the flat-crossing strong beam 27.6 ns.

## 6. The gate

The full gate in its parallel form, CUDA active (`julia --project=. --threads=4 -e 'using Pkg;
Pkg.test(julia_args=["--threads=4"])'`), on `245e0f0` (tree `85b2d6b`, clean: the code of `4eb95a9` with this
record before its gate section), this host (an NVIDIA RTX 4500 Ada, no other GPU job, no agent running, load
1.9 at the start), 2026-12-08 03:41:21 to 04:10:00 UTC: 28 suite files as workers, at most 8 at a time, every
worker `ok`; 770 testset units each once, no exactly-once violation; 174,354 passes, 0 failed, 0 errored, 1
broken (`lattice_machine.jl`'s standing mark, the ForwardDiff branch this environment does not carry); the CUDA
validation arm's scripts 259/259 (21.5 min, the survey driver's smoke among them) and the MPI seam (`mpi.jl`,
4003 passes) ran; "The run left every package image this process mapped in place" green; wall 27.1 min; exit
0, "Testing Octopus tests passed". Log: `result/plan7_2026_12_07/gates/full_gate_245e0f0.log`. The checkpoints
before it: the units' and fix units' own runs (their reports), the CPU checkpoint of ten shared files on
`2b71dc4` (section 2), the CPU fast lane on `e8f386a` (768 units, green, 17.2 min), the reviewers' third pass
(R1-7, R1-8, R2-9b, R2-10, R2-11 closed on their probes; R1-9 found and fixed in `4eb95a9`, red 0 of 3 and green
3 of 3, the point testset 195/195; R2-13 a todo item). The markdown-only commit carrying this section, the
ledger's closure line and the next handoff passes the fast lane on its own tree before the push.

## 7. Questions for the owner (the next handoff asks them)

Grouped; each with its measurement in the unit's report or the leads named.

Plan step 7 (a):
1. **The case L residual** (FXA, R1's third pass): CPU bitwise on every case and CUDA bitwise on 344 of 344
   fingerprinted arrays, but the 81-element case L kernel moves on CUDA, per particle against `e3eb90d` 12.2
   ulps of scale after one turn (2.2e-15 relative), 70 after 20 turns at nst 1 (1.3e-14), 97.5 at nst 4 order 4
   (1.7e-14), about 98 % of the particles differing; with the runtime branch restored in every body step it
   equals `e3eb90d`. Accept (pushed so), or keep the runtime test for straight magnets too (the speed-up given
   back)?

Strong-strong precision (SS, R2):
2. A mixed Float32/Float64 beam pair runs in the promoted type under an untyped or a typed Float64 solver;
   refuse a mixed pair by name? (SS Q1, R2-1)
3. The CPU spectral collide solves its field in a Float64 workspace on Float32 beams (and the CUDA spectral
   `field_precision = :single` on Float64 beams in Float32): does the one-type rule extend to internal field
   solves? (SS Q2, R2-4)
4. Smaller: a given value an untyped solver's conversion would make Inf or zero is refused at compile (taken)
   rather than converted and warned; the overflow warned once per task and collision (taken) rather than once
   per process; two lines' solvers compared after resolution, so an untyped and a typed solver of the beams'
   type with equal options pair (R2-10); two untyped soft-Gaussian solvers differing only in a flag refused
   under identical labels (R2-13, a message).

The Green cache and the harness (GH):
5. `/pic_mesh_cells` is one row per collision, not per beam or direction: a per-direction split for strongly
   asymmetric beams? (GH Q1)
6. The late-slope fits leave a = 0.7 to 1.1e-6 per turn at grid 64 (3.5 to 5 sigma): residual relaxation past
   turn 100 or a floor; a later window (turns >= 300) on longer runs? (GH Q3)

Dispersion (AE):
7. The coasting (D24) eta's error sits in the a-posteriori fields and `eta_error` stays `:coasting_structure`;
   or the guarantee field? The primary's physical a-posteriori error formed through another certified route
   when its own fails: accept? The old guarantees' representation rounding (values would move)? The (D32)/(D34)
   SVD margin (LAPACK backward error p(8) <= 27, assumed): measure against a higher-precision SVD? (AE Q4-Q7)

PTC cavities (AE, R2):
8. The crab cavity's voltage keys `voltageX`/`voltageY`; an exact-zero PTC strength beside a ramp exempt while
   the thin ring cavity refuses zero (align which way?); the ramp's prepared route extended to the PTC kinds
   (today the voltage route recompiles the line per step, 117 against 76 ms/turn measured once, and a thin
   voltage-only cavity in the same line is refused there). (AE Q1-Q3, R2-2)
9. A cavity whose declared reference (species or energy) differs from the executing beam's is accepted without
   a word (a 1 GeV electron accelerating cavity on a 275 GeV proton beam): refuse by name? Widened todo row
   (plan step 10). (SV, R2-3)

The SAD fringe (SF):
10. `:sad` with FINT/HGAP: carry SAD's soft edge F_B = 12 FINT HGAP (its cubic equals PTC's) instead of the
    refusal? Keep SAD's y^4 factor (its origin not derived here)? A per-key baseline in the effectiveness
    contract? (SF Q1-Q3)

Rounding classes (RC, R1):
11. The line rule as now decided by measurement: a line of several members that is not all bitwise is judged
    only where a table row measures it; accept? (RC Q0, R1-1, R1-7)
12. Float32 pole faces on a field-free magnet: 1.46e6 Float32 ulps of scale (bound 8388608, no digit): accept,
    a Float32 face edge, or the kernel-rewrite row (with SF's 507-ulp angled-face composition)? (RC Q4)
13. Smaller: the RNG-state rule applies to every line, drawing or not (narrow to drawing kernels by a
    trait?); the element contract's default beam stays Float64 (build it in the line's type?); the near-round
    guard's reach read from the point's beam (a reach edge of its own?). (RC Q1-Q3)

The survey (SV):
14. Several registry examples sit at test strengths, not machine values (a strong beam of 1 mm round, a crab
    cavity growing rms_x to 30 mm over 16 copies): should registry examples be physically sensible at a typical
    beam? (SV Q2)

## 8. Amendments to frozen design notes

Dated addenda, beside the text they amend: `../design/twiss_dispersion_analysis.md` ("Types and
availability": the seventeenth reason, `error_not_bounded`); `../design/run_artifact.md` ("Artifact schema":
`/pic_mesh_cells`, and the luminosity in the solver's one type); `../design/machine_description.md` (D6: a
solver table's `numeric_type = "derived"`).

## 9. Ledger

- `docs/todo.md`: closed into the archive: the row "Thick multipole magnets pay about 2 ns per
  particle-element for the untaken bend arm inside the `nst` loop" and the row "Plan step 6's questions for the
  owner"; opened: "Plan step 7's questions for the owner" (section 7) and "`_lattice_bend`'s direct form aborts a
  CPU run on an unphysical particle" (unit MA's side finding, pre-existing) and "The GPU element survey's
  leads beyond plan step 7" (section 5); the kernel-rewrite row gains SF's
  and RC's face measurements; the beam-versus-cavity reference row (plan step 10) gains the species (unit SV,
  R2-3); the plan of record's step (7) done; the latest-closure line.
- `docs/history/todo_ledger_archive.md`: a dated section with the two closed rows as they stood, and CI run 517
  (green).
- `docs/README.md`: the index entry for this record. `docs/experiences.md`: six lessons ("Removing an untaken
  branch is not arithmetic-neutral on the device"; "A bound in ulps of the output's scale does not compose over
  a line"; "A table built lazily inherits the scope of its first caller"; "An edge converted to another
  precision can leave its range"; "A default that widens hides the range of the fixtures built under it"; "A
  recorded count must not depend on how many ranks ran").
- Three dated addenda to frozen design notes (section 8).
- `docs/HANDOFF.md`: the plan step 8 handoff follows with the gate's record (the consumed plan step 7 handoff
  copied to `result/handoff/`).

## 10. Not verified

- The haswell (AVX2) CPU arm of any check; CI's runner class is the only other CPU class that runs the suite.
- The fingerprint harness compares two trees, so no gate executes it; it ran by hand in FXA and in R1's third
  pass (an independent fingerprint, 76 of 76).
- The case L residual beyond 20 turns, and on any lattice larger than case L's 81 elements.
- The PTC cavities' prepared ramp route (not built; an owner question); the SAD fringe's BBSCL host harness was
  not rebuilt by a reviewer (R1 checked the map term by term and the order slopes on its own scan).
- `/pic_mesh_cells` at P = 3 (the default shard rule refuses it); MPI with CUDA.
- The (D32)/(D34) SVD margin (assumed, an owner question); the census's scripts family (the ESR/HSR sources).

## Addendum (2026-12-08, plan step 8)

Two corrections, beside the text they correct ([plan step 8's record](gpu_segments_2026_12_08.md), section 8):

- Section 7, question 4, said two lines' solvers were "compared after resolution, so an untyped and a typed
  solver of the beams' type with equal options pair (R2-10)", as a choice already taken. It was not: R2-10's fix
  (`64bc50e`) changed only the refusal's message, and the code compared the solvers before resolution, refusing
  that pair as two types. The owner kept the rule "as taken" at plan step 8's interview; plan step 8 implemented
  it as approved (`5108572`, `_resolved_collision_solver`).
- The introduction names `/tmp/claude-octopus-plan7/` as provenance. That directory was deleted on 2026-12-08 at
  the owner's word; the unit reports, the reviewers' leads, the patches, the survey's tables and the gate logs
  survive in `result/plan7_2026_12_07/`.

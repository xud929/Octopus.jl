# Plan step 9b: the design-signal batch, and CI run 522's hang (2026-12-09/10)

The session that carried out plan step 9b under the handoff the owner approved on 2026-12-09
([`../HANDOFF.md`](../HANDOFF.md) as it stood at `f08cdd4`, section 8): the rounding triage's two design signals
rewritten from small quantities (the weak bend's z, the drift-kick body), and, found at the session's start, the
fix of CI run 522's hang. Evidence: [`design_signals_2026_12_10_evidence/`](design_signals_2026_12_10_evidence/).

## 1. The interview and CI run 522

The state of the handoff's section 1 verified with no difference (`main` level with `origin/main` at `76e8c4a`,
the tree clean, the worktrees the main checkout and `paper-cpc`, no job of the session's; the owner's GPU job
running). The owner's answers in one interview of one dialog (the handoff's section 8): plan step 9b's scope and
setup as written; the GPU quiet for the fingerprints and the gate; the push on a green gate without asking again;
every recommendation for plan step 9 (c)'s nineteen questions (the questions' row closed into the archive, the
five answered code changes one new row). Committed as `f08cdd4`, with CI run 522.

**CI run 522** (id 48464130550, `76e8c4a`, 2026-12-10 03:24:35 to 05:35:23 UTC): **red**. Shard 1's `mpi.jl` went
silent inside "The multi-process seam runs under an MPI launcher" and the parallel driver stopped it after 126.8 min
(the 120 min idle limit plus the 6.8 min it had run), its six later testsets unrun; shards 2 to 6 green; the join
red with those seven violations; no core. The job log and the artifacts need a token; the check-run annotations
do not. On the runner `mpi.jl` had taken 37.2 min (run 520) and 46.5 min (run 521). Section 2.3 is its diagnosis and
fix; the handoff's plan did not foresee it, and a red `main` is not left for the next session.

## 2. The work

Four units in worktrees with depots of their own (Claude Opus 5.5 at high effort), integrated by cherry-pick onto
`main` in the order they finished: DK `c36f783`, WB `c9d57f8` (two conflicts, both additive: the regime rows in
`src/contracts/Contracts.jl` and the theory note's Section 8 items, both sides kept), FXCI `ad08387`, FXR `f2d68ff`, then the CUDA arm's bound `f362710` (section 6) and the second fix round, FXCI `2618b58` and FXR `f7c9fbb`.
The third unit the handoff allowed (the moderate cancellations, "only if the first two land early") was not
started: the two rewrites took 1.7 and 2.5 hours and the CI fix took its place; the row stays open.

### 2.1 Unit DK: the drift-kick body

`c36f783`, the owner's answer (6) of 2026-12-08. Under `bend_model = :drift_kick` the curved drift turned px by
about sin(h d) and the dipole kick took it back, so every body step rounded px at eps(sin(h d)) and x at eps(C2)
against a beam a hundred times smaller. A curved magnet with no dipole in its exact map and a normal dipole K0 in its
kick within |h|/2 of h now compiles to `BEND = :drift_kick` (a third value of the existing type parameter, decided
in `compile_runtime` by `_dk_route`); its body carries x and px as departures from the step's design (the
on-momentum particle entering the step on the axis with px = 0, taking only the kicks' constant k K0), whose end is
formed analytically (`_dk_design`, orders 2 and 4; theory note Section 5.4). The map is the old one in exact
arithmetic (256 bits: 2.7e-43 of scale with the series exact, 2.4e-18 with `_curv_vers`'s series as shipped).
x was a cancellation of its own (the design's excursion C2), not px's error propagated: with px alone rewritten x
stayed at 70 to 450 ulps. Measured (ulps of scale from the 256-bit result): the triage's instance one pass px
2440 -> 5.1, x 556 -> 6.7 (Float64); the triage run (3 turns) CPU / CUDA / CPU-CUDA 2854 / 2997 / 607 -> 11.9 / 11.2
/ 9 (Float64), 3074 / 3131 / 788 -> 11.3 / 10.2 / 10 (Float32): B -> A, envX 1.34; order 4 nst 3 px 6530 -> 5.7;
the combined-function body 573 -> 3.0. Eight regime rows, worst CPU-CUDA 21 / 24 inside the existing 128. The PTC
benchmark contract passes on both trees (61 cases, worst 5.0e-13; the drift-kick cases moved by at most 3e-17).
Three testsets (near the 256-bit result, bound 32, red on `76e8c4a`: 16 of 24 arms, "1778.04 <= 32"; the plain
body's map in 256 bits; the route at compile). Cost: the body about x2 on the CPU (section 5).

### 2.2 Unit WB: the weak bend's z

`c9d57f8` (`ab075a2` on its branch), the owner's answer (7). `_lattice_bend`'s path-length excess is formed from the
in-plane chord: the arc w Delta is the chord times F(theta) = (theta/2)/sin(theta/2), theta = b0 Delta, so b0 enters
only through theta; against the design orbit where |b0| > |h|/2 (the design excess `_bend_design_excess / b0`, F-161,
kept; F's difference through the divided difference `_sin_over_divdiff`), against the frame's own arc where the field
is weaker (that regime used to round at eps(L), 112 to 171 ulps of z's scale); the direct branch (beyond a quarter
turn per step) unchanged (theory note Section 5.2, "Resolved, the weak bend"). z from the 256-bit result, Float64 /
Float32: 1e-5 rad 282 / 149 -> 2.1 / 1.47; 1e-7 45817 / 14595 -> 1.39 / 0.54; 1e-9 2.69e6 / 8.06e5 -> 1.48 / 0.50;
CPU and CUDA bitwise in z; the faced 1e-9 rows B -> A (5.4 / 1.5); the Float32 class violation at 1e-5 rad gone. The
fingerprint found the same 1/b0 loss in every straight magnet with a dipole component (`quad_b0_nst4_o4` z 999 ->
6.3 ulps of scale), which no triage row ran. Three findings on the way, each fixed: the chord unsigned on the
order-4 integrator's backward substeps (z off by 2e5 to 3e12 ulps of scale); naming the branch condition
(`cfree = ...; if cfree`) moved CUDA's x and px by up to 11 ulps of scale with the CPU bitwise; a second use of
`h * x` turned off the device's fma for `q = 1 + h x` (`_mul_rn(h, x)`). Six regime rows at weak angles, within 3
ulps CPU-CUDA. The new testset red on `76e8c4a` (66 failures, 178.6 against 16 at 1e-5 rad); the bend pins of
"Cancellation-free longitudinal updates" re-derived and tightened (256 -> 4 at b0 = 0.05). Cost: one body step
x1.5 to x2.0 on the CPU (section 5).

### 2.3 Unit FXCI: CI run 522's hang

`ad08387`. The coordinator's reproduction on `76e8c4a`, `only=mpi`, CUDA hidden: pinned to four physical cores
(`taskset -c 0-3`) every seam launch 1076 to 1137 s; pinned to two physical cores and their SMT siblings (`taskset
-c 0,1,64,65`, the shape of a 4-vCPU runner) 1662.6 to 1749.5 s, within 50 s of the 1800 s watchdog (the seam's six
launches side by side: 15 ranks of two threads busy-polling MPICH's collectives on four CPUs). On a slower runner a
launch crosses the bound, and the watchdog (`Timer(1800) do _; kill(proc) end`, SIGTERM to `mpiexec`) was all that
bounded it; `wait(proc)` waits for the process AND for every holder of its output pipe, so a watchdog that ends the
launcher does not bound the wait while a descendant lives. The unit did not reproduce a stall after SIGTERM with
MPICH 5.0.1 here (three probes exited within 1.4 s); the post-SIGTERM mechanism on the runner is inferred from the
timing, not shown, and the fix does not depend on it. Seven watchdogs (`test/suite/mpi.jl` twice, `turn_modulation.jl`,
`examples_validation.jl`, `cuda_validation.jl`, the profiling driver `crab_cavity_noise_backends.jl` and the PIC
multi-process contract's leg in `src/contracts/Contracts.jl`) go through one bounded wait, `Octopus._wait_or_kill`:
SIGKILL to the launcher and its descendant tree read from /proc past the bound, a bounded wait for the output copy,
"killed by the watchdog after N s" in the result. A parser tripwire in `core.jl` forbids a `Timer` callback that
kills with SIGTERM (red at all seven sites on the base and on a synthetic reintroduction). The contract's `timeout`
now takes effect against a launcher that ignores SIGTERM (red on `c9d57f8`: the leg never returned; green 3.9 s at
a 3 s bound). The seam's launches run side by side only as far as their ranks' threads fit the CPUs the process may
use (`_available_cpus()`, libuv's `uv_available_parallelism`, the affinity mask's count; `Sys.CPU_THREADS` reads
128 under `taskset -c 0-3`): six at once on the gate host (seam 382 s against 482 s at `b6c80f2`), one at a time on
four CPUs (pinned to two cores and SMT: each launch 332 to 533 s, 30 % of its bound, the seam 2059 s against 1750 s,
`mpi.jl` 56.7 min against 52.1); each launch and each contract check prints a line as it ends.

### 2.4 The fix units on the review's leads

`f2d68ff` (`136f492` on its branch), on review pass 1's leads. **R1-1:** the drift-kick route's decision reads the
primal (`_primal(x) = x` in core, one method in `ext/OctopusForwardDiffRules.jl` stripping a dual to its value), not the
element's own real type: ForwardDiff 1.x orders `<=` and `==` by the partials where the values tie, and the route
window has binary-exact ends (h = 1, K0 = 1.5), so a decision in the dual type would send a dual of partial +1 to
another kernel than its primal. A testset of 10 cases (both window ends and the tie, a curved quadrupole with and
without K0, a curved multipole through the curved potential): the route, the value bitwise the Float64 evaluation's,
the derivative against a central difference and a complex step; red on `c9d57f8` (`MethodError`), green 122/122.
**R1-2, measured and decided (b):** composing the gradient's design term in the kernel was measured and set aside: the
substep design terms are 5570 times their net, which is the integrator's own quadrature error with no closed form, and
in the working precision the net is itself 89 to 392 ulps of scale off per step, so the rounding would only move, into
a fused kernel already at 255 registers. Instead the drift-kick body under the Forest-Ruth integrator is a regime of
its own (`_DK_ORDER4_BOUND` 32768 in both precisions, four times the grid's worst, 4808 / 5160 Float64 / Float32 at
angle 1.2, nst 6, k1 3), its edges `_ROUNDING_EDGE_DK_DESIGN_TERM` 0.25 (where the point's beam starts dying),
`_ROUNDING_EDGE_DK_STEP_FOCUSING` 1 and the existing 1.2 rad per pass, rows on both sides of each, UNMEASURED beyond; a
grid of 118 instances measured CPU-CUDA up to 4980.5 / 5411.5, every instance B, the composed body 10 to 25 times closer
to exact than the plain one; the kernel unchanged (registers, stack frame and fingerprint equal `c9d57f8`'s); a testset
holds the remainder at its measured size. **R1-3:** class rows for a straight quadrupole (b0 0.01) and sextupole (b0
-0.02) at order 4 and near-exact cases in WB's testset (red on `76e8c4a`: z 227 / 196, 176 / 88 ulps; now <= 3.2,
CPU-CUDA <= 11). **R1-4:** the theory note's sentence says 4e-19 (`_curv_vers`'s series; 1e-27 with it exact, 1e-65
with every series exact). **R1-6:** both DK testsets assert their 256-bit reference. Found beside: an order-4 drift-kick
body at 0.8 rad or more in one step kills the beam on the old and the new body alike while `:exact` keeps it (a ledger
row, an owner question); `bend = !(b0 == 0)` takes the bend arm for a dual b0 of value 0 (a ledger item).

**The second fix round, on review pass 2's leads.** Fix unit FXR `f7c9fbb` (`64c9751` on its branch, parent `f362710`):
**R2-1**, the order-4 drift-kick regime restricted to the content it was measured on, the dipole and a normal gradient
(`_dk_kick_extra_content`, `_ROUNDING_EDGE_DK_EXTRA_CONTENT = 0`); any skew component, sextupole or beyond at order 4 is
UNMEASURED (NOT JUDGED), because no row measured it where it acts and the review's dead instances (k2 100, k2 10 in one
step, k1s 3, an octupole of 2000: every particle of the point's beam dead within three turns; k1s 10: 17 of 2000 left)
sit inside the edges such content's natural measure would set; a MAD-X combined-function bend with k2 translated at
method 4 now reads NOT JUDGED, loudly. **R2-5**, a lower edge for the dipole alone, `_ROUNDING_EDGE_DK_DIPOLE_TURN =
0.07` rad per body step: up to it a pure dipole keeps the curved body's 128 (the grid 7 to 18 CPU-CUDA, the edge row 23
at 10000 particles; above, 0.101 reads 50 and 0.405 176), so unit DK's order-4 row, every pure-dipole bend translated
at method 4 with a step under 0.07 rad and 0.1 rad in one step read 128 again; a normal gradient keeps 32768 at any
strength (no lower gradient edge keeps the grid within 32). A regime-table row whose beam dies cannot stand (it fails
the element contract even CPU against CPU): the instance stays in the testset by name. **R2-6**, the eight LaTeX
commands restored, and a `core.jl` sweep: "No tracked source or document holds a control character other than newline
and tab" (red on `f362710`). Red on `f362710` 15 fail, 2 error; green 35/35; the registers and the fingerprint
unchanged; the triage's drift-kick rows A 29, B 15 (the B rows the Forest-Ruth gradient rows, as decided, and the
skew gradient, UNMEASURED).

Unit FXCI `2618b58` (`e07aea0` on its branch, parent `f362710`): **R2-2**, `_wait_or_kill` reads the launch's output
pipes as it starts and, past the bound, `_kill_and_wait` SIGKILLs the launcher's tree and then every process of this
user, other than this one, that still holds one of those pipes (by `/proc/<pid>/fd`; no group, no name); the result
gains `timed_out` and `holders`, `killed` now means a SIGKILL was sent, and the message says what happened. The
reviewer's held-pipe probe: on `f362710` 5.34 s, nothing killed, the holder alive; after, 2.55 s, the holder SIGKILLed.
**R2-4**, the prepare broadcast's hand-written 900 s poll goes through `wait_or_kill`, the three deliberate stops call
`_kill_and_wait`, and a `core.jl` tripwire fails any scope that kills a process and then waits bare on it (five
exemptions by name, each with its reason), red on a synthetic reintroduction. `only=core,mpi,examples_validation,
contracts_metadata` green (`mpi.jl` 27.2 min).

## 3. The neighbour review

Two passes at xhigh, each a fresh reviewer, read-only, with depots of their own; leads, reproductions and what each
found sound in the evidence directory (`review/R1_leads.md`, `review/R2_leads.md`).

**Pass 1 (R1, on `c9d57f8`, the two rewrites merged):** two Major, two Minor, three Info. R1-1 (Major, a regression of
unit DK): `_dk_route` and `_dk_design_exists` called `Float64(real(x))`, which has no method for a ForwardDiff dual, so a
parameter derivative through any curved magnet with b0 = 0 and a non-empty kn (a drift-kick bend, a curved quadrupole
with no K0, a curved multipole) stopped compiling; every MAD-X-translated bend is `:drift_kick`; no suite test took such
a derivative. R1-2 (Major): the drift-kick body at integrator order 4 with a gradient was still B and its class of 128
violated at its own route (k1 1.0, nst 3: CPU-CUDA px 355.5 / 407, from 7186 / 7208 on the base). R1-3 (Minor): no
class row put unit WB's rewrite where it acted hardest, a straight magnet with a dipole component, where the base had
violated the class (z 687 / 728 against 128). R1-4 (Info): the theory note's "1e-24" was 4e-19 (`_curv_vers`'s series).
R1-5 (Info, pre-existing): the bend's b0 -> 0 limit is not continuous with the curved drift's loss decision. R1-6
(Info): DK's near-exact testsets did not assert their 256-bit reference. R1-7 (Minor, the cost): section 5. Found
sound: both rewrites the same map in 256 bits on instances the units did not choose (L < 0, both sides of every switch,
b0 = 2h, opposite signs, the straight frame, the quarter-turn edge, extreme particles, signed zeros, a skew dipole,
SAD faces), the loss pattern identical, symplecticity by complex step, the knob-driven route decisions, no shared
function between the units. R1-1 to R1-4 and R1-6 went to fix unit FXR (section 2.4); R1-5 is a ledger item.

**Pass 2 (R2, on `f2d68ff`, after FXCI and FXR):** one Major, three Minor, three Info. R2-7 (Major): the full gate on
`62b5b1c` was red on the CUDA arm's `validation/tracking_backend_consistency.jl`, killed by its 900 s watchdog
(section 6). R2-1 (Minor): FXR's order-4 regime guard read only the normal gradient, so skew gradients and higher
multipoles passed every edge and the class claimed "measured" where the beam dies (k2 100) or the distance from exact is
63000 / 170400 ulps (k1s 10). R2-5 (Minor): the guard had only upper edges, so every order-4 drift-kick body went from
128 to 32768, pure dipoles at 13 to 38.5 CPU-CUDA included. R2-6 (Minor): FXR's Section 5.4 paragraph carried 8 LaTeX
commands corrupted into control characters. R2-2 (Info): `_wait_or_kill` with the launcher exited and an orphan
holding the pipe bounded the wait but killed nothing and said it had. R2-3 (Info): on four CPUs the seam's worst case
grows from 30 min to 3 h (a ledger item). R2-4 (Info): mpi.jl's four polling watchdogs SIGKILL and then wait unbounded.
Found sound: R1-1 fixed (every case differentiates); R1-2 reproduced exactly; the same map within 1e-72 on new
instances; WB's z near exact down to b0 = 1e-300 and through Float32 underflow (0.6 ulps; the old form 1.5e16); the PTC
contract; the pins tightened, never loosened; the fingerprint's moves; `_available_cpus()` reads the affinity mask (not
a cgroup quota). R2-7 was fixed by the coordinator (section 6); R2-1, R2-5, R2-6 by fix unit FXR's second task, R2-2 and
R2-4 by unit FXCI's second task (section 2.4).

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The moderate cancellations not started (section 2): the handoff's condition ("only if the first two land early")
  did not hold, and CI run 522's fix took the place.
- CI run 522 fixed in this session: a red `main` blocks the batch's own push and the next session's CI reading; the
  fix is test infrastructure plus one internal function of a contract's launch, no physics decision.
- The order-4 gradient drift-kick body (review lead R1-2): declared a measured regime of its own rather than composed in the kernel (fix unit FXR's measurement: composition only moves the rounding, into a kernel at the register ceiling); the cure is the design formed at compile, the owner's question 1.
- The cost of the rewrites (section 5) is reported, not reduced: forming the designs at compile adds fields to every
  `LatticeMagnet`, the kernel-argument budget of the open fused-tuple CUDA item, an owner decision (section 7).
- The seam's weight rule (ranks x threads) kept as briefed; ranks alone would overlap the 1- and 2-rank launches on
  four CPUs, unmeasured: a `todo.md` row.

## 5. Measurements

**The fingerprint** (`validation/lattice_magnet_fingerprint.jl`, the table re-recorded in `76ddd6b`): the base `76e8c4a`
reproduces the replaced table's 344 digests (CPU and CUDA); against it the batch moves 172 arrays and keeps 172 bitwise,
exactly the union of the units' moves (DK 32, WB 144, the fused line in both); each unit's tree equals the merge
outside the other's cases; fix unit FXR's tree equals `c9d57f8` on all 344. The moves (3 turns, worst ulps of the
coordinate's scale, Float64 CPU / CUDA): every coordinate of the seven drift-kick bends 806 to 3387 / 738 to 3481;
z alone elsewhere: the straight magnets with a dipole component 496 to 1325, the straight-frame and curved = true at
h = 0 bends 216 / 206.5, the knob-driven b0 bends 193 to 246, the h != b0 bend 54.5 / 49.25, the combined-function bends
4 to 11, the sector bends at 0.1 rad and RBEND 2 to 3, the fused line 395 / 333; every move measured toward the
256-bit result where the units probed it (`probes/DK/fp_toward_exact.out`, `probes/WB/toward_exact_final.out`).

**The cost** (review lead R1-7; per turn of a whole lattice, base `76e8c4a` against `c9d57f8`, ABAB pairs, one Julia
process per tree; `probes/R1/cost.jl`, `cost_cpu.out`, `cost_gpu.out`; FXR changed no kernel):

| lattice | model | backend | precision | base s/turn | new s/turn | new/base [min, max] |
|---|---|---|---|---|---|---|
| DBA ring | exact | CPU, 4 threads, 5e4 particles | F64 | 0.03083 | 0.03217 | 1.057 [1.043, 1.220] |
| DBA ring | drift_kick | CPU, 4 threads, 5e4 | F64 | 0.04160 | 0.05523 | 1.335 [1.202, 1.343] |
| ESR (747 drift-kick bodies) | as translated | CPU, 4 threads, 2e3 | F64 | 3.441 | 3.934 | 1.140 [1.116, 1.215] |
| ESR | exact | CPU, 4 threads, 2e3 | F64 | 2.647 | 2.634 | 1.020 [0.914, 1.227], inconclusive |
| DBA ring | exact | CUDA, 1e6 | F64 | 0.01979 | 0.02247 | 1.136 [1.135, 1.136] |
| DBA ring | exact | CUDA, 1e6 | F32 | 0.000660 | 0.001131 | 1.711 [1.702, 1.716] |
| DBA ring | drift_kick | CUDA, 1e6 | F64 | 0.02923 | 0.04393 | 1.503 [1.502, 1.505] |
| DBA ring | drift_kick | CUDA, 1e6 | F32 | 0.001155 | 0.003597 | 3.114 [3.043, 3.121] |
| translated cell | exact | CUDA, 1e6 | F64 | 0.05265 | 0.05531 | 1.051 [1.050, 1.051] |
| translated cell | as translated | CUDA, 1e6 | F64 | 0.07481 | 0.09459 | 1.264 [1.264, 1.266] |
| translated cell | as translated | CUDA, 1e6 | F32 | 0.002599 | 0.006131 | 2.333 [2.273, 2.406] |

The DBA ring is `examples/twiss_dispersion_dba_ring.jl`'s cell (sector bends L 1 m, h = b0 = 0.2, nst 4, order 4); the
translated cell is the portable witness `validation/reference/madx_translation_ptc_5.09.03.toml` (nst 8, order 4); the
ESR is translated from a source outside the repository. CPU pinned to four cores with memory on one NUMA node, the
machine carrying other users' load; CUDA on the RTX 4500 Ada under the GPU lock. A fused line is one kernel whose
register count is its heaviest member's (`ptxas -v`, sm_89, the DBA ring): `:exact` Float32 78 -> 89 registers (3 -> 2
blocks of 256 threads per SM), Float64 138 -> 156; drift-kick Float32 111 -> 133 (2 -> 1 block), Float64 162 -> 255
(the hardware's maximum) with the stack frame 1632 -> 2496 bytes and spills; so the rewrites slow every element of a
segment on the GPU, not only the bends. Per body step on the CPU (the units): WB x1.5 to x2.0, DK about x2.

**CI run 522's reproduction** (`only=mpi` on `76e8c4a`, CUDA hidden; `probes/coordinator/only_mpi_*`): pinned to
four physical cores, `mpi.jl` 40.5 min, the seam's launches 1075.6 / 1108.8 / 1136.7 / 1118.3 / 1111.2 s (the 3-rank
default launch exits non-zero by design in 39.5 s); pinned to two physical cores and their SMT siblings, `mpi.jl` 52.1
min, the launches 1662.6 / 1691.6 / 1749.5 / 1725.2 / 1704.1 s (58.2 s), 1750.3 s wall. After the fix (unit FXCI, the
same two-core pinning): the launches one at a time, 334.4 / 340.2 / 533.4 / 505.4 / 332.0 / 13.2 s, 2059 s wall,
`mpi.jl` 56.7 min; unpinned with CUDA active all six at once, 382.1 s wall (482 s on `b6c80f2`).

## 6. The gate

Two full gates in the parallel form, CUDA active, on a GPU free of other jobs (the owner's job ended at about 01:30 EST;
the owner started none after), in the coordinator's depot (`result/step9b_2026_12_09/bin/jl-CO`), the full log of each
under `result/step9b_2026_12_09/gates/` and an excerpt in the evidence directory.

- **`62b5b1c`: red on one check** (37.0 min; every other worker ok): the CUDA arm's
  `validation/tracking_backend_consistency.jl` killed by its 900 s watchdog (unit FXCI's bounded wait, SIGKILL); 87
  of 88 checks of `cuda_validation.jl` passed. The script had measured 661 to 709 s in plan step 8's gates and 886.6 s
  in plan step 9 (c)'s (`b6c80f2`), 14 s under the bound, and the batch's regime rows took it over (review lead R2-7).
  `f362710` set the hang guard at 1800 s, the other watchdogs' bound, and the per-script line now says "killed by the
  watchdog" (a SIGKILLed process read "exit 0"); `only=cuda_validation` on `f362710` green, the script 915.7 s.
- **`b050437`: green**, 13:12 to 13:50 UTC, 37.2 min wall: 28 workers `ok`, 866 testset units each exactly once
  (accounting 88/88), 179,767 passes, 0 failed, 0 errored, 0 skipped, 1 standing broken mark (`lattice_machine.jl`),
  no "left processes" line; `elements_tracking.jl` the longest worker (37.1 min); the MPI seam's six launches side by
  side in 384.4 s ("128 CPUs available to this process"); the CUDA arm 27 scripts 4 at a time in 1791.0 s,
  `tracking_backend_consistency.jl` 959.9 s; `mpi.jl` 29.6 min.

Before it on `b050437`: the source sweeps extracted green, `only=core` green (25 units, 397 passes; both units'
new sweeps), the fingerprint `stored` 344 equal. The commit carrying this record is markdown-only: the fast lane
ran on its own tree before the push, and a red fast lane would have stopped the push (log
`result/step9b_2026_12_09/gates/fast_lane_<that commit>.log`). The AVX2 arm: the push's CI run stands in for it.

## 7. Questions for the owner (the next handoff asks them)

1. **The designs formed at compile** (`todo.md` row of that name): the rewrites form their designs per particle per
   element, which costs per turn up to x1.71 on an `:exact` Float32 lattice and x3.11 on a drift-kick one on the GPU
   (section 5), and the drift-kick body's order-4 remainder (category B, up to 4980 ulps CPU-CUDA, its own regime)
   would be cured by the same move (the design formed at compile in extended precision, the departure's kick a divided
   difference). Keep the per-particle designs (accept the cost), store them on the bends' runtime only (a field whose
   type is `Nothing` on every other magnet), or store them on every `LatticeMagnet` (the kernel-argument budget of the
   open fused-tuple CUDA item)? And place that batch before the rounding policy's simplification (the session's
   recommendation: it changes the kernels the simplification would re-measure), or after it?
2. **An order-4 drift-kick body of large steps kills the beam where `:exact` keeps it** (`todo.md` row of that name;
   pre-existing): refuse at compile beyond a step size (the class's design-term edge, 0.25 rad per step), warn naming
   `nst`, or document? A MAD-X translation at PTC method 4 with a coarse `nst` lands there.
3. Carried: the Perlmutter harness (`profiling/mpi_lock_heartbeat.jl`), whether to enable the lock's heartbeat under
   MPI once its summary is in.

Engineering defaults the session took (recorded, not asked): the drift-kick route's window |h - K0| <= |h|/2 (both
bodies accurate at its edges; outside it the composed design's 1/h grows); the order-4 remainder declared a measured
regime rather than composed in the kernel (composition only moves the rounding and the kernel is at the register
ceiling); the MPI seam's side-by-side weight ranks x threads (ranks alone unmeasured: a ledger item); the CUDA arm's
hang guard at 1800 s; the moderate cancellations not started.

## 8. Ledger

Closed into the archive (dated note "Three rows closed by plan step 9b, the design-signal batch and CI run 522's
fix"): "The weak bend's z: `dphi / b0` far from exact on both backends"; "The drift-kick body: px far from exact, its
class violated at its point" (for order 2 and order 4 without a gradient; the remainder carried); "CI run 522: the MPI
seam hung on the runner" (opened by this session's approval commit). At the approval: "Plan step 9 (c)'s questions for
the owner" closed (answered), "Plan step 9 (c)'s answered code changes" opened. Opened: "The designs formed at compile:
plan step 9b's GPU cost and the drift-kick body's order-4 remainder" (an owner decision), "An order-4 drift-kick body of
large steps kills the beam where the `:exact` model keeps it" (an owner decision, pre-existing), "Small observations of
plan step 9b" (eight items). Marked: "Moderate cancellations the rounding triage found" (not started, a later batch),
the plan of record (step 9b done). The open table: 50 rows at the session's start, 51 at its end. Lessons: eight
sections and "Small lessons of plan step 9b" in `../experiences.md`. "As landed" text: `../design/rounding_policy.md`
section 5, design signals 1 and 2; `../design/testing_lanes.md` section 6, "Inside the workers, side by side". The
fingerprint table re-recorded (`76ddd6b`).

## 9. Not verified

- CI run 522's post-SIGTERM mechanism on the runner: inferred from the timing (the job log and the artifacts need a
  token); three MPICH probes here exited within 1.4 s of a SIGTERM. The fix covers SIGTERM ignored, a stalled graceful
  exit and a held pipe; the push's CI run is the first run of the new code on the runner.
- The AVX2 arm and CI's runner tables (the push's CI run stands in for them).
- The cost of the ESR ring on CUDA (its kept-whole translated line needs 669,024 bytes of kernel arguments and is
  refused by name until flattened); the translated cell `:exact` in Float32 on CUDA; CPU Float32.
- Parameter derivatives through TPSA or other AD number types on the drift-kick route (ForwardDiff duals, complex
  steps and BigFloat are covered).
- The order-4 drift-kick regime's bound is a grid's worst (118 instances and the rows at every count); a worse instance
  between grid points inside the range is possible (the class rule's factor of four is the margin).
- `_wait_or_kill` off Linux (the tree is the launcher alone there).
- The profiling driver `profiling/crab_cavity_noise_backends.jl` end to end (parse-checked and swept; opt-in, hours).
- The moderate cancellations (not started).

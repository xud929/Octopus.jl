# R2 leads, plan step 9b pass 2 (tree f2d68ff, base 76e8c4a)

Reviewer R2 (fresh, did not take pass 1). Read-only on tracked files; probes and logs under
/tmp/claude-octopus-s9b/R2/. Worktree detached at f2d68ff.

## Leads

(appended as found; by severity: Major R2-7; Minor R2-1, R2-5, R2-6; Info R2-2, R2-3, R2-4)

### LEAD R2-1 [Minor, confidence high] src/elements/lattice_magnets.jl:2187 (`_dk_kick_design_gradient`), :2260 (the order-4 drift-kick regime guard)
Claim: FXR's order-4 drift-kick regime reads only the NORMAL x-gradient (`k1 + h K0`, `-2 psi[3]`), so a skew
gradient and a sextupole's feed-down at the design's stations, which put the same Forest-Ruth design-term
cancellation into y/py and the same instability, pass every edge: the class claims "measured, 32768" at instances
where every particle dies (the contract then fails, CPU against CPU) and at one where CPU is 63000 / 170400 ulps of
scale from its 256-bit result (Float64 / Float32), above the bound; FXR's own edge rationale ("put the edge below
the first dead instance"; `_ROUNDING_EDGE_DK_STEP_FOCUSING` for Forest-Ruth's stability) does not hold for them.
Repro (CPU, ulps of scale from 256 bits, 3 turns; probes under /tmp/claude-octopus-s9b/R2/probes):
 - grid_sk.jl (log grid_sk_f64.log, 400 particles, only instances whose Float64 class reads measured 32768):
   SBendSpec(L=1, angle=a, nst=n, integrator_order=4, bend_model=:drift_kick, bend_fringe=false, k1s=s | k2=s):
   every particle dead (alive 0/0, the 256-bit run too) at e.g. a 0.1 nst 1 k1s 3 (q 0.001, focus 0.01),
   a 0.3 nst 2 k1s 10, a 0.3 nst 1 k2 10 (q 0.027), a 0.6 nst 2 k2 30, a 1.2 nst 3 k2 30; set_dk.jl: a 1.2 nst 2
   kn k3 2000 dead. The plain body (76e8c4a's) dies identically (dead.log: composed == plain), the `:exact` twin keeps
   them (e.g. k2 10 at 0.4 rad per step: dk x 0.012 px 0.021 from (1e-4, 1e-5), exact 4.4e-5 / -1.1e-4), so it is the
   model's large-step behaviour, pre-existing; what is new is the regime claiming it measured.
 - dead.log: `validate(ElementTrackingBackendConsistencyContract(line=(el,), ..., backend_a=CPUThreadsBackend,
   backend_b=CPUThreadsBackend))` on a 1.2 nst 3 k2 100 and a 0.6 nst 1 k2 50: status failed, "Tracking backends
   disagree beyond tolerance", rounding_class_judged false.
 - skew_n.log: a 0.1 nst 3 k1s 10 (focus as read 0.0011; |k1s| hstep^2 = 1.11): 2000 particles, 17 survive on both,
   worst x 62990 (Float64), py 170400 (Float32), class measured 32768; k1s 6: y 5349 / 17320 (1673 survive), class
   measured. For contrast the normal twin AT the focusing edge (k1 8.99) reads 47 / 38.
 - skew_exact.log: the `:exact` twin at k1s 10 reads 3881 / 5577 against ITS 128, a straight skew quadrupole of k1s 10
   1859 / 11250 against 64: at a strongly focusing 3-turn instance every class is beyond its bound (sensitive
   problem); no pre-existing regime has an edge on kick strength. So the gap is class-wide and old; FXR's regime is
   the one that introduced a focusing edge and left the skew half (and the multipole feed-down) out of it.
CPU against CUDA (class_gpu.log, `ElementTrackingBackendConsistencyContract`, 2000 particles, 3 turns, RTX 4500 Ada):
the dead sextupole a 1.2 nst 3 k2 100 reads, in Float64, "judged true, 6 violations" against the measured 32768 (every
coordinate NaN on both); k1s 10 x 13288.5 / 30118.5 (Float64 / Float32, judged inside 32768 at 2000 particles, the
Float32 at 92% of the bound); k1s 6 2279 / 2828; k1s 1 at 0.3 rad 28 / 26.5. The other counts (400, 1024, 10000) and
k1s 12 were not run: the probe was queued behind the coordinator's `only=cuda_validation` and cancelled to keep the
GPU free.
envX over the surviving particles (envx_alive.log, 400 particles, 3 turns): the drift-kick body at k1s 6 is a
sensitive map (envX 109; Float32 22600 from exact: B even against C_A 6950), its `:exact` twin is not (envX 1.0, 10
ulps): the drift-kick model's own stability boundary for a skew gradient at large steps sits far below the exact
model's, inside the regime's range as the guard reads it.
Also measured: the skew remainder is category B (dk a 0.3 nst 3 k1s 1: y 160 / 261 from exact, envX 1.0;
envx_skew.log), 10 to 20 times better than the plain body (skew_3turns.log: plain y 2530 / 3080), inside 32768;
`_DK_ORDER4_WHY` names only the x-linear terms in u.
Fix (not applied): read the gradient's magnitude in both planes (`hypot(k1 + h K0, k1s)`, i.e. psi's x^2 and x y
coefficients) in `_dk_kick_design_gradient`, and a feed-down term (k2 X ~ k2 h hstep^2 / 8) in the design term, or
state in the regime text and the theory note that skew gradients and multipole feed-down are outside what the edges
read; add a row with a skew gradient (both precisions) and a dead-beam row beyond the edge; record the class-wide
absence of a kick-strength edge as a todo row (pre-existing).

### LEAD R2-2 [Info, confidence high] src/contracts/Contracts.jl:3744-3770 (`_wait_or_kill`, the kill branch)
Claim: when the launcher has already exited and an orphaned descendant (re-parented, e.g. a process in a session of
its own) still holds the output pipe, `_wait_or_kill` bounds the wait (limit + grace) but kills nothing, leaves the
holder running for the rest of the run, and reports "SIGKILL to the launcher and 0 descendant(s)" with `killed =
true` although the launcher exited 0 on its own and no signal was sent.
Repro: /tmp/claude-octopus-s9b/R2/probes/held.jl (`sh -c "setsid sh -c 'exec -a <marker> sleep 300' & echo launched;
exit 0"` into an IOBuffer, `_wait_or_kill(proc, 2.0; grace=3.0)`): returned after 5.38 s, `(ok = false, killed =
true, ended = false, stopped = 0, message = "killed by the watchdog after 2.0 s (SIGKILL to the launcher and 0
descendant(s)); its output was still held open 3.0 s later, by a process outside the launcher's tree")`, and
`pgrep -f <marker>` still finds the holder (killed by the probe afterwards).
Bounded and loud, so the CI 522 class is covered; before FXCI this case hung `wait(proc)` forever. What remains is
a leaked process (an orphaned MPI rank busy-polling on a 4-vCPU runner would slow every later test of the shard)
and a message that says a SIGKILL was sent when none was. FXCI's report states the case as not exercised.
Fix (not applied): record the launcher's tree while it runs is not possible in general; instead find the holders
by the pipe's inode (`/proc/*/fd` links equal to the launcher's stdout pipe, readable as the parent's own fd) and
SIGKILL them; and word the message by what happened ("the launcher had exited (code c); its output held by pid(s)
..., killed / not killed").

### LEAD R2-3 [Info, confidence high] test/suite/mpi.jl:1522 (`_side_by_side` for the seam), test/runtests.jl:310
Claim: on a 4-vCPU runner the seam's six launches now run one after another, so the seam's worst case (every launch
hitting its 1800 s bound, e.g. a regression that blocks a collective) grows from 30 min to 3 h, before the PIC
contract's four 1800 s legs; each launch prints a line as it ends (the worker's housekeeping flushes stdout every
5 s, parallel_driver.jl:406, so the driver's 2 h idle limit is not reached), and the job only ends at the driver's
6 h wall limit or GitHub's 360 min job default (.github/workflows/ci.yml sets no timeout-minutes). On the success
path FXCI measured the cost: seam 2059 s against 1750 pinned, mpi.jl +4.6 min.
Repro: read `_side_by_side`'s rule with budget 4 and weights [2, 4, 8, 6, 4, 6] (the testset "Side-by-side launches
keep the running weight within the CPU budget ..." asserts the same: `narrow.peak == 8`, one at a time).
Fix (suggestion, owner's choice): either a seam-level budget (stop launching once the seam has run, say, 2 x the
slowest expected launch, and fail loudly naming the launches not run), or a per-launch bound derived from the
schedule (1800 s / number of sequential launches is too tight; 1800 s for the first and a shared budget after),
or accept and record the 3 h failure mode in docs/design/testing_lanes.md section 6.

### LEAD R2-4 [Info, confidence high] test/suite/core.jl:799 (the SIGTERM-watchdog sweep), test/suite/mpi.jl:2892, 3086, 3210, 3226
Claim: the tripwire's census is complete for the tree's `Timer` watchdogs (it finds the two `Timer`s of
`_wait_or_kill` and RunArtifact's notify-only one; no `timedwait` or `@async sleep; kill` watchdog exists:
grep), but its notion is narrower than the defect class FXCI found (`wait(proc)` waits for the output copy too):
it passes a `Timer` that SIGKILLs only the launcher and then a bare `wait(proc)`, and it does not see the four
hand-written polling watchdogs in mpi.jl (poll to 1200 / 900 s, `kill(proc, Base.SIGKILL)` to mpiexec alone, then a
bare `wait(proc)`), which are bounded only because MPICH's proxy SIGKILLs the ranks once mpiexec dies (plan step 5b's
measurement) -- the reliance `_wait_or_kill` was written not to have. A fifth bounded-wait pattern beside the one
helper ("Derive, don't hand-copy").
Repro: `grep -n 'kill(proc, Base.SIGKILL)' -A1 test/suite/mpi.jl` (each followed by `wait(proc)`); the sweep's own
synthetic `scan("Timer(5) do _\n    kill(p, Base.SIGKILL)\nend", ...)` reads `kills = false`.
Fix (suggestion): route the four polling sites through `wait_or_kill` (their poll loops become the `limit`), and
widen the sweep to a `wait(` on a `run(...; wait=false)` process outside `_wait_or_kill`, or state the narrower
scope in its title.

### LEAD R2-5 [Minor, confidence high] src/elements/lattice_magnets.jl:2260 (`BEND === :drift_kick && ORDER == 4` first in `_lattice_body_rounding`)
Claim: FXR's regime has upper edges only, so it widens the class of EVERY order-4 drift-kick body from 128 to 32768,
including the pure dipoles and weak gradients that measure inside 128 and on which the remainder is inert: DK's own
row "drift-kick body, integrator order 4" (pure dipole, 0.033 rad per step, CPU-CUDA x 13 / 13 against 128 on
c9d57f8) now reads 32768, as does every MAD-X-translated sbend/rbend at PTC method 4 (the translator's
`bend_model = :drift_kick`, order 4 for method 4). A 256x looser cross-backend class where nothing needs it is the
"widened to pass" pattern; the near-exact testsets (DK: bound 32 against 256 bits, one pass, CPU and CUDA) still
hold those bodies, but a line judged by its class no longer does.
Measured (CPU, 3 turns, 1000 particles, from the 256-bit result, ulps of scale, Float64 / Float32; pure_3turns.log):
ESR-like pure dipole (L 5.6, 0.0131 rad, nst 8) 17.7 / 24.1; 0.1 rad in one step 30.4 / 30.7; 0.1 rad per step
(angle 0.3, nst 3) 32.4 / 72.1; 0.3 rad in one step 51.4 / 74.1; weak gradients at angle 0.1, nst 3: k1 0.03 15.5 /
22.7, k1 0.1 25.7 / 43.7; against 0.2 rad per step (angle 1.2, nst 6) 166 / 300 and the gradient cases of R1-2
(474 / 413, 3763 / 3590). FXR's own CPU-CUDA grid on c9d57f8 (/tmp/claude-octopus-s9b/FXR/r12_class_grid2000.log,
2000 particles, 3 turns, read then against 128) has 194 of its 236 instance-precisions inside 128, every pure dipole
at 0.03 to 0.6 rad per pass and nst 1 to 6 at 6 to 50, at 1.2 rad per pass 72 to 100 but for the 0.6-rad-per-step one
(z 176), and every |k1| = 0.3 instance at 0.03 to 0.6 rad per pass under 100 but for angle 0.3, nst 1, k1 -0.3 (199).
CPU against CUDA on f2d68ff (class_gpu.log, 2000 particles, 3 turns): order-4 pure dipoles at 0.0016 (ESR-like),
0.1 rad per step and 0.1 / 0.3 rad in one step read 13 to 38.5 ulps of scale, judged against 32768.
Fix (suggestion): a lower sub-regime inside FXR's range, measured on both sides of its edge, that keeps the curved
body's 128 where the design terms are inert (e.g. the pure dipole up to 0.1 to 0.3 rad per step, or a bound on
q / (px scale) if the optics allow one), the 32768 regime above it; or record in `_DK_ORDER4_WHY` and the theory note
that the bound covers the whole order-4 route by choice.

### LEAD R2-6 [Minor, documentation, confidence high] docs/theory/lattice_hamiltonian_and_conventions.md:904-921 (Section 5.4, FXR's paragraph "The remainder under the Forest-Ruth integrator")
Claim: the paragraph was written through a tool that interpreted backslash escapes, so eight LaTeX commands are
corrupted in the committed note: `\times` became a TAB + "imes" five times (lines 904, 905, 914), `\theta_{\rm end}`
became TAB + "heta_{" + a line break + "m end}" (915-916), and `\approx` became a BEL (0x07) + "pprox" (921). The base
note had no control character; no other file of the batch has one (scan below).
Repro: `LC_ALL=C grep -n -P '[\x00-\x08\x0B-\x1F\x7F]' docs/theory/lattice_hamiltonian_and_conventions.md` (line 921,
the BEL); `grep -c $'\t' docs/theory/lattice_hamiltonian_and_conventions.md` = 4 (0 on 76e8c4a); `sed -n 915,916p
... | od -c` shows `$ \t h e t a _ { \n m   e n d } $`.
Fix (not applied): restore `\times`, `\theta_{\rm end}`, `\approx`; and a cheap sweep (core.jl, beside the detached-
docstring one) that no tracked `.md`/`.jl` holds a control character other than newline and tab (today only this
file has one: `grep -rlP '[\x00-\x08\x0B-\x1F\x7F]'` over docs, src, test, validation), and no tab inside `$...$`.

### LEAD R2-7 [Major (the gate on 62b5b1c is red on it), confidence high] test/suite/cuda_validation.jl:195 (the CUDA arm's per-script bound, 900 s), :204 (the per-script status line)
Claim: the coordinator's full gate on 62b5b1c (= f2d68ff + fingerprint re-record + evidence) failed at
`validation/tracking_backend_consistency.jl` in the CUDA arm: killed by the 900 s watchdog (2 fails, `r.ok` and the
verdict token, cuda_validation.jl:214/217). The script sat at the edge of its bound before the batch and the batch's
25 new regime rows (178 rows on f2d68ff, each in both precisions, CPU/CPU and CPU/GPU) pushed it over: 886.6 s on
b6c80f2's gate (98.5% of 900), 859.7 s on FXCI's tree (c9d57f8 + FXCI, before FXR's 11 rows), 900.3 s killed on the
final tree. Not a physics regression; a time budget with no margin that no unit re-measured (FXCI routed this very
site through `wait_or_kill` and ran `only=cuda_validation` green at 859.7 s, 95.5% of the bound, without saying so).
Second, the status line prints `exit 0` for a script the watchdog SIGKILLed (`proc.exitcode` is 0 when
`termsignal` is 9): the gate log reads "WATCHDOG: validation/tracking_backend_consistency.jl: killed by the watchdog
after 900 s ..." then "validation/tracking_backend_consistency.jl: exit 0, 900.3 s".
Repro: `sed -n 3884,3960p result/step9b_2026_12_09/gates/full_gate_62b5b1c.log`; `grep -h
'tracking_backend_consistency.jl: exit' result/step9c_2026_12_09/gates/full_gate_b6c80f2.log
/tmp/claude-octopus-s9b/FXCI/only_changed_files_cuda.log`.
Fix (not applied): a bound per script derived from its measured time with a stated margin (e.g. 2x the last gate's,
this one 1800 s), or split the script's regime-table pass from its line arms; print `killed (SIGKILL)` /
`signal <n>` beside the exit code (`proc.termsignal`), here and in examples_validation.jl's twin line; add the CUDA
arm's per-script times to the rows a batch that adds regime rows re-reads.

## Checked and found sound (evidence: logs under /tmp/claude-octopus-s9b/R2/, probes in probes/)

- R1-1 re-measured on f2d68ff: R1's dual_route.jl (ForwardDiff 1.5.0 env on JULIA_LOAD_PATH) differentiates all five
  cases (0.00277, 0.00246, -0.00187, -0.00150, -0.999, as 76e8c4a); `_primal` is the only conversion the two rewrites'
  compile path makes (grep), and the route reads the primal for dual, complex and BigFloat elements.
- R1-2 re-measured: the review's instance one pass x 123 / 206 (Float64 / Float32, set_dk_1pass.log), 3 turns px 474.5
  / 413.5, the grid's worst (angle 1.2, nst 6, k1 3) 3763 / 3590 (r12_3turns.log): FXR's numbers exactly; the kernel
  is c9d57f8's (FXR changed only the compile decision and the host-side class).
- DK same map in 256 bits with every Float64-grade series closed (R1's override): composed against plain within 1e-72
  of scale, loss decisions identical, on ten instances no unit ran (a skew gradient, a sextupole of 30 at 0.2 rad
  per step, k1 = -h K0, order 2 with k1 3 at 0.6 rad per step, h != K0 at both window ends with a gradient and a skew
  quadrupole, h < 0, L 2.5, curved_order 1, faces with fint and unequal angles), on the point's beam, a 100x / 20x
  pz beam and eight extreme particles (pz +-0.3, px 0.3 / 0.6, signed zeros, near-dead) (samemap.log); L < 0
  bodies at orders 2 and 4 the same map to 2e-27 (negL.log).
- DK's derivation against the code: `_dk_kick_angle`'s delta and sin(rho), `_dk_design`'s S_k, theta_end and J at
  both orders (the Forest-Ruth closure `c` and `2 d1 == k1` exact in every binary T), `_dk_design_x`, `_dk_drift`'s
  u' and xi' re-derived by hand: they match the code and the theory note's section 5.4.
- DK near exact beyond the units' beams: pz up to 0.15 and amplitudes x100, orders 2 and 4, faces: worst 6.5 ulps of
  scale against the plain body's 7 to 47 (bigpz.log).
- WB at the extremes (wb_edge2.log, the new kernel and 76e8c4a's `_lattice_bend` side by side, each against the
  256-bit kernel, six particles incl. px 0.5, pz -0.5 / 0.9): b0 1e-30, 1e-300, 1e-38, 1e-20 (sector and straight),
  Float32 b0 underflowing to 0, steps of 1e-8 and 1e-4 m, opposite-sign weak h / b0, both sides of |b0| = |h|/2:
  new z <= 0.6 ulps of z's scale everywhere (old 1.5e16 at b0 1e-30 in Float64, 2.9e7 in Float32); no NaN, loss
  decisions equal.
- Symplecticity (ForwardDiff Jacobian, sympl.log): |J'SJ - S| <= 1.3e-15 on the drift-kick body with a skew
  gradient at order 4, with a sextupole and faces at 0.2 rad per step, at h != K0, and on the weak, frame-arc,
  straight-frame-quadrupole and b0 = 2h bends.
- PTC benchmark: `validate(PTCConsistencyContract())` on f2d68ff passed, 61 cases, worst 4.995e-13 (DK's 5.0e-13).
- Pins: the unit-K bend pins were tightened from re-measurement (32/64/256/64/32/4096 -> 8/16/4/8/8/64), not
  loosened; the plan step 7 (a) tripwire's drift-kick row expects `:drift_kick` and accepts `_dk_drift`; the DK
  near-exact and exact-map testsets assert their BigFloat-256 reference (R1-6, FXR); WB's builds its reference with
  `_lattice_magnet(..., BigFloat)` inside `setprecision(256)`; FXR's R1-2 testset is a hold (four times the worst
  arm per case), honestly named; the R1-1 testset checks routes, value, central difference and complex step.
- Fingerprint (coordinator's compare logs, result/step9b_2026_12_09/probes/): the 172 moved arrays on 76e8c4a ->
  f2d68ff are bends, straight magnets with b0, the knob-b0 cases, the drift-kick cases and the fused whole_line; no
  solenoid, PTC finite-length element, drift or straight magnet without b0 moved; merged -> final 344 bitwise.
- The one `LatticeMagnet` construction site (`_lattice_magnet`) is where `BEND = :drift_kick` is set; no other code
  rebuilds the type from b0 (grep `LatticeMagnet{` in src/ext); `_body_step` keeps a method for the new value.
- FXCI: `_wait_or_kill` bounds a SIGTERM-ignoring launcher with a child in its own session (core.jl testset) and a
  launcher already gone with an orphan holding the pipe (R2-2: bounded at limit + grace); the kill set is the
  launcher's ppid tree read from /proc, never a process group, so the parallel driver's groups and other tests'
  launches are untouched; the worker's housekeeping flushes stdout every 5 s, so the seam's per-launch lines do move
  the log (a Julia stdout to a file is block-buffered: checked, `IOStream`, nothing written after 3 s without flush).
- `_available_cpus()`: Julia 1.12.4's libuv ("2.0.0-dev") `uv_available_parallelism` counts the affinity mask
  (sched_getaffinity) only: the library carries cgroup strings for memory (`memory.max`) and none for CPU
  (`cpu.max`, `cfs_quota`), so a cpuset is honoured and a CPU quota (a container's `--cpus`) is not; GitHub's hosted
  runners are 4-vCPU VMs, where both read 4. Julia's own `ccall(:jl_effective_threads, Cint, ())` (libjulia-internal
  carries `cpu.max` / `cpu.cfs_quota_us`) reads the mask too (4 under `taskset -c 0-3`, 128 unpinned) and would also
  honour a quota, if a containerised runner ever matters.
- `_side_by_side`: results in item order, each launch its own receipt and artifact directory (unchanged
  `run_ranks`), a lost `notify` impossible (the condition is re-tested with no yield before `wait`), an item
  heavier than the budget runs alone.
- CPU against CUDA on f2d68ff (class_gpu.log, 2000 particles, 3 turns): R1-2's instance px 355.5 / 407 (R1's numbers),
  inside FXR's 32768; WB's 1e-5 rad sector bend z bitwise in both precisions (worst y 2 / 3; the Float32 violation
  of 147 gone); R1-3's straight quadrupole with b0 0.01 at order 4 px 6 / 7; the seam (a drift-kick body at 1e-6 rad
  with faces 0.05 and fint, order 4) 28 / 3; order-4 pure dipoles 13 to 38.5 (ESR-like, 0.1 and 0.3 rad in one step,
  0.1 rad per step). The contract's `status` reads failed on every Float32 row with no class violation: the
  pre-existing Float64-default tolerances WB's report already proposed as a row.
- R1-3, R1-4, R1-6 as FXR landed them: rows and near-exact cases present (Contracts.jl FXR block, WB testset's two
  cases), the theory sentence corrected (but see R2-6 for the paragraph FXR added), the 256-bit assertions present.
- R1-7 (cost) not re-measured: FXR changed no kernel (its register table: equal to c9d57f8's); R1's per-turn numbers
  stand for the owner's question.

## What I could not check

- The full gate (the coordinator's; it is red on 62b5b1c, R2-7), any `only=` run, the AVX2 arm, CI.
- CI run 522's actual mechanism (FXCI could not reproduce it either; its worker log would discriminate).
- `_wait_or_kill` off Linux; on a cgroup-quota runner.
- The cost of the rewritten kernels (R1-7 measured it; no kernel changed since).
- Device IR inspection (`@device_code`) of every branch: only the kernels my class runs compiled (orders 2 and 4,
  the curved potential, faces, both precisions, a skew gradient, a sextupole).
- Parameter derivatives through other AD types (TPSA/GTPSA): none in the package's dependencies.

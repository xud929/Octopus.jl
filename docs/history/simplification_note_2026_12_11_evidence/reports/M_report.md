# Unit M report: the measurements of the simplification note (2026-12-11)

Tree **634d7d3** (the worktree `.claude/worktrees/agent-aebc18b9cdddd166b`, HEAD verified `634d7d3c39...`, unchanged:
no tracked file edited, nothing committed). Every Julia run through `result/simplification_note_2026_12_11/bin/jl-M`
(its own depot), Julia 1.12.4, RTX 4500 Ada; probes in `/tmp/claude-octopus-sn/M/probes/`, outputs in
`/tmp/claude-octopus-sn/M/out/`, each output's first lines its command, its environment and the tree; runner
`/tmp/claude-octopus-sn/M/run.sh`. Every CUDA run held `/tmp/claude-octopus-sn/gpu.lock` (`OCTOPUS_TRIAGE_GPU_LOCK`), so
no two of my CUDA runs overlapped and a timed CUDA run never waited inside its timer. Distances are the triage's: ulps of
the coordinate's scale in T (max |reference| over the beam), worst coordinate named; C_A = 64, X_C = 1024, the triage's
`classify` unchanged. Particle counts from `_contract_default_initial_rep(N, T)` at the triage's RNG point; N = 2000
(the gate's) unless stated; turns the class's (3) unless stated. The probe-only methods (type piracy on
`LinearAlgebra`, `SpecialFunctions` and a few Octopus internals) live in `probes/m_common.jl` and are installed by name
in each probe that needs them; nothing under `src/` changed.

## Summary per item

- **M1 (required): done.** A 256-bit route for the strong beams needs THREE seams, not two:
  `eigvals(::Symmetric{BigFloat})` (only the 6x6 covariance's PSD check at construction; the kernel diagonalizes the 2x2
  position block in closed form already), `erfcx(::Complex{BigFloat})`, and `_near_round_conditioning_factor`, which
  refuses BigFloat by name (`strong_beam.jl:1859`). A 256-bit Faddeeva function (Taylor series at adaptive precision
  below abs(z) = 14.08, asymptotic series above) agrees with the 1024-bit series to 2^-256 and across its switch to
  2^-274; 26 of 27 strong-beam instances then get a verified 256-bit reference (the composed line needs M3's seams too;
  with them it has one). **Answer (8):** in Float64 the host's erfcx is 4 to 33 ulps from exact on the elliptic family
  (<= 0.41 C_A max(envX,1)), the device's Weideman 229 to 1345 (2.5 to 17 C_A); on the near-round family (eta 3e-4 to
  0.01 and the round-at-IP beams away from the IP) BOTH are 134 to 1030 ulps from exact (1.6 to 11.7 C_A), the near-round
  switch's balanced error, which no Faddeeva algorithm removes; in Float32 every algorithm fits everywhere (<= 0.34 C_A).
  Weideman on both backends brings CPU-CUDA from 228-1332 to 2-10 ulps on the elliptic family but leaves its distance
  from exact. BBSCL's table emulates in ~40 lines: as good as erfcx in Float32, 1e7 to 1e8 eps off in Float64.
- **M2: done (measured).** One seam serves every drawing kind: every per-turn draw goes through
  `octopus_normal(..., T)`; in BigFloat, draw in the shadowed arm's type and widen exactly (plus the preflight's
  pass-through). The four drawing rows then read 1.4 to 4.5 ulps from exact on both backends (all A).
- **M3: done (prototyped and measured), the last row too.** The runtime RF rows (a builder in BigFloat, minutes), the
  turn-table cavity (two seams: the table's byte digest at construction and again at compile), the particle-tune Linear6D
  (one refusal by name) and the composed line (all seams together): every row A. With M1 to M3, all 266 instances have a
  256-bit reference. Found on the way: **a Float32 row's reference runs the Float64 literals, not the Float32 instance's
  parameters** (case L, Float32, 20 turns: 199 against 107 ulps).
- **M4 (required): done.** Case L at 4, 8, 16, 32 cells x 1, 3, 10, 20 turns, both precisions (Float32 against both
  references): in the class's metric neither law fits (scatter x9 to x26, the coordinates' scale dips); in a steady
  scale **d = 3.2 sqrt(P) (Float64; 2.6 to 5.0) and 4.0 sqrt(P) (Float32; 2.2 to 8.8)**, a random walk. CPU-CUDA tracks
  envT everywhere (<= 1.6 x); the exact check C_A max(envX,1) fails at 8 (Float64) / 10 (Float32) of 16 points because
  envX stays 1.6 to 4.7. The fingerprint's `whole_line` is **70.0 / 59.6 (F64 CPU / CUDA) and 134 / 138 (F32)** ulps of
  z's scale from exact today (not 345 to 454), inside C_A max(envX_z = 3.65, 1) = 234.
- **M5: done, with the coordinator's lazy-envelope addition.** EAGER/LAZY summary in M5. The rule's cost is dominated by
  the 256-bit runs of the regime table's strong beams and lines; the kinds' class points cost seconds.

## M1. A 256-bit route for the strong beams

### The route: three seams, not two

`_cross_backend_in_precision(el, BigFloat)` on a strong beam fails at three places, each a probe-only method in
`m_common.jl` (`install_strong_route()`):

1. **`eigvals(::Symmetric{BigFloat})`**: its only strong-beam reader is the PSD check of `_validated_covariance`
   (`src/elements/strong_beam.jl:2345`), run on the 6x6 covariance `gaussian_strong_beam_covariance` builds and on its
   4x4 transverse and 2x2 longitudinal inputs, a minimum eigenvalue against `-100 eps(T) scale`. The kernel itself
   diagonalizes the 2x2 transverse position block in closed form (`strong_beam.jl:1725-1738` CPU,
   `src/track/strong_beam_track.jl:770-782` CUDA: `D = hypot(a - d, 2b)`, `theta = atan(2b, a - d)/2`,
   `lambda = (a + d +- D)/2`), generic in T already. The probe's method: cyclic Jacobi rotations in BigFloat (backward
   stable, a few eps(BigFloat) of the norm), any n. For `src/`, a check needing no eigen-solver at all is available:
   a Cholesky of `cov + tol I` (`LinearAlgebra.cholesky` is generic and runs in BigFloat) answers "PSD within tol".
2. **`erfcx(::Complex{BigFloat})`**: the CPU kick evaluates `faddeeva_w(z) = erfcx(-im z)` (`src/math/SpecialMath.jl:14`,
   called at `strong_beam.jl:2119`); the probe defines `erfcx(u::Complex{BigFloat}) = w(i u)` with the 256-bit w below.
3. **`_near_round_conditioning_factor(BigFloat)`** refuses every type but Float32/Float64 by name
   (`strong_beam.jl:1859-1862`; not named in the todo row, found on the way): the near-round switch's edges
   `outer = (8/3 C eps(T))^(1/4)` (`strong_beam.jl:1864-1867`). The probe gives BigFloat the Float64 factor 64, so at 256
   bits `outer = 1.3e-19`: the 256-bit run evaluates the exact Faddeeva difference for every eta above 1.3e-19 (every
   instance measured; the near-round series and its Float64-grade 17-term moments, `strong_beam.jl:1884-1894`, only
   below), and the near-axis series (`_use_elliptic_near_axis`, `rho^7 <= eps(T)/sqrt(eta)`) is unreached. So the
   reference is the exact physics map where the Float64/Float32 arms use the near-round series, the blend or the
   near-axis series: an arm's distance from it holds those series' truncation as well as its rounding (by their design
   balanced at the arm's eps).

### The 256-bit Faddeeva function (`m_common.jl`, `w_big`)

| region (Im z >= 0; Im z < 0 by w(z) = 2 e^{-z^2} - w(-z)) | formula | working precision and stop | checked |
|---|---|---|---|
| \|z\| < R_A(p) = sqrt((p + 30) ln 2) (14.08 at p = 256, 19.4 at 512) | Taylor: sum_n (i z)^n / Gamma(n/2 + 1) | p + ceil(log2(e) \|z\|^2 + 2 log2(\|z\| + 2)) + 40 bits (the terms peak near e^{\|z\|^2}, \|w\| >= 1/(sqrt(pi)(\|z\| + 1))); stop when n > 4\|z\|^2 + 20 (term ratio below 1/2) and the last two terms are below 2^-(p+20) of the sum; error after 200000 terms | against the 1024-bit series of `faddeeva_vs_exact.jl` on its 2508 points (x, y in [0, 14]): max relative difference 8.25e-78 = 2^-256.1 (the final rounding to 256 bits) |
| \|z\| >= R_A(p) | asymptotic: i/(sqrt(pi) z) sum_m (2m-1)!!/(2 z^2)^m | p + 32 bits; stop when a term is below 2^-(p+20) of the sum (its smallest term ~ sqrt(2) e^{-\|z\|^2} <= 2^-(p+29) there); error if the terms grow first; the omitted Stokes term 2 S e^{-z^2} is at most of order e^{-\|z\|^2} relative (S = 1/2 on the real axis, e^{-x^2} <= 2^-(p+30)) | against the adaptive series across R_A (\|z\| 14.08 to 22, arg 0 to pi/2, 84 points): max relative difference 2.46e-83 = 2^-274.4 |

The triage's own checks pass on every strong-beam instance with it (the leaves all BigFloat, the 2^-180 nudge moving the
output by 1e-52 to 1e-55 relative, the 512-bit run within 1e-76 to 5e-76 of scale): the function follows the working
precision, so the 512-bit check exercises it at 512 bits.

Cost of one call at 256 bits (`m1_faddeeva_check.jl`, out `m1_faddeeva_check.out`, pinned 32-39, one thread, median of
7, rerun with the final `m_common.jl`): series 140 us at abs(z) = 0.1, 313 us at 1, 616 to 968 us at 3 to 5, 1.6 ms at 8,
2.2 ms at 10, 3.0 ms at 12, 4.0 ms at 14; asymptotic 394 us at 14.1, 193 us at 20, 104 us at 50, 47 us at 1e3, 26 us at
1e6. The series near abs(z) = 14 is the slow part; a continued fraction there would cut it (not tried).

Floors of the reference (the experiences rule "as exact as the series inside the kernel"):
- `_round_gaussian_hessian`'s 7-term series for u = r^2/(2 sigma^2) < 0.01 (`strong_beam.jl:1811`) is Float64-grade in
  BigFloat: truncation <= u^7/8! = 2.5e-19 relative of phi there, the Hessian term of pz on a round beam: below 0.002
  ulps of Float64.
- `SQRTPI`, `SQRT2` (`src/constants/Constants.jl:29, 32`) are Float64 literals: the reference evaluates the kernel's
  problem with those constants (a 1e-16 relative change of the problem, shared by every arm and by the reference, so
  invisible to the distance: <= 0.5 ulp of the kick in Float64, not of the coordinate).
- The 512-bit check cannot see a Float64-grade series shared by both runs (it re-evaluates the same series); the two
  above are the only ones the strong-beam path reaches in BigFloat (the near-round moments and the near-axis series are
  unreached, item 3).

### Answer (8): each algorithm's distance from exact on every strong-beam instance

From the table (`m1_measure.jl`, `m1_table.py`, out `m1_n2000.out`, `m1_table.md`; N = 2000, the class's 3 turns, tree
634d7d3): 27 strong-beam instances (the two kinds' class points, their two new examples, 22 regime rows, the composed
line), both precisions; each arm's distance from the 256-bit result over C_A max(envX, 1) (envX 1.0 to 3.9 here, so
C_A max(envX, 1) = 64 to 250 ulps). Four algorithms: the host's `erfcx` (CPU arm as written), the device's N = 32
Weideman (CUDA arm), the same Weideman run on the host (CPU arm through the probe's switch: it reproduces the CUDA
arm's distance to a few percent on every elliptic row, so the device's distance is its algorithm's, not its
arithmetic's), and BBSCL's table (CPU arm). 20 of the 27 instances evaluate w(z) in their 256-bit run (the round beams
and the round class points do not).

Three families, and the answer differs by family:

| family (instances) | Float64: host erfcx | Float64: Weideman (device; host) | Float32: every algorithm |
|---|---|---|---|
| elliptic, eta ~ 0.98 (the 110 x 12 um beam: `strong beam elliptic`, `... chromatic`, `... exact`; the two new examples; the two cuda.jl lines) | 4.1 to 32.5 ulps, **0.06 to 0.41 C_A max(envX,1): fits** | 229 to 1345 ulps, **2.5 to 17.2 C_A max(envX,1): does not fit** (host run: 229 to 1305, 2.5 to 16.7) | 2.1 to 26.9 ulps, <= 0.34: fits |
| nearly round where the kernel evaluates, the Faddeeva difference's branch (eta 3e-4 blend to 0.01+; the round-at-IP beams away from the IP: alpha, x-py, 3 slices) | 134 to 1029 ulps, **1.55 to 11.7: does not fit** | 170 to 856 ulps, **1.95 to 9.8: does not fit** | 4.2 to 5.9 ulps, <= 0.07: fits |
| round-at-IP beta (F-118) (eta far from 0 away from the IP) | 22.5, 0.27: fits | 19.6 / 22.5, 0.22 / 0.27: fits | 4.7: fits |
| elliptic beam at x_offset 1 cm | 175 x, 2.74 (both arms equal: the translation's `x + dx - dx`, item 5, not the Faddeeva) | 175 x, 2.74 | 173 x, 2.71: B on every algorithm |

So: **in Float64 the host's erfcx alone (both backends one algorithm) would fit C_A on the elliptic family, the
device's Weideman alone would not (5.0 x on the suite's elliptic beam, 17.2 x on the two-beam line); in the near-round
family neither fits** (both 140 to 1030 ulps from exact, both backends: a B by the triage's rule, the near-round switch's
balanced error in Float64 at C_BE = 64, which no Faddeeva algorithm removes: the host's 63-eps erfcx is amplified there
as much as the device's 1393-eps Weideman, e.g. eta 5e-4: 791 against 754). **In Float32 every algorithm fits on every
instance** (largest 0.34, the two-beam line's CUDA arm), the near-round series covering eta up to its Float32 edge.
The erfcx route is not available on the device as written (`erfcx` is openspecfun's C library); "one algorithm on both
backends" means Weideman on both, or a device port of erfcx's algorithm.

CPU-CUDA with one algorithm on both (Weideman on the host too; `m1_one_algorithm.jl`, out `m1_one_algorithm.out`):
the elliptic family
(Float64) 228 to 1332 ulps as it stands, **2 to 10 with Weideman on both** (40.3 on the two-beam line); the near-round
family 246 to 1000 as it stands, 19 to 125 with Weideman on both (envT there 169 to 1216, so within 32 max(envT,1) either
way); Float32 2 to 23 as it stands, 2 to 20 on both. One algorithm removes the CPU-CUDA difference, not the distance from
exact (above: 2.5 to 17 C_A for Weideman in Float64).

**BBSCL's tabulated Faddeeva** (errf.cu GWERF: 9 Taylor coefficients of the 0.1-grid node below z for x <= 6, y <= 5,
a 3-pole rational form outside) emulates in about 40 lines (`m_common.jl`, `bbscl_w`; the table built from the exact w
rounded to T, BBSCL builds it with WWERF in its `real`). Its w(z) against the 256-bit w (`m1_faddeeva_check.out`):

| set | T | host erfcx max / median / 99 % (eps) | device Weideman | BBSCL table |
|---|---|---|---|---|
| grid x, y in [0, 14], 2508 points | Float64 | 62.6 / 0.57 / 36.7 | 1393 / 0.55 / 1292 | 8.2e7 / 3.8e5 / 2.5e7 |
| grid | Float32 | 2.62 / 0.22 / 1.90 | 3.34 / 0.54 / 1.64 | 2.86 / 0.63 / 2.06 |
| ring abs(z) in [6, 40], 248 points | Float64 | 59.4 / 0.86 / 46.4 | 1356 / 0.64 / 1273 | 1.8e7 / 3.8e5 / 1.7e7 |
| ring | Float32 | 1.79 / 0.24 / 1.46 | 1.49 / 0.51 / 1.37 | 2.70 / 0.65 / 2.40 |

and the Bassetti-Erskine kick of the 110 x 12 um fixture (41 x 41 points to 10 sigma, ulps of the kick's scale from the
256-bit kick): Float64 erfcx Kx 10.5 / Ky 3.5, Weideman 560 / 244, BBSCL 1.08e7 / 4.85e6; Float32 erfcx 2.25 / 1.71,
Weideman 6.43 / 4.29, BBSCL 2.25 / 1.39. On the instances: BBSCL's table is 6.5e5 to 5.4e8 ulps from exact in
Float64 (7.4e3 to 6.2e6 C_A max(envX,1)) and equal to the host arm in Float32 (<= 0.09 C_A, the x_offset row's 2.71 aside). **A
Float32-grade algorithm**: as good as erfcx in Float32 (better than Weideman there), unusable in Float64 (its 8th-order
Taylor step of 0.1 truncates near 1e-9 to 1e-8 relative, and its 3-pole outer form near 1e-7). Its device cost was not
measured.

**The time of one 256-bit run** (warm unless the instance's first precision; N = 2000, 3 turns, 8 threads pinned
32-39 with other probes on other cores; the 4-thread gate setting at N = 400 and 2000 is M5's): the elliptic beam
1.9 to 2.5 s; the near-round rows 2.9 to 11 s; the round-at-IP rows 4 to 23 s (3 slices: 17 to 23 s; its eight envX
runs 136 to 159 s); round beams 0.14 to 0.56 s warm (no w(z)); a first run of an instance includes its BigFloat compile (2.5 to 6.5 s on the first precision). The w(z) calls dominate: 12000 per elliptic run (2 per
particle per turn), 36000 for the 3-slice new example; the series near abs(z) = 14 costs 4 ms per call.

### Every strong-beam instance (`m1_table.md`, from `m1_n2000.out`; distances in ulps of scale with their ratio to C_A max(envX,1); the 256-bit timings at 8 threads, the first precision's run of an instance including its compile)

| instance | T | turns | class bound | CPU (host erfcx) from exact | CUDA (Weideman N=32) from exact | CPU with Weideman | CPU with BBSCL table | CPU-CUDA | envT | envX | category | w(z) calls in the 256-bit run (series/asymptotic, max abs z) | 256-bit run (s) | 8 envX runs (s) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| gaussian_strong_beam | Float64 | 3 | 64 | 5.47 x (0.0741 x C_A max(envX,1)) | 6.24 x (0.0744 x C_A max(envX,1)) | 5.47 x (0.0741 x C_A max(envX,1)) | 5.47 x (0.0741 x C_A max(envX,1)) | 6 x | 8.5 y | 1.83 pz | A | 0/0, 0 | 6.54 | 4.89 |
| gaussian_strong_beam | Float32 | 3 | 32 | 5.74 px (0.0838 x C_A max(envX,1)) | 5.87 x (0.0854 x C_A max(envX,1)) | 5.74 px (0.0838 x C_A max(envX,1)) | 5.74 px (0.0838 x C_A max(envX,1)) | 6 py | 10 x | 1.83 pz | A | 0/0, 0 | 0.56 | 4.31 |
| thin_strong_beam | Float64 | 3 | 32 | 4.85 py (0.0647 x C_A max(envX,1)) | 5.46 px (0.0728 x C_A max(envX,1)) | 4.85 py (0.0647 x C_A max(envX,1)) | 4.85 py (0.0647 x C_A max(envX,1)) | 4 x | 6 x | 2.17 x | A | 0/0, 0 | 0.20 | 1.18 |
| thin_strong_beam | Float32 | 3 | 32 | 4.8 px (0.0639 x C_A max(envX,1)) | 5.34 px (0.0711 x C_A max(envX,1)) | 4.8 px (0.0639 x C_A max(envX,1)) | 4.8 px (0.0639 x C_A max(envX,1)) | 4 x | 6 x | 2.17 x | A | 0/0, 0 | 0.15 | 1.43 |
| new example: gaussian_strong_beam | Float64 | 3 | 4096 | 4.11 y (0.064 x C_A max(envX,1)) | 229 px (3.06 x C_A max(envX,1)) | 229 px (3.07 x C_A max(envX,1)) | 1.05e+06 px (1.41e+04 x C_A max(envX,1)) | 228 px | 4 px | 1.17 px | F | 36000/0, 5.99 | 7.15 | 54.93 |
| new example: gaussian_strong_beam | Float32 | 3 | 64 | 5.92 y (0.0921 x C_A max(envX,1)) | 5.92 y (0.0921 x C_A max(envX,1)) | 5.92 y (0.0921 x C_A max(envX,1)) | 5.92 y (0.0921 x C_A max(envX,1)) | 3 px | 3 px | 1.17 px | F | 36000/0, 5.99 | 6.56 | 52.47 |
| new example: thin_strong_beam | Float64 | 3 | 4096 | 4.95 py (0.0773 x C_A max(envX,1)) | 229 px (3.07 x C_A max(envX,1)) | 229 px (3.07 x C_A max(envX,1)) | 1.18e+06 px (1.58e+04 x C_A max(envX,1)) | 231 px | 6 py | 1.17 px | F | 12000/0, 5.96 | 2.21 | 17.71 |
| new example: thin_strong_beam | Float32 | 3 | 64 | 2.12 pz (0.0332 x C_A max(envX,1)) | 5.55 py (0.0867 x C_A max(envX,1)) | 5.92 py (0.0925 x C_A max(envX,1)) | 2.12 pz (0.0332 x C_A max(envX,1)) | 5.75 py | 3 px | 1.17 px | F | 12000/0, 5.96 | 2.30 | 17.68 |
| strong beam chromatic | Float64 | 3 | 32 | 5.23 px (0.0696 x C_A max(envX,1)) | 5.23 px (0.0696 x C_A max(envX,1)) | 5.23 px (0.0696 x C_A max(envX,1)) | 5.23 px (0.0696 x C_A max(envX,1)) | 4 x | 6 x | 2.17 x | A | 0/0, 0 | 2.50 | 1.58 |
| strong beam chromatic | Float32 | 3 | 32 | 5.67 px (0.0755 x C_A max(envX,1)) | 4.85 py (0.0647 x C_A max(envX,1)) | 5.67 px (0.0755 x C_A max(envX,1)) | 5.67 px (0.0755 x C_A max(envX,1)) | 4 x | 7 x | 2.17 x | A | 0/0, 0 | 0.26 | 1.67 |
| strong beam chromatic, 3 slices | Float64 | 3 | 64 | 7.22 x (0.0848 x C_A max(envX,1)) | 7.93 x (0.0848 x C_A max(envX,1)) | 7.22 x (0.0848 x C_A max(envX,1)) | 7.22 x (0.0848 x C_A max(envX,1)) | 6 x | 12 x | 2.06 x | A | 0/0, 0 | 0.51 | 4.08 |
| strong beam chromatic, 3 slices | Float32 | 3 | 32 | 7.52 x (0.0809 x C_A max(envX,1)) | 7.1 y (0.0762 x C_A max(envX,1)) | 7.52 x (0.0809 x C_A max(envX,1)) | 7.52 x (0.0809 x C_A max(envX,1)) | 7 x | 11 x | 2.06 x | A | 0/0, 0 | 0.51 | 3.87 |
| strong beam elliptic chromatic | Float64 | 3 | 4096 | 12 px (0.13 x C_A max(envX,1)) | 607 px (5.02 x C_A max(envX,1)) | 607 px (5.02 x C_A max(envX,1)) | 2.52e+06 px (2.08e+04 x C_A max(envX,1)) | 608 px | 12 px | 1.89 px | F | 12000/0, 4.74 | 1.92 | 15.15 |
| strong beam elliptic chromatic | Float32 | 3 | 64 | 5.53 px (0.0458 x C_A max(envX,1)) | 12.4 px (0.103 x C_A max(envX,1)) | 13 px (0.125 x C_A max(envX,1)) | 5.53 px (0.0458 x C_A max(envX,1)) | 12 px | 5 px | 1.89 px | F | 12000/0, 4.74 | 2.05 | 16.05 |
| strong beam exact | Float64 | 3 | 32 | 6.08 px (0.081 x C_A max(envX,1)) | 5.08 px (0.0677 x C_A max(envX,1)) | 6.08 px (0.081 x C_A max(envX,1)) | 6.08 px (0.081 x C_A max(envX,1)) | 4 x | 7 x | 2.17 x | A | 0/0, 0 | 3.53 | 1.59 |
| strong beam exact | Float32 | 3 | 32 | 5.45 px (0.0726 x C_A max(envX,1)) | 5.35 px (0.0713 x C_A max(envX,1)) | 5.45 px (0.0726 x C_A max(envX,1)) | 5.45 px (0.0726 x C_A max(envX,1)) | 4 x | 6 x | 2.17 x | A | 0/0, 0 | 0.16 | 1.74 |
| strong beam elliptic | Float64 | 3 | 4096 | 8.89 px (0.0959 x C_A max(envX,1)) | 605 px (5.01 x C_A max(envX,1)) | 605 px (5.01 x C_A max(envX,1)) | 2.52e+06 px (2.08e+04 x C_A max(envX,1)) | 606 px | 12 px | 1.89 px | F | 12000/0, 4.74 | 2.03 | 15.77 |
| strong beam elliptic | Float32 | 3 | 64 | 5.58 px (0.0462 x C_A max(envX,1)) | 12.5 px (0.104 x C_A max(envX,1)) | 13.1 px (0.123 x C_A max(envX,1)) | 5.58 px (0.0462 x C_A max(envX,1)) | 12 px | 5 px | 1.89 px | F | 12000/0, 4.74 | 1.94 | 15.79 |
| strong beam elliptic exact | Float64 | 3 | 4096 | 9.8 px (0.107 x C_A max(envX,1)) | 605 px (5.01 x C_A max(envX,1)) | 605 px (5.01 x C_A max(envX,1)) | 2.52e+06 px (2.08e+04 x C_A max(envX,1)) | 608 px | 11 px | 1.89 px | F | 12000/0, 4.74 | 2.46 | 16.02 |
| strong beam elliptic exact | Float32 | 3 | 64 | 5.53 px (0.0458 x C_A max(envX,1)) | 12.4 px (0.103 x C_A max(envX,1)) | 13 px (0.125 x C_A max(envX,1)) | 5.53 px (0.0458 x C_A max(envX,1)) | 12 px | 5 px | 1.89 px | F | 12000/0, 4.74 | 1.98 | 15.90 |
| strong beam round at IP, alpha (F-118) | Float64 | 3 | 8192 | 1029 px (11.7 x C_A max(envX,1)) | 774 py (9.21 x C_A max(envX,1)) | 771 py (9.17 x C_A max(envX,1)) | 3.72e+07 px (4.42e+05 x C_A max(envX,1)) | 1000 px | 1216 px | 1.37 px | F | 10890/1110, 124 | 12.71 | 101.24 |
| strong beam round at IP, alpha (F-118) | Float32 | 3 | 64 | 5.24 px (0.0598 x C_A max(envX,1)) | 5.18 px (0.0591 x C_A max(envX,1)) | 5.24 px (0.0598 x C_A max(envX,1)) | 5.24 px (0.0598 x C_A max(envX,1)) | 2 px | 6 py | 1.37 px | F | 10890/1110, 125 | 13.43 | 103.22 |
| strong beam round at IP, beta (F-118) | Float64 | 3 | 8192 | 22.5 py (0.267 x C_A max(envX,1)) | 19.6 px (0.224 x C_A max(envX,1)) | 22.5 py (0.267 x C_A max(envX,1)) | 645695 px (7.4e+03 x C_A max(envX,1)) | 14 py | 21.5 px | 1.36 px | A | 3270/8730, 5.22e+03 | 4.01 | 32.84 |
| strong beam round at IP, beta (F-118) | Float32 | 3 | 64 | 4.7 px (0.0539 x C_A max(envX,1)) | 4.7 px (0.0539 x C_A max(envX,1)) | 4.7 px (0.0539 x C_A max(envX,1)) | 4.7 px (0.0539 x C_A max(envX,1)) | 2 px | 6 px | 1.36 px | A | 3270/8730, 5.23e+03 | 4.11 | 32.84 |
| strong beam round at IP, x-py (F-118) | Float64 | 3 | 8192 | 767 py (9.12 x C_A max(envX,1)) | 572 px (6.55 x C_A max(envX,1)) | 608 px (6.96 x C_A max(envX,1)) | 4.78e+07 py (5.68e+05 x C_A max(envX,1)) | 763 py | 870 py | 1.36 px | F | 4683/7317, 161 | 7.62 | 37.80 |
| strong beam round at IP, x-py (F-118) | Float32 | 3 | 64 | 5.56 px (0.0637 x C_A max(envX,1)) | 5.85 px (0.067 x C_A max(envX,1)) | 5.56 px (0.0637 x C_A max(envX,1)) | 5.56 px (0.0637 x C_A max(envX,1)) | 5 px | 6 px | 1.36 px | F | 4683/7317, 161 | 4.71 | 38.38 |
| strong beam near round, eta 0.002 | Float64 | 3 | 8192 | 343 px (3.93 x C_A max(envX,1)) | 796 px (9.13 x C_A max(envX,1)) | 806 px (9.24 x C_A max(envX,1)) | 4.76e+07 px (5.46e+05 x C_A max(envX,1)) | 938 px | 633 px | 1.36 px | F | 10857/1143, 14.2 | 10.45 | 84.58 |
| strong beam near round, eta 0.002 | Float32 | 3 | 64 | 4.29 px (0.0492 x C_A max(envX,1)) | 5.24 px (0.06 x C_A max(envX,1)) | 4.29 px (0.0492 x C_A max(envX,1)) | 4.29 px (0.0492 x C_A max(envX,1)) | 2 px | 5 px | 1.36 px | F | 10857/1143, 14.2 | 11.14 | 85.96 |
| strong beam near round at the 0.01 eta edge | Float64 | 3 | 8192 | 141 py (1.69 x C_A max(envX,1)) | 721 px (8.33 x C_A max(envX,1)) | 759 px (8.77 x C_A max(envX,1)) | 3.29e+07 py (3.93e+05 x C_A max(envX,1)) | 744 px | 169 px | 1.35 px | F | 12000/0, 6.35 | 4.03 | 33.28 |
| strong beam near round at the 0.01 eta edge | Float32 | 3 | 64 | 5.63 px (0.065 x C_A max(envX,1)) | 4.87 px (0.0563 x C_A max(envX,1)) | 5.63 px (0.065 x C_A max(envX,1)) | 5.63 px (0.065 x C_A max(envX,1)) | 2 px | 6 px | 1.35 px | F | 12000/0, 6.35 | 4.24 | 33.52 |
| strong beam near round beyond the 0.01 eta edge | Float64 | 3 | 4096 | 134 px (1.55 x C_A max(envX,1)) | 767 px (8.86 x C_A max(envX,1)) | 816 px (9.43 x C_A max(envX,1)) | 3.29e+07 py (3.93e+05 x C_A max(envX,1)) | 818 px | 172 px | 1.35 px | F | 12000/0, 6.35 | 4.36 | 35.27 |
| strong beam near round beyond the 0.01 eta edge | Float32 | 3 | 64 | 5.48 px (0.0633 x C_A max(envX,1)) | 5.02 px (0.058 x C_A max(envX,1)) | 5.48 px (0.0633 x C_A max(envX,1)) | 5.48 px (0.0633 x C_A max(envX,1)) | 2 px | 6 px | 1.35 px | F | 12000/0, 6.35 | 4.35 | 34.82 |
| strong beam near round, eta 0.001 | Float64 | 3 | 8192 | 597 px (6.84 x C_A max(envX,1)) | 789 px (9.04 x C_A max(envX,1)) | 802 px (9.19 x C_A max(envX,1)) | 1.38e+07 px (1.59e+05 x C_A max(envX,1)) | 685 px | 800 px | 1.36 px | F | 5781/6219, 20.2 | 5.22 | 40.41 |
| strong beam near round, eta 0.001 | Float32 | 3 | 64 | 5.88 px (0.0673 x C_A max(envX,1)) | 5.45 px (0.0624 x C_A max(envX,1)) | 5.88 px (0.0673 x C_A max(envX,1)) | 5.88 px (0.0673 x C_A max(envX,1)) | 2 px | 5 px | 1.36 px | F | 5781/6219, 20.2 | 5.17 | 41.59 |
| strong beam near round, eta 5e-4 | Float64 | 3 | 8192 | 791 px (9.05 x C_A max(envX,1)) | 754 py (8.96 x C_A max(envX,1)) | 750 py (8.92 x C_A max(envX,1)) | 5.43e+08 px (6.22e+06 x C_A max(envX,1)) | 811 px | 766 px | 1.36 px | F | 3750/8250, 28.5 | 3.73 | 29.18 |
| strong beam near round, eta 5e-4 | Float32 | 3 | 64 | 4.87 px (0.0558 x C_A max(envX,1)) | 4.19 px (0.048 x C_A max(envX,1)) | 4.87 px (0.0558 x C_A max(envX,1)) | 4.87 px (0.0558 x C_A max(envX,1)) | 2 px | 6 px | 1.36 px | F | 3750/8250, 28.5 | 3.69 | 28.79 |
| strong beam near round, eta 3e-4 (the series blend) | Float64 | 3 | 8192 | 252 px (2.88 x C_A max(envX,1)) | 170 px (1.95 x C_A max(envX,1)) | 171 px (1.96 x C_A max(envX,1)) | 1.08e+07 px (1.24e+05 x C_A max(envX,1)) | 246 px | 244 px | 1.36 px | F | 2790/9210, 36.8 | 2.85 | 23.09 |
| strong beam near round, eta 3e-4 (the series blend) | Float32 | 3 | 64 | 5.17 px (0.0592 x C_A max(envX,1)) | 4.68 px (0.0536 x C_A max(envX,1)) | 5.17 px (0.0592 x C_A max(envX,1)) | 5.17 px (0.0592 x C_A max(envX,1)) | 2 px | 6 px | 1.36 px | F | 2790/9210, 36.8 | 3.06 | 23.28 |
| strong beam near round, eta 0.002, exact drift | Float64 | 3 | 8192 | 401 px (4.59 x C_A max(envX,1)) | 796 px (9.13 x C_A max(envX,1)) | 856 px (9.81 x C_A max(envX,1)) | 4.76e+07 px (5.46e+05 x C_A max(envX,1)) | 740 px | 548 px | 1.36 px | F | 10857/1143, 14.2 | 10.89 | 84.07 |
| strong beam near round, eta 0.002, exact drift | Float32 | 3 | 64 | 4.82 px (0.0553 x C_A max(envX,1)) | 4.68 px (0.0537 x C_A max(envX,1)) | 4.82 px (0.0553 x C_A max(envX,1)) | 4.82 px (0.0553 x C_A max(envX,1)) | 2 px | 5 px | 1.36 px | F | 10857/1143, 14.2 | 10.54 | 81.92 |
| strong beam near round, eta 0.002, chromatic drift | Float64 | 3 | 8192 | 410 px (4.7 x C_A max(envX,1)) | 823 px (9.44 x C_A max(envX,1)) | 814 px (9.33 x C_A max(envX,1)) | 4.76e+07 px (5.46e+05 x C_A max(envX,1)) | 787 px | 492 px | 1.36 px | F | 10857/1143, 14.2 | 10.72 | 83.92 |
| strong beam near round, eta 0.002, chromatic drift | Float32 | 3 | 64 | 4.82 px (0.0553 x C_A max(envX,1)) | 4.68 px (0.0537 x C_A max(envX,1)) | 4.82 px (0.0553 x C_A max(envX,1)) | 4.82 px (0.0553 x C_A max(envX,1)) | 2 px | 5 px | 1.36 px | F | 10857/1143, 14.2 | 10.91 | 84.49 |
| strong beam round at IP, 3 slices (F-118) | Float64 | 3 | 8192 | 218 px (2.48 x C_A max(envX,1)) | 312 py (3.7 x C_A max(envX,1)) | 325 py (3.86 x C_A max(envX,1)) | 4.62e+07 py (5.5e+05 x C_A max(envX,1)) | 318 py | 174 py | 1.37 px | F | 26527/9473, 330 | 22.66 | 159.42 |
| strong beam round at IP, 3 slices (F-118) | Float32 | 3 | 64 | 4.33 y (0.0663 x C_A max(envX,1)) | 4.33 y (0.0663 x C_A max(envX,1)) | 4.33 y (0.0663 x C_A max(envX,1)) | 4.33 y (0.0663 x C_A max(envX,1)) | 3 px | 4 px | 1.37 px | F | 26527/9473, 330 | 17.06 | 135.68 |
| a round strong beam between drifts (cuda.jl sub-line) | Float64 | 3 | 16 | 3.52 x (0.0438 x C_A max(envX,1)) | 4.12 x (0.0438 x C_A max(envX,1)) | 3.52 x (0.0438 x C_A max(envX,1)) | 3.52 x (0.0438 x C_A max(envX,1)) | 3 x | 5 x | 2.75 px | A | 0/0, 0 | 2.18 | 1.70 |
| a round strong beam between drifts (cuda.jl sub-line) | Float32 | 3 | 16 | 4.1 x (0.0361 x C_A max(envX,1)) | 4.1 x (0.0361 x C_A max(envX,1)) | 4.1 x (0.0361 x C_A max(envX,1)) | 4.1 x (0.0361 x C_A max(envX,1)) | 3 x | 4 x | 2.75 px | A | 0/0, 0 | 0.14 | 1.85 |
| an elliptic strong beam between drifts, misaligned (cuda.jl sub-line) | Float64 | 3 | 4096 | 13.4 py (0.0757 x C_A max(envX,1)) | 627 py (2.52 x C_A max(envX,1)) | 631 py (2.53 x C_A max(envX,1)) | 1.21e+06 py (1.21e+04 x C_A max(envX,1)) | 630 py | 17.5 py | 3.9 py | F | 10479/1521, 28.2 | 6.69 | 31.27 |
| an elliptic strong beam between drifts, misaligned (cuda.jl sub-line) | Float32 | 3 | 128 | 2.59 py (0.0393 x C_A max(envX,1)) | 17.1 py (0.083 x C_A max(envX,1)) | 14.8 py (0.0673 x C_A max(envX,1)) | 3.34 py (0.0362 x C_A max(envX,1)) | 18.6 py | 5.88 py | 3.9 py | F | 10479/1521, 28.2 | 3.32 | 25.30 |
| two strong beams in one misaligned line (cuda.jl attribution) | Float64 | 3 | 8192 | 32.5 py (0.405 x C_A max(envX,1)) | 1345 py (17.2 x C_A max(envX,1)) | 1305 py (16.7 x C_A max(envX,1)) | 2.20e+06 y (3.44e+04 x C_A max(envX,1)) | 1332 py | 17.7 py | 1.25 py | F | 20538/3462, 28.9 | 8.09 | 38.16 |
| two strong beams in one misaligned line (cuda.jl attribution) | Float32 | 3 | 256 | 4.49 x (0.0596 x C_A max(envX,1)) | 26.9 py (0.336 x C_A max(envX,1)) | 25.5 py (0.318 x C_A max(envX,1)) | 4.16 y (0.065 x C_A max(envX,1)) | 22.9 py | 4 x | 1.25 py | F | 20538/3462, 28.9 | 5.90 | 36.80 |
| the backend-consistency script's composed line | Float64 | 3 | 4096 | - | - | - | - | 148 px | 33 x | - | A (draws) | 0/0, 0 | - | - |
| the backend-consistency script's composed line | Float32 | 3 | 256 | - | - | - | - | 34 x | 52 x | - | A (draws) | 0/0, 0 | - | - |
| elliptic strong beam at x_offset 1 cm | Float64 | 3 | 4096 | 175 x (2.74 x C_A max(envX,1)) | 175 x (2.74 x C_A max(envX,1)) | 175 x (2.74 x C_A max(envX,1)) | 151423 px (2.36e+03 x C_A max(envX,1)) | 3 px | 128 x | 1 py | B | 6000/6000, 65.3 | 5.96 | 27.71 |
| elliptic strong beam at x_offset 1 cm | Float32 | 3 | 1024 | 173 x (2.71 x C_A max(envX,1)) | 173 x (2.71 x C_A max(envX,1)) | 173 x (2.71 x C_A max(envX,1)) | 173 x (2.71 x C_A max(envX,1)) | 3 px | 128 x | 1 py | B | 6000/6000, 65.3 | 2.95 | 25.19 |

Float64: 20 instances whose 256-bit run evaluated w(z)
  host erfcx (CPU arm): largest distance / (C_A max(envX,1)) = 11.7 (strong beam round at IP, alpha (F-118)); beyond C_A on 12 of 20: strong beam round at IP, alpha (F-118); strong beam round at IP, x-py (F-118); strong beam near round, eta 0.002; strong beam near round at the 0.01 eta edge; strong beam near round beyond the 0.01 eta edge; strong beam near round, eta 0.001; strong beam near round, eta 5e-4; strong beam near round, eta 3e-4 (the series blend); strong beam near round, eta 0.002, exact drift; strong beam near round, eta 0.002, chromatic drift; strong beam round at IP, 3 slices (F-118); elliptic strong beam at x_offset 1 cm
  device Weideman (CUDA arm): largest distance / (C_A max(envX,1)) = 17.2 (two strong beams in one misaligned line (cuda.jl attribution)); beyond C_A on 19 of 20: new example: gaussian_strong_beam; new example: thin_strong_beam; strong beam elliptic chromatic; strong beam elliptic; strong beam elliptic exact; strong beam round at IP, alpha (F-118); strong beam round at IP, x-py (F-118); strong beam near round, eta 0.002; strong beam near round at the 0.01 eta edge; strong beam near round beyond the 0.01 eta edge; strong beam near round, eta 0.001; strong beam near round, eta 5e-4; strong beam near round, eta 3e-4 (the series blend); strong beam near round, eta 0.002, exact drift; strong beam near round, eta 0.002, chromatic drift; strong beam round at IP, 3 slices (F-118); an elliptic strong beam between drifts, misaligned (cuda.jl sub-line); two strong beams in one misaligned line (cuda.jl attribution); elliptic strong beam at x_offset 1 cm
  Weideman on the host (CPU arm): largest distance / (C_A max(envX,1)) = 16.7 (two strong beams in one misaligned line (cuda.jl attribution)); beyond C_A on 19 of 20: new example: gaussian_strong_beam; new example: thin_strong_beam; strong beam elliptic chromatic; strong beam elliptic; strong beam elliptic exact; strong beam round at IP, alpha (F-118); strong beam round at IP, x-py (F-118); strong beam near round, eta 0.002; strong beam near round at the 0.01 eta edge; strong beam near round beyond the 0.01 eta edge; strong beam near round, eta 0.001; strong beam near round, eta 5e-4; strong beam near round, eta 3e-4 (the series blend); strong beam near round, eta 0.002, exact drift; strong beam near round, eta 0.002, chromatic drift; strong beam round at IP, 3 slices (F-118); an elliptic strong beam between drifts, misaligned (cuda.jl sub-line); two strong beams in one misaligned line (cuda.jl attribution); elliptic strong beam at x_offset 1 cm
  BBSCL table on the host (CPU arm): largest distance / (C_A max(envX,1)) = 6.22e+06 (strong beam near round, eta 5e-4); beyond C_A on 20 of 20: new example: gaussian_strong_beam; new example: thin_strong_beam; strong beam elliptic chromatic; strong beam elliptic; strong beam elliptic exact; strong beam round at IP, alpha (F-118); strong beam round at IP, beta (F-118); strong beam round at IP, x-py (F-118); strong beam near round, eta 0.002; strong beam near round at the 0.01 eta edge; strong beam near round beyond the 0.01 eta edge; strong beam near round, eta 0.001; strong beam near round, eta 5e-4; strong beam near round, eta 3e-4 (the series blend); strong beam near round, eta 0.002, exact drift; strong beam near round, eta 0.002, chromatic drift; strong beam round at IP, 3 slices (F-118); an elliptic strong beam between drifts, misaligned (cuda.jl sub-line); two strong beams in one misaligned line (cuda.jl attribution); elliptic strong beam at x_offset 1 cm
Float32: 20 instances whose 256-bit run evaluated w(z)
  host erfcx (CPU arm): largest distance / (C_A max(envX,1)) = 2.71 (elliptic strong beam at x_offset 1 cm); beyond C_A on 1 of 20: elliptic strong beam at x_offset 1 cm
  device Weideman (CUDA arm): largest distance / (C_A max(envX,1)) = 2.71 (elliptic strong beam at x_offset 1 cm); beyond C_A on 1 of 20: elliptic strong beam at x_offset 1 cm
  Weideman on the host (CPU arm): largest distance / (C_A max(envX,1)) = 2.71 (elliptic strong beam at x_offset 1 cm); beyond C_A on 1 of 20: elliptic strong beam at x_offset 1 cm
  BBSCL table on the host (CPU arm): largest distance / (C_A max(envX,1)) = 2.71 (elliptic strong beam at x_offset 1 cm); beyond C_A on 1 of 20: elliptic strong beam at x_offset 1 cm

## M2. The drawing kinds

**The drawing instances** (tree 634d7d3; `m23_inventory.jl`, out `m23_inventory.out`: the triage's rule, CPU output at the
class's turns moves with the global seed, 64 particles, both precisions): `rf modulated` (WhiteNoise strength noise plus a
TurnTable phase), `crab modulated` (WhiteNoise phase noise plus a TurnTable strength), `radiation exciting`,
`radiation exciting in maps`, `the backend-consistency script's composed line`. No registered kind's class point and no
backlog row draws. (The fifth row is also blocked by the particle-tune refusal and the turn tables, M3.)

**Where the draw enters each kind** (every one through the counter RNG's `octopus_normal(seed, method, turn, rng_id,
particle_index, component, T)`, T the coordinates' or the element's type):

| kind | file:line | T |
|---|---|---|
| radiation element, `Radiation6DMap` (excitation on) | `src/elements/radiation.jl:593-598` | `typeof(x + px + y + py + z + pz)` |
| radiation element, `Diffusion6DMap` | `src/elements/radiation.jl:615-620` | same |
| `WhiteNoise` turn rule | `src/elements/turn_modulated.jl:1091` | the element's type |
| `PinkNoise` turn rule | `src/elements/turn_modulated.jl:1106` | the element's type |
| (not a per-turn draw) `SpectralNoise`, resolved to a table at compile | `src/elements/turn_modulated.jl:562, 565` | Float64 always |
| (not a tracked coordinate) BPM noise | `src/tasks/BPMObserver.jl:231-232` | Float64 always |

The type refusal: `_refuse_counter_draw_type` (`src/math/counter_rng.jl:489`, reached from `octopus_uniform01`'s generic
method, :534-536), and the draw preflight `_refuse_undrawable_counter_draws` (`src/track/phase6d_track.jl:445`, from the
`track!` routes and both task kinds) which refuses a BigFloat line holding a drawing element before the first turn.

**The route (one seam serves every kind):** while a 256-bit reference runs, a "shadow type" S (the arm's type) is set;
`octopus_normal(..., ::Type{BigFloat})` returns `BigFloat(octopus_normal(..., S))` (the Box-Muller pair computed in S,
exactly as the CPU arm computes it, then widened exactly), likewise `octopus_normal_pair` and `octopus_uniform01`; the
preflight lets a BigFloat line through while S is set. Prototype: `m_common.jl`, `install_draw_seam()` (four methods, 25
lines, probe-only piracy; in `src/` it would be a ScopedValue read by the BigFloat methods of the three draw functions,
plus the preflight's exception). The envX members use the same draws (the draw is keyed on turn, rng_id, particle
index and component, not on the coordinates), so envX is the exact map's conditioning with the draws held fixed.
Two more seams were needed for the turn tables these rows carry (M3, `rf modulated`).

**Measured** (`m2_measure.jl`, out `m2_n2000.out` and, after the turn-table seam, `m2_rfmod.out`; N = 2000, the class's
3 turns, both precisions; C_A = 64; distances in ulps of the coordinate's scale in T, worst coordinate):

| instance | T | CPU from exact | CUDA from exact | CPU-CUDA | envT | envX | category | CPU against a reference drawing the OTHER precision's numbers |
|---|---|---|---|---|---|---|---|---|
| rf modulated | Float64 | 4.54 pz (0.070 C_A max(envX,1)) | 4.54 pz | 1 pz | 3 z | 1.02 pz | A (leaf check: see below) | 165577 pz |
| rf modulated | Float32 | 4.15 pz (0.064) | 4.15 pz | 1 z | 2 z | 1.02 pz | A (leaf check) | 4.15 pz |
| crab modulated | Float64 | 1.36 px (0.021) | 1.36 px | 1 px | 2 px | 1.01 px | A (leaf check) | 51093 px |
| crab modulated | Float32 | 1.49 pz (0.023) | 1.49 pz | 1 px | 3 px | 1.01 px | A (leaf check) | 1.49 pz |
| radiation exciting | Float64 | 2.92 x (0.046) | 2.68 z | 2 x | 2 x | 0.997 x | A, 256-bit verified | 4.56e10 x |
| radiation exciting | Float32 | 2.40 x (0.038) | 2.45 x | 2 x | 2 x | 0.997 x | A, 256-bit verified | 92 pz |
| radiation exciting in maps | Float64 | 3.61 pz (0.056) | 3.61 pz | 3 x | 2 x | 0.452 z | A, 256-bit verified | 8.52e10 pz |
| radiation exciting in maps | Float32 | 3.68 py (0.058) | 3.19 x | 2 x | 2 x | 0.452 z | A, 256-bit verified | 34.2 x |
| composed line | both | with every M3 seam too: F64 53.6 x, F32 50.2 x (0.29 / 0.31) | F64 152 px, F32 55.1 x | 148 px / 34 x | 33 x / 52 x | 5.46 x | A | - |

With the seam every drawing row reads 1.4 to 4.5 ulps from exact on both backends (the kernel's rounding only); the
last column is the triage's old caveat made concrete: a reference drawing its own numbers in another precision sits
92 ulps of pz away for the Float32 radiation element (the triage's 2026-12-08 number) and 1e5 to 1e10 for a Float64
arm. The CUDA arm draws on the device (libdevice's `log`, `sqrt`, `cos`, `sin` differ from the host's on 13-15 % of
draws by 1-3 ulps, `src/track/Track.jl:230`): its distance from the CPU-draw reference holds that, and reads the same
as the CPU arm here (2.45 to 3.61 ulps), so it is below the kernel's own rounding on these rows. Not measured: a
reference consuming the device's own draws (it would need the device's draws copied to the host per turn).

**The leaf check** (`verify_reference!`, the triage's first of three checks) fails on `rf modulated` and `crab
modulated`: the rule's `sigma` stays Float64 inside the 256-bit line (`line[1].rule.strength.sigma`,
`line[1].rule.phase[1].sigma`), converted at use (`T(rule.sigma) * n`, `turn_modulated.jl:1093`), so the value is exact
in 256 bits; the 2^-180 nudge and the 512-bit check are not reached once the leaf check fails (the script records the
first failure). The same leaf class: `linear6d particle tunes`' `source.groups[1].source` (M3). For the note: the leaf
rule needs "a Float64 leaf converted exactly at use" allowed, or the widening has to convert rule parameters.

## M3. The other rows with no route

Inventory (`m23_inventory.jl`, out `m23_inventory.out`; 266 instances: kind 35, new example 15, regime 194, backlog 22;
a 256-bit build and run of 16 particles at the class's turns):

| route installed | Float64 | Float32 |
|---|---|---|
| as Octopus stands (634d7d3) | 230 of 266 | 230 of 266 |
| + the strong beams' route (M1) | 256 | 256 |
| + the draw seam (M2) | 259 | 259 |
| + the turn-table seams, the runtime-row builder, the particle-tune constructor (this section, prototypes, each measured below) | 266 | 266 |

The seven rows left after M1 and M2, each with its reason and route:

| row | reason (the message) | route | cost | measured with the route (N = 2000, 3 turns; CPU / CUDA from exact, envX) |
|---|---|---|---|---|
| rf bare, zero voltage, thin / thick; rf surveyed, zero voltage, thin / thick (runtime rows, 4 x 2 precisions) | Float64: `_cross_backend_regime_instances: BigFloat is no precision of the measurement point`; Float32: "a runtime row is built in its precision by its row from the Float64 literals; its BigFloat build would not carry the Float32 instance's inputs" | the row's own builder called with P = `_cross_backend_in_precision(., BigFloat)` (`compile_runtime(P(spec))`, `_attach_survey(op, 100.0)`): the literal problem, the convention every spec row's reference already follows (see the Float32 finding below) | prototyped in minutes (`m3_runtime_rows.jl`, out `m3_runtime_rows.out`; the builder reproduces each row bitwise) | bare thin: 0 / 0 (the identity), envX 1; bare thick: 3.21 y / 3.21 y (F64), 3.16 / 3.16 (F32), envX 1.19; surveyed thin: 3.53 z / 3.46 (F64), 3.83 / 3.75 (F32), envX 1.82; surveyed thick: 4.94 z / 4.94 (F64), 3.92 / 3.92 (F32), envX 1.82. All A, 256-bit verified, no non-BigFloat leaf |
| rf modulated (both) | "phase_noise: a Float64 turn table on a BigFloat cavity is refused rather than promoted; convert the table to BigFloat" | convert the table exactly; TWO seams: `TurnTable(::Vector{BigFloat}; name)` throws (its digest reinterprets the entries as bytes, `turn_modulated.jl:302`), so the probe builds it with the inner constructor and the source table's digest; the compile re-digests every table (`_resolve_turn_rule(::TurnTable)`, `turn_modulated.jl:906-907`) and throws the same way, so the probe skips the re-digest for a BigFloat table; then the draw seam | prototyped (`m2_measure.jl`, `m2_rfmod_trace.jl`) | 4.54 / 4.54 (F64), 4.15 / 4.15 (F32), envX 1.02 (table above) |
| linear6d particle tunes (both) | "particle_tunes supports Float32 or Float64; the ordinary Linear6D remains available for other Number types" (`src/elements/particle_tunes.jl:376`; its typed-constructor twin `src/elements/linear6d.jl:175` is not reached by a widened spec) | allow BigFloat in that one check: the probe re-evaluates the constructor's own source text with BigFloat added, nothing else changed | prototyped (`m3_particle_tunes.jl`, out `m3_particle_tunes.out`) | 5.71 px / 5.71 (F64), 4.89 z / 4.89 (F32), envX 1.42, CPU-CUDA 0; leaf check flags `source.groups[1].source` (a Float64 constant tune source, converted at use) |
| the backend-consistency script's composed line (both) | the particle-tune refusal first; behind it the turn tables (constructor and re-digest), the drawing crab (the draw seam), the strong beam (M1's three seams) | every seam above together | prototyped (`m3_particle_tunes.jl`) | F64: CPU 53.6 x (0.29 C_A max(envX,1)), CUDA 152 px (0.75), CPU-CUDA 148 px, envT 33 x, envX 5.46 x; F32: CPU 50.2 x (0.31), CUDA 55.1 x (0.43), CPU-CUDA 34 x, envT 52 x, envX 5.46 x; leaf check flags `line[2].source.groups[1].source` |

**A Float32 row's 256-bit reference runs the literal problem.** The triage's header says the reference is "the T
instance ... widened to BigFloat ... every parameter widened exactly", but a Float32 spec instance is
`_with_numeric_type(spec, Float32)` (the Float64 literals kept in the spec, rounded at compile), and its widening
`_cross_backend_in_precision(el32, BigFloat)` keeps the same literals: the reference runs `DriftSpec(L=0.35)` with the
Float64 0.35 while the Float32 arm runs 0.35f0, 1.7e-8 apart; an RF cavity's compiled strength, k, beta0, gamma0 differ by
1e-8 to 7e-8 relative (`m3_runtime_rows.out`, part 1). So a Float32 arm's distance from exact holds its parameters'
rounding to Float32 as well as its arithmetic. Measured (`m3_f32_params.jl`, out `m3_f32_params.out`, Float32, N = 2000;
"literal" = the triage's reference, "f32" = a reference built from the Float32-rounded parameters):

| instance | turns | CPU from literal / from f32 | CUDA from literal / from f32 | the two references apart |
|---|---|---|---|---|
| drift L=0.35 | 3 | 1.75 x / 1.70 | 1.75 / 1.70 | 0.049 x |
| drift L=100 | 3 | 2.31 x / 2.31 | 2.31 / 2.31 | 0 |
| quadrupole example | 3 | 3.88 py / 2.76 | 3.52 / 2.39 | 1.43 py |
| rf thick | 3 | 4.12 pz / 4.09 | 4.12 / 4.09 | 0.025 pz |
| sbend pole faces 0.1 | 3 | 4.53 x / 3.90 | 4.53 / 3.90 | 0.72 x |
| solenoid kn | 3 | 12.3 px / 12.5 | 8.02 / 8.09 | 0.43 px |
| lattice cell DBA | 3 | 37.7 py / 41.7 | 39.9 x / 39.1 | 4.78 py |
| case L, 8 cells | 3 | 105 px / 83.6 | 105 / 85.8 | 29.5 px |
| case L, 8 cells | 20 | 199 px / 107 | 214 / 134 | 120 px |

On one element the parameter rounding is below an ulp or two; on a ring it is a tune error that grows with the turns
(case L at 20 turns: half the Float32 distance). The note has to choose which problem the Float32 reference is; the
runtime rows' builder above follows the literal convention so that it matches every spec row.

## M4. Case L's accumulation per element pass

**Probe** `m4_case_l.jl` (outputs `m4_n2000.out` + `m4_n2000_results.jls`: both precisions, the triage's literal
reference; `m4_f32params.out` + `m4_f32params_results.jls`: Float32 against a reference built from the Float32-rounded
parameters, M3's finding), analysis `m4_fit.py` (ulps of the turn's scale, the class's metric) and `m4_post.jl` (outs
`m4_post_literal.out`, `m4_post_f32params.out`: the same distances in ulps of a steady scale). Tree 634d7d3; N = 2000 (the gate's count) of
`_contract_default_initial_rep`; the triage's T4 protocol (one `execute!` of one turn after another on one task, snapshots
at 1, 3, 10, 20 turns) for CPU, CUDA, the 256-bit reference, eight perturbed CPU runs (envT) and the same eight in 256
bits (envX). The line: case L's recipe (`src/contracts/Contracts.jl:2871-2882`: a thin RF cavity, then `ncell` cells of
qf, sf, d18, bend, d20, qd, sd, d18, bend, d20, bends of 2 pi/16) at ncell = 4, 8, 16, 32 (41, 81, 161, 321 elements),
the cell and the cavity identical at every length (the cavity's frequency the 8-cell ring's), so a longer line is more of
the same elements; the 8-cell build is bitwise the contracts' case L (checked in the run, 64 particles, 3 turns, both
precisions). Every particle survives in every run (2000/2000 in the reference, CPU and CUDA at every point).
Passes P = elements x turns.

**The table** (each backend's distance from exact as max(CPU, CUDA), the worst coordinate; the class's metric, ulps of the
coordinate's scale at that turn; envT, envX, CPU-CUDA worst coordinate; from `m4_fit_literal.out`,
`m4_fit_f32params.out`):

| cells | turns | P | F64 d | F64 envX | F64 C_A max(envX,1) | F64 envT | F64 CPU-CUDA | F32 d (literal ref) | F32 d (F32-parameter ref) | F32 envX | F32 envT | F32 CPU-CUDA |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 4 | 1 | 41 | 22.8 y | 1.70 | 109 | 18 | 16.5 | 20.4 x | 23.0 y | 1.70 | 18 | 24 |
| 4 | 3 | 123 | 199.5 px | 2.65 | 170 | 252 | 180 | 206.9 px | 216.7 px | 2.65 | 215 | 195 |
| 4 | 10 | 410 | 322.2 px | 2.42 | 155 | 396 | 321 | 375.1 px | 404.1 px | 2.42 | 417 | 362 |
| 4 | 20 | 820 | 268.6 px | 3.37 | 216 | 234 | 293.5 | 425.1 px | 252.9 px | 3.37 | 272 | 233 |
| 8 | 1 | 81 | 46.9 y | 1.59 | 102 | 33.5 | 22.5 | 34.0 y | 39.4 y | 1.59 | 27 | 23 |
| 8 | 3 | 243 | 88.1 px | 1.72 | 110 | 70 | 83.5 | 105 px | 85.8 px | 1.72 | 80 | 73 |
| 8 | 10 | 810 | 359.5 px | 3.22 | 206 | 266.5 | 278.5 | 398.9 px | 382 px | 3.22 | 269 | 249.5 |
| 8 | 20 | 1620 | 107.1 px | 2.52 | 161 | 102.5 | 90 | 214.1 px | 134.1 px | 2.52 | 87.5 | 121 |
| 16 | 1 | 161 | 78.8 x | 1.78 | 114 | 57 | 53 | 136.2 x | 109.8 x | 1.78 | 55 | 50 |
| 16 | 3 | 483 | 112.9 y | 1.92 | 123 | 60.5 | 64.5 | 127 y | 139.2 y | 1.92 | 76 | 79 |
| 16 | 10 | 1610 | 143 px | 2.30 | 147 | 100 | 123.5 | 263.1 px | 172.6 px | 2.30 | 106 | 104.5 |
| 16 | 20 | 3220 | 338.9 py | 3.25 | 208 | 181 | 159.1 | 528.3 py | 519.6 py | 3.25 | 153 | 248.5 |
| 32 | 1 | 321 | 98.1 py | 1.87 | 120 | 51 | 45 | 105.5 py | 111.4 py | 1.87 | 61.75 | 58.25 |
| 32 | 3 | 963 | 740.1 x | 4.67 | 299 | 713 | 692 | 1124 px | 940 x | 4.67 | 687 | 728 |
| 32 | 10 | 3210 | 351.1 py | 3.10 | 199 | 193.5 | 172 | 504.4 x | 530.3 py | 3.10 | 185.5 | 280 |
| 32 | 20 | 6420 | 397 y | 2.90 | 186 | 275 | 196.5 | 850.4 px | 705.6 px | 2.90 | 293.1 | 224.8 |

(Float32's envX column is its literal-reference run's; the Float32-parameter run's envX differs in the second digit at
most, `m4_f32params.out`.) Reading: the owner's "78 / 154 against 66 / 106 at 3 turns, 243 passes" (tree 26f55db) reads
88.1 / 105 (literal) or 85.8 (F32 parameters) against 110 / 110 today (634d7d3, after plan steps 9b and 9d rewrote the
bends' bodies; this protocol, the triage's T4 series, and N = 2000).

**The fit** (in the class's metric the scatter is a factor of 9 to 26, so neither law fits; in a steady scale the
square root does):

| precision, reference | metric | linear: d = a P | square root: d = b sqrt(P) | free power law |
|---|---|---|---|---|
| Float64 | ulps of the turn's scale (the class's) | a = 0.29 per pass, d/P from 0.062 to 1.62 (x26) | b = 6.9, d/sqrt(P) 2.7 to 24 (x9.0) | P^0.47 |
| Float64 | ulps of the coordinate's largest scale over the run | a = 0.135, 0.062 to 0.555 (x9.7) | **b = 3.2, d/sqrt(P) 2.58 to 4.96 (x1.9)** | P^0.56 |
| Float32, literal reference | turn's scale | a = 0.38, x12.7 | b = 9.1, 3.2 to 36 (x11.4) | P^0.63 |
| Float32, literal reference | run's largest scale | a = 0.19, x5.7 | b = 4.5, 2.34 to 10.6 (x4.5) | P^0.69 |
| Float32, F32-parameter reference | turn's scale | a = 0.35, x21 | b = 8.2, 3.3 to 30 (x9.1) | P^0.57 |
| Float32, F32-parameter reference | run's largest scale | a = 0.169, x7.0 | **b = 4.0, d/sqrt(P) 2.19 to 8.81 (x4.0)** | P^0.64 |

The scatter of the class's metric is the scale, not the accumulation: a coordinate's scale (max |reference| over the
beam) dips at some turn counts on a given line length (32 cells, 3 turns: x 740 ulps of the turn's scale, 83 of the run's
largest in Float64; 4 cells, 3 turns: px 199.5 against y 38). Every particle lives at every point. Over the lengths at a
fixed turn count, in the steady scale, the exponent is 0.38 to 0.40 at 1 and 3 turns and 0.61 to 0.62 at 10 and 20
turns (Float64); 0.41 to 0.72 in Float32 (F32 parameters). So: **a random walk of roundings, d ~ 3 to 5 sqrt(P) ulps of
the coordinate's steady scale in Float64 (worst 4.96 at 6420 passes) and 2 to 9 in Float32 (worst 8.8 at 6420
passes, rising at 20 turns)**, with the Float32 literal reference adding the parameters' rounding (a tune error growing
with the turns: up to 10.6 sqrt(P), 850 against 706 ulps at 32 cells, 20 turns).

**What the rules see on case L:** CPU-CUDA tracks envT everywhere (largest ratio of the worst coordinates, CPU-CUDA / max(envT, 1): 1.25 in
Float64 at 4 cells, 20 turns; 1.62 in Float32 at 16 cells, 20 turns), so the proposed CPU-CUDA rule (32 x max(envT, 1)) holds at every
point with a margin of 20; the exact check (C_A max(envX, 1)) does not, because envX stays 1.6 to 4.7 (the exact map is
well conditioned) while d grows: beyond it at 8 of 16 points in Float64 and 10 of 16 in Float32 (F32 parameters) in the
class's metric, at 2 of 16 (Float64: 32 cells at 10 and 20 turns) in the steady scale. The allowance a rule
`C_A max(envX, 1) + k sqrt(P)` would need: k = 14.2 (Float64) / 20.7 (Float32) in the class's metric (both at 32 cells,
3 turns, the scale dip), k = 2.6 (Float64) / 6.5 (Float32, F32 parameters) in the steady scale (both at 32 cells,
20 turns). Two lengths alone (8 and 16 cells, the owner's form) give at 3 turns an exponent 0.36 (Float64, class's
metric; 0.37 steady) and 0.70 (Float32 F32 parameters; 0.84 steady): too few points to tell the laws apart, which is why
four lengths and four turn counts were run.

**Plan step 9b's small observation (7), on today's tree:** the fingerprint's fused `whole_line` (20 members, one pass,
4096 particles) is **70.0 ulps of z's scale (Float64 CPU; CUDA 59.6) and 134.2 / 137.6 (Float32 CPU / CUDA)** from its
256-bit result, not 345 to 454: unit DK's own probe (`line_z_owner.jl`, a verbatim copy run on 634d7d3,
`m4_dk_line_z_owner_copy.out`) reads the same 70.0, so a change after unit DK's measurement moved it (plan step 9d's designs at compile are the
candidate; not bisected). Without the
drift-kick member: 25.8 (F64) / 63.9 (F32). envX of z is 3.65 (1.35 without the member): C_A max(envX, 1) = 234
(86.5), so the exact check covers it without any per-pass term (0.30 / 0.59 of the bound); a per-pass term of case L's
size alone (k sqrt(20) = 12 to 22 ulps at k = 2.6 to 5) would not: z here is a composition carrying the members'
intermediate scales onto a small z, envX's own amplification, not accumulation. Each member alone (CPU): in Float64 within 23 ulps of
exact except `sbend_misaligned`'s px, 259 (envX px 1.38: 2.9 x C_A max(envX, 1), a B by the rule); in Float32 within 10
except `sbend_misaligned`'s x 42 and z 97 (z's envX 1.01: 1.5 x C_A) (`m4_whole_line.out`, `m4_whole_line.jl`).

## M5. The gate cost of the generic rule (with the coordinator's lazy envelopes)

**Probes:** `m5_gate_cost.jl` (times; out `m5_gate_cost.out`, `m5_gate_cost.tsv`, 1816 rows), `m5_counts.jl` (each row's
CPU-CUDA and distance from exact for the lazy triggers; out `m5_counts.out`, `m5_counts.tsv`), analysis `m5_summary.py`
(`m5_summary.out`), `m5_lazy.py` (`m5_lazy.out`), `m5_top10.py` (`m5_top10.out`) and the totals (`m5_totals.out`, from
`m5_lazy.out`). Instances: every registered kind's class point (35) and every regime row (194), both precisions; N = 400
and 2000; 1 turn and the class's turns (3 for all but one kind and three regime rows, whose class turn count is 1). Each
piece timed with the triage's `tracked` (copy in, `_cross_backend_track!`, copy out): the CPU arm, eight perturbed CPU
runs (envT), the CUDA arm, one 256-bit run, and eight perturbed 256-bit runs (envX: measured at N = 400 and the class's
turns; elsewhere estimated as 8 x the warm 256-bit run; the measured ratio envX / (8 x one run) has median 1.00 over
405 rows, range 0.07 to 5.15 on runs of a few ms). First calls (the compile) timed apart from warm calls. The strong
beams' route and the draw seam installed (so the drawing rows are timed); the M3 seams were not (the four runtime RF
rows, `rf modulated`, `linear6d particle tunes` and the composed line have no 256-bit time here: 14 instance-precisions of 458;
their 256-bit runs in M2/M3 took 0.04 to 3.4 s at 8 threads), and `phase_space_reset` refuses a 1-turn measurement
(`_cross_backend_track!`: a task-managed reset is measured by mutate and restore), so its 1-turn rows are empty.

**Timing conditions (state them with every number):** `--threads=4` (the gate's worker setting), pinned
`numactl --physcpubind=0-3 --membind=0`, NOT the brief's 32-39 (my M1 run held 32-39 when M5 had to start; the choice
keeps CPU and memory on one node). While it ran, my other probes ran on other cores (M1 on 32-39, M4 on 40-63, the
counts on 16-23 with remote memory, short M2/M3 probes on 24-31) and unit N's probes ran unpinned at 8 threads on the
host: a few-percent perturbation is possible, a factor is not (the M1 Faddeeva cost rerun pinned on 32-39 alone
reproduced its first run to 3 %). CUDA: every CUDA run of mine held the shared GPU lock, and the timer runs inside the
lock (no wait counted); whether unit N or R used the GPU without the lock is not known to me. All sums are of warm runs
unless marked "first call".

**Per set, precision, N and turns, eager and lazy** (`m5_lazy.out`; seconds; "instances" counts the rows of that turn
form; "1 (= class)" the instances whose class turn count is 1; eager = CPU + CUDA arms + 8 envT + one 256-bit + 8 envX;
lazy = arms + one 256-bit + 8 envT only where CPU-CUDA > 32 + 8 envX only where the distance from exact > 64):

| set | T | N | turns | instances | with a 256-bit route | CPU-CUDA > 32 | from exact > 64 | CPU + CUDA arms (s) | 8 envT (s) | one 256-bit (s) | 8 envX (s) | EAGER (s) | LAZY (s) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| kind | Float32 | 400 | 1 | 34 | 33 | 0 | 0 | 0.04 | 0.12 | 0.30 | 2.43 | 2.90 | 0.34 |
| kind | Float32 | 400 | 1 (= class) | 1 | 1 | 0 | 0 | 0.00 | 0.00 | 0.01 | 0.03 | 0.05 | 0.01 |
| kind | Float32 | 400 | class | 34 | 34 | 0 | 0 | 0.06 | 0.19 | 0.64 | 4.79 | 5.68 | 0.70 |
| kind | Float32 | 2000 | 1 | 34 | 33 | 0 | 0 | 0.67 | 0.16 | 0.89 | 7.14 | 8.87 | 1.56 |
| kind | Float32 | 2000 | 1 (= class) | 1 | 1 | 0 | 0 | 0.00 | 0.00 | 0.02 | 0.13 | 0.15 | 0.02 |
| kind | Float32 | 2000 | class | 34 | 34 | 0 | 0 | 0.09 | 0.27 | 2.09 | 16.70 | 19.14 | 2.17 |
| kind | Float64 | 400 | 1 | 34 | 33 | 0 | 0 | 0.04 | 0.12 | 0.29 | 2.31 | 2.76 | 0.33 |
| kind | Float64 | 400 | 1 (= class) | 1 | 1 | 0 | 0 | 0.00 | 0.00 | 0.00 | 0.03 | 0.04 | 0.01 |
| kind | Float64 | 400 | class | 34 | 34 | 0 | 0 | 0.08 | 0.27 | 0.87 | 4.55 | 5.77 | 0.95 |
| kind | Float64 | 2000 | 1 | 34 | 33 | 0 | 0 | 0.91 | 0.18 | 0.82 | 6.53 | 8.45 | 1.73 |
| kind | Float64 | 2000 | 1 (= class) | 1 | 1 | 0 | 0 | 0.00 | 0.00 | 0.02 | 0.17 | 0.19 | 0.02 |
| kind | Float64 | 2000 | class | 34 | 34 | 0 | 0 | 0.47 | 0.28 | 2.15 | 17.24 | 20.15 | 2.63 |
| regime | Float32 | 400 | 1 | 191 | 184 | 18 | 21 | 0.21 | 0.92 | 13.48 | 107.84 | 122.45 | 18.69 |
| regime | Float32 | 400 | 1 (= class) | 3 | 3 | 0 | 0 | 0.00 | 0.01 | 0.01 | 0.05 | 0.06 | 0.01 |
| regime | Float32 | 400 | class | 191 | 184 | 35 | 35 | 0.48 | 1.91 | 41.07 | 317.88 | 361.33 | 71.50 |
| regime | Float32 | 2000 | 1 | 191 | 184 | 22 | 22 | 0.44 | 1.54 | 65.52 | 524.14 | 591.63 | 89.94 |
| regime | Float32 | 2000 | 1 (= class) | 3 | 3 | 0 | 0 | 0.00 | 0.01 | 0.02 | 0.13 | 0.15 | 0.02 |
| regime | Float32 | 2000 | class | 191 | 184 | 36 | 35 | 0.83 | 3.52 | 197.93 | 1583.42 | 1785.71 | 328.92 |
| regime | Float64 | 400 | 1 | 191 | 184 | 35 | 39 | 0.31 | 0.91 | 14.35 | 114.77 | 130.34 | 95.93 |
| regime | Float64 | 400 | 1 (= class) | 3 | 3 | 0 | 0 | 0.00 | 0.01 | 0.01 | 0.05 | 0.06 | 0.01 |
| regime | Float64 | 400 | class | 191 | 184 | 54 | 49 | 0.53 | 1.81 | 42.27 | 325.61 | 370.21 | 291.84 |
| regime | Float64 | 2000 | 1 | 191 | 184 | 39 | 38 | 0.45 | 1.48 | 65.55 | 524.41 | 591.89 | 449.67 |
| regime | Float64 | 2000 | 1 (= class) | 3 | 3 | 0 | 0 | 0.00 | 0.01 | 0.02 | 0.18 | 0.21 | 0.02 |
| regime | Float64 | 2000 | class | 191 | 184 | 52 | 49 | 0.81 | 3.39 | 199.55 | 1596.38 | 1800.11 | 1429.13 |

**Totals** (`m5_totals.out`; both sets, both precisions; "minimal" = the brief's form, arms + 8 envT + one 256-bit run,
no envX):

| N | turns | set | minimal | eager | lazy |
|---|---|---|---|---|---|
| 400 | class | kinds | 2.1 s | 11.5 s | 1.7 s |
| 400 | class | regime | 88.1 s | 731.7 s | 363.4 s |
| 400 | class | both | **90.2 s** | **743.2 s (12.4 min)** | **365.0 s (6.1 min)** |
| 400 | 1 | both | 31.1 s | 258.7 s | 115.3 s |
| 2000 | class | kinds | 5.4 s | 39.6 s | 4.8 s |
| 2000 | class | regime | 406.1 s | 3586.2 s | 1758.1 s |
| 2000 | class | both | **411.5 s (6.9 min)** | **3625.8 s (60 min)** | **1762.9 s (29 min)** |
| 2000 | 1 | both | 138.7 s | 1201.5 s | 543.0 s |

Plus the compile, once per instance (`m5_summary.out`, first calls): the 256-bit specializations 60.1 s (kinds) + 137.6 s
(regime) in Float64, 0.3 + 14.8 s more in Float32 (most BigFloat code is shared between the two precisions' builds):
**about 3.5 min**; the CPU and CUDA arms' compiles (38.0 + 61.0 s CPU, 65.4 + 124.6 s CUDA in Float64, a little less in
Float32) are the class testset's today, not new.

**Lazy triggers** (`m5_counts.tsv`): no kind's class point triggers either test at any N or turn count. In the regime table
(194 rows, 187 with a 256-bit route here): CPU-CUDA > 32 at 35 / 54 rows (Float32 / Float64, N = 400, class turns) and
36 / 52 at N = 2000; distance from exact > 64 at 35 / 49 and 35 / 49. They are (`m5_lazy.out`, last list) the strong
beams in Float64 (elliptic: the Weideman algorithm; near-round and round-at-IP: the switch), the drift-kick regimes at
and beyond their edges, the bends at the quarter- and half-turn edges, the pitched markers and sextupoles, the 1 cm
offsets (distance only: CPU-CUDA 1 to 3, the translation's cancellation shared by both backends), the two thin-lens lines
(R1-1, R1-7), the solenoid at its 3.14 rad edge, the lattice cells (TBA, DBA+sext, FODO+sext just above), radiation
damping in maps. **Lazy saves little where the time is:** the strong beams are 50 of 458 instance-precision rows at the
class's turns but 2734 of 3626 s eager and 1490 of 1763 s lazy at N = 2000 (551 of 743 and 302 of 365 at N = 400),
because the Float64 strong beams trigger both tests; Float32 saves almost all of its envX (eager 1786 s, lazy 329 s at
N = 2000).

**The ten most expensive instance-precisions** (`m5_top10.out`, N = 2000, the class's turns; eager / lazy / one 256-bit):

| instance | T | eager | lazy | one 256-bit run |
|---|---|---|---|---|
| strong beam round at IP, 3 slices (F-118) | Float64 | 246.9 s | 246.9 s | 27.4 s |
| strong beam round at IP, 3 slices (F-118) | Float32 | 233.4 s | 25.9 s | 25.9 s |
| strong beam round at IP, alpha (F-118) | Float32 | 170.7 s | 19.0 s | 19.0 s |
| strong beam round at IP, alpha (F-118) | Float64 | 159.9 s | 159.9 s | 17.8 s |
| strong beam near round, eta 0.002 | Float64 | 144.4 s | 144.4 s | 16.0 s |
| strong beam near round, eta 0.002 | Float32 | 144.2 s | 16.0 s | 16.0 s |
| strong beam near round, eta 0.002, exact drift | Float64 | 114.5 s | 114.5 s | 12.7 s |
| strong beam near round, eta 0.002, chromatic drift | Float32 | 113.7 s | 12.6 s | 12.6 s |
| strong beam near round, eta 0.002, exact drift | Float32 | 112.2 s | 12.5 s | 12.5 s |
| strong beam near round, eta 0.002, chromatic drift | Float64 | 110.7 s | 110.7 s | 12.3 s |

At N = 400 the same instances lead, 21 to 47 s eager each (one 256-bit run 2.3 to 5.3 s). Every one is a strong beam
whose 256-bit run evaluates w(z) by the probe's untuned series (4 ms a call near abs(z) = 14, M1); a faster w(z) would
shrink exactly these rows. Outside the strong beams the costliest 256-bit runs are the regime table's lines (the
lattice cells, the composed and cuda.jl lines): seconds each.

**What it does to the gate** (`docs/design/testing_lanes.md` 6.1; the gate of 634d7d3,
`result/step9d_2026_12_10/gates/full_gate_634d7d3.log`): 28 workers, at most 8 at a time, slowest first; the wall 31.9 min
is bounded by `elements_tracking.jl` (31.4 min, the longest worker), whose class testset ("Cross-backend rounding
classes declared per kind and checked by measurement ...") took **10 min 39 s** on that gate (8 min 53 s on plan step 8's,
the figure in the policy). The next workers: `mpi.jl` 27.0 min, `cuda_validation.jl` 26.7, `strong_strong.jl` 21.3. So
work added inside `elements_tracking.jl` adds to the gate's wall one for one; added as a suite file of its own it runs
beside the others and costs the wall nothing while it stays under about 31 min (its own compile included, and on a
machine running eight workers, not pinned alone as here). The numbers above at 4 threads: the minimal form at N = 400
adds 1.5 min (+ 3.5 min compile), the lazy form 6.1 min (+ compile), the eager 12.4 min; at N = 2000 the minimal form
6.9 min, lazy 29 min, eager 60 min. Not measured: what the rule would REMOVE (the per-kind classes' own measurements
in the class testset; its 10 min 39 s also holds the marker and refusal tests, the declaration sweeps and the edge rows),
and the gate run itself.

## Surprises and defects found on the way (reported, not fixed)

1. **The Float64 near-round strong beams are 134 to 1030 ulps from exact on BOTH backends** (`m1_n2000.out`: eta 3e-4 to
   0.01+, the round-at-IP alpha / x-py / 3-slice beams), against C_A max(envX, 1) = 87: a B by the triage's rule that the
   triage could not see (no reference until now). The class bounds (4096, 8192) hold CPU-CUDA; the distance from exact
   is the near-round switch's balanced error at C_BE = 64 (the Faddeeva difference's cancellation above the outer edge,
   the series' truncation below), the same with either Faddeeva algorithm. Float32 is 4 to 6 ulps there. A design-signal
   row for the note, beside the elliptic algorithm class.
2. **A Float32 row's 256-bit reference runs the Float64 literals, not the Float32 instance** (the triage's header says
   "the T instance ... every parameter widened exactly"). Reproduction: `m3_runtime_rows.out` part 1 (DriftSpec(L=0.35):
   Float32 arm L = 0.3499999940..., reference L = 0.34999999999999997...); effect: `m3_f32_params.out` (case L, 8 cells,
   20 turns, Float32: 199 ulps from the literal reference, 107 from the Float32-parameter one, the two references 120
   apart). The note must say which problem the Float32 reference is.
3. **A BigFloat turn table cannot be built as the refusal asks** ("convert the table to BigFloat"):
   `TurnTable(BigFloat[...]; name)` throws `ArgumentError: cannot reinterpret BigFloat as UInt8` (its digest,
   `src/elements/turn_modulated.jl:302`), and an inner-constructed one is refused by the compile's re-digest
   (`:906-907`). Reproduction: `probes/repro_turntable_bigfloat.jl`, out `repro_turntable_bigfloat.out` (three lines).
4. **The triage's leaf check rejects exact references**: a rule parameter kept Float64 and converted at use
   (`WhiteNoise` sigma in `rf modulated` and `crab modulated`; the particle-tune source in `linear6d particle tunes` and
   the composed line) is read as "a narrowed data path" although the value is exact in 256 bits; the nudge and 512-bit
   checks then are not reported for those rows.
5. **The fingerprint's `whole_line` moved**: 70.0 (not 345 to 454) ulps of z's scale in Float64 on 634d7d3, confirmed by
   unit DK's own probe; plan step 9d's designs at compile are the likely change between (not bisected).
6. **A third strong-beam seam**: `_near_round_conditioning_factor` refuses BigFloat by name (not in the todo row).
7. `ParticleLinear6D` refuses BigFloat by name (`src/elements/particle_tunes.jl:376`); allowing it changes nothing else
   (prototype measured, 5.7 / 4.9 ulps from exact).
8. The elliptic beam at x_offset 1 cm is a B (175 ulps of x from exact on both backends, envX 1, both precisions): the
   translation's cancellation (policy item 5), visible now that the strong beam has a reference.

## Probe and output files

Probes (`/tmp/claude-octopus-sn/M/probes/`): `m_common.jl` (the triage's helpers loaded with `OCTOPUS_TRIAGE_ONLY` set to
match nothing; Jacobi eigvals; `w_big`; `bbscl_w`; the installers `install_strong_route`, `install_draw_seam`,
`install_faddeeva_switch`), `m1_try_big.jl`, `m1_faddeeva_check.jl`, `m1_measure.jl`, `m1_one_algorithm.jl`,
`m1_table.py`, `m23_inventory.jl`, `m2_measure.jl`, `m2_rfmod_trace.jl`, `m3_runtime_rows.jl`, `m3_f32_params.jl`,
`m3_particle_tunes.jl`, `m4_case_l.jl`, `m4_fit.py`, `m4_post.jl`, `m4_whole_line.jl`, `m4_dk_line_z_owner_copy.jl` (a
verbatim copy of unit DK's probe), `m5_gate_cost.jl`, `m5_counts.jl`, `m5_summary.py`, `m5_lazy.py`, `m5_top10.py`,
`repro_turntable_bigfloat.jl`; runner `/tmp/claude-octopus-sn/M/run.sh`.

Outputs (`/tmp/claude-octopus-sn/M/out/`): `m1_try_big.out`, `m1_faddeeva_check.out`, `m1_smoke.out` (+ `.jls`),
`m1_n2000.out` + `m1_n2000_records.jls`, `m1_table.md`, `m1_one_algorithm.out`, `m23_inventory.out`, `m2_n2000.out` +
`.jls`, `m2_rfmod.out` + `.jls`, `m2_rfmod_trace.out`, `m3_runtime_rows.out`, `m3_f32_params.out`,
`m3_particle_tunes.out`, `m4_smoke.out` + `.jls`, `m4_n2000.out` + `m4_n2000_results.jls`, `m4_f32params.out` +
`m4_f32params_results.jls`, `m4_fit_literal.out`, `m4_fit_f32params.out`, `m4_post_partial.out` (superseded),
`m4_post_literal.out`, `m4_post_f32params.out`, `m4_whole_line.out`, `m4_dk_line_z_owner_copy.out`,
`m5_gate_cost.out` + `.tsv`, `m5_counts.out` + `.tsv`, `m5_summary.out`, `m5_lazy.out`, `m5_totals.out`,
`m5_top10.out`, `repro_turntable_bigfloat.out`, `precompile.log`. The `.jls` files are Julia 1.12 Serialization.

Provenance notes: `m_common.jl` was restructured during the session (the strong-beam methods moved from load time into
`install_strong_route()`, the Faddeeva counters made atomic, the draw seam added); `m1_n2000.out`, `m1_smoke.out`,
`m4_n2000.out`, `m4_smoke.out` and `m4_whole_line.out` ran with the earlier form (the same methods, defined at load);
`m1_faddeeva_check.out` was rerun with the final form. `m2_measure.jl` gained the TurnTable inner constructor and the
re-digest seam after `m2_n2000.out` (whose `rf modulated` and composed-line rows show the failures that led to them);
`m2_rfmod.out` ran the final form. `m4_case_l.jl` gained `M_REF` after `m4_n2000.out` started (default unchanged).

## What did not run, or ran partly

- M5's timing run did not include the M3 seams: 14 of 458 instance-precisions have no 256-bit time, and phase_space_reset has no 1-turn row (M5).
- envX at N = 2000 (and at 1 turn) was estimated as 8 x the warm 256-bit run, not measured (the estimate's ratio
  checked at N = 400: median 1.00).
- M5 timed on cores 0-3, not 32-39, with other probes on other cores and unit N's unpinned runs on the host (M5 text).
- No reference consuming the device's own draws (the CUDA arm's drawing rows are judged against the CPU's draws).
- The BBSCL table's device cost; a faster 256-bit w(z) (a continued fraction for abs(z) near 14); a `src/` form of
  any seam; the whole triage rerun on 634d7d3 with the seams (the inventory checks a reference runs on every instance
  at 16 particles; only the rows of M1 to M4 were measured at 2000).
- The per-pass fit uses one ring (case L); no second lattice family was measured.
- Nothing under `src/`, `test/`, `validation/`, `profiling/` or `docs/` was changed; nothing was committed.

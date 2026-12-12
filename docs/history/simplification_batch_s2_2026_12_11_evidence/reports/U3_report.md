# Unit U3 report: one Float64-accurate w(z) on both backends (saved by the coordinator from the unit's final message, 2026-12-12)

Branch `worktree-agent-aaea8068a2a72af4c`, rebased on local `main` `09f3297` (U1a and U7; not U5), two commits,
cherry-picked to `main` cleanly as `2e63c0a` (`a4b2332`, feat(math): one float64-accurate faddeeva function on both
backends) and `faa1774` (`937fd35`, feat(contracts): the strong beam's device algorithm class removed). Evidence
`simplification_batch_s2_2026_12_11_evidence/U3/`.

## What changed
- **One function on both backends**: `faddeeva_w_upper_reim` (`src/math/SpecialMath.jl`) is Weideman's rational form at
  N = 40, its coefficients computed in 512 bits by the new `_faddeeva_weideman_coefficients` (the suite holds the tuple
  to them); Horner steps with `fma` (`muladd` dropped: constant folding left a 1-ulp host difference); Johnson's
  continued fraction kept with two edits: at x in (6, 8] it takes over only above y > 1, not y > 0.1 (the fraction read up
  to 10.7 eps there, Weideman 2.5); its two shortcuts start at x + y > 2e4 and 2e8 instead of 4000 and 1e7 (they read 29
  and 23 eps). **Float32 is evaluated in Float64 and rounded.**
- Callers: `faddeeva_w` of a Float32 or Float64 argument (real or complex) is now this function (the host kick's call);
  `faddeeva_w_approx(_reim)` the same; the CUDA kernel calls `faddeeva_w_upper_reim`, unchanged. Untouched: the BigFloat
  method (U2's), the ForwardDiff rule (its primal now the new function), the near-round series and blend; other number
  types still `erfcx(-im z)`. Public API: no new export, names and types unchanged; behaviour and docstrings changed for
  `faddeeva_w`, `faddeeva_w_upper_reim`, `faddeeva_w_approx`, `faddeeva_w_approx_reim`; `docs/public_api.md` says what
  changed. `erfcx` remains only as the other types' fallback; the N = 32 table is gone.
- The device class removed (`937fd35`, at the coordinator's request): U1a's `_STRONG_BEAM_DEVICE_ALGORITHM_DECLARED` block
  and its witness entry; the near-round declaration stays. Texts made true: the elliptic and near-round `why` strings,
  the `Track.jl` docstring, `docs/current_runtime.md`, the near-round theory note's remeasurement paragraph.

## Candidates against the 256-bit w (Float64, eps)

| candidate | M's grid | dense near-axis scan | note |
|---|---|---|---|
| host `erfcx` (base CPU) | 62.6 | 145.6 | |
| Weideman N = 32 (base device) | 1393 | | |
| N = 36 | 34 | | |
| N = 38 | | 9.8 | |
| N = 40 | 4.1 | 5.7 | |
| N = 44, 48 | no better | | rounding-limited, not truncation |

The committed function: Float64 at most 4.1 eps on M's 2508-point grid, 2.7 on M's ring, 4.6 on the dense scan, 3.3 on
17615 points along the fraction's edges, 6.8 over 120801 points of [0, 60] x [0, 20], 2.3 for |z| from 40 to 1e300
(`u3_src_accuracy.out`, `u3_far.out`); Float32 at most 0.50 eps (3.4 if evaluated in Float32). Host cost per call where
the kick evaluates (x, y in [0, 6]): `erfcx` 135 ns, N = 32 72 ns, N = 40 66 ns.

Device cost per particle per slice kick (RTX 4500 Ada, 1e6 particles; other units' idle contexts on the GPU, utilization
sampled in the outputs):

| | base | Float32 in Float32 | committed (Float32 in Float64) |
|---|---|---|---|
| Float32 kick, 1 / 5 slices | 0.30 / 0.26 ns | 0.36 / 0.31 ns | 1.74 / 1.60 ns |
| Float32 turn, 40-element ring + 5-slice beam | 5.57 ns | 5.87 ns | 24.0 ns (4.3x base) |
| Float64 kick, 1 / 5 slices | 3.2 / 3.2 ns | | 3.2 / 3.1 ns |
| Float64 ring turn | 69.5 ns | | 69.0 ns |

The CPU kick unchanged (33 to 37 ns at 16 threads). **The Float32 choice (for the owner):** evaluating Float32 in
Float32 fails X on the host arm at eta 0.05 and 0.07 over 3 turns (1.01 and 1.17 times the bound), not "at least as good
as today's"; Float64 evaluation reads 0.22 and 0.19 (CUDA 0.24 and 0.20), at the price of the 4.3x Float32 GPU turn. The
alternative is deleting two 4-line Float32 methods in `SpecialMath.jl`.

## Red and green
- New testset "The Faddeeva function both backends evaluate: one algorithm, Float64-accurate (the rounding
  simplification batch, unit U3)": on a copy of `7931719`'s `src/` 80 failed, 1 errored (`red_test_base.out`); on the
  unit's tree 197 passed.
- Instance probe (`U3/probes/u3_instances.jl`; every strong-beam instance, 2000 particles, 1 and 3 turns; X in the
  element-boundary scale with C_A(P), G 32 max(envT, 1), both lazy): on the base the two-beam `cuda.jl` line's CUDA arm
  17.2 times the bound, now 0.205; every instance from eta 0.2 up passes X and G with no class in both precisions (worst
  Float64 X 0.748, G 0.926; Float32 X 0.305, G 0.344) but the elliptic beam at x_offset 1 cm (the translation B).
  `u3_instances_table.out`.
- Near-round rows, Float64 (for U1): worst X fell from 9.44 to 1.73 (eta 0.02, 3 turns). Still above 1 at 3 turns: eta
  5e-4 1.21; 0.001 1.20; 0.002 (three drift variants) 1.40 to 1.57; at the 0.01 edge 1.40; beyond it 1.71; 0.005 1.52;
  0.02 1.73; 0.03 1.39; 0.05 1.16; round at IP alpha 1.35; round at IP x-py 1.19. Now passing: eta 0.07, 0.1, the
  series blend at 3e-4 (0.41), the 3-slice round-at-IP beam (0.75). At 1 turn eta 5e-4 (1.06), 0.001 (1.06) and x-py
  (1.00) just above 1; the witness "round at IP, alpha" 1.18 at 1 turn. In U1a's reader every near-round row is at most
  145.6 ulps from exact against its 8192 bound. Turn 2 not in the probe.
- The rounding reader on the rebased tree (device class removed): `only=rounding_float64` 1094 passed, 2 failed, 19.7
  min; `only=rounding_float32` 1094 / 2, 19.7 min; the only failures the known `marker x_offset` / `marker z_offset` rows
  (U5's); every strong-beam row green (class points, examples, regime rows, both `cuda.jl` lines, the composed line, the
  rows across eta), the declarations' witness and outside rows green; `core.jl` ok beside each.

## Moved pins
- `elements_tracking.jl`, (e) "the elliptic kick's algorithm class, measured on the host": host and device were 599.5 /
  209.9 ulps apart, now 0; the test asserts `== 0` and that the `why` names one algorithm (red on the base).
- `elements_tracking.jl`, U2's 256-bit testset: `=== erfcx(...)` now against `faddeeva_w_upper_reim`; Re w moved one ulp
  (0.6383373967914265 to ...266).
- `strong_strong.jl`, F-29 (CUDA-gated: the `:sequential` and `:wavefront` GPU routes): bitwise on the base
  (`f29_base.out`), now 1.96e-16 apart (luminosity 1.0185809374664105e14 vs ...103e14); the pin reads the file's own
  1e-14 (the policy makes no CUDA bitwise claim across kernel shapes).
- `validation/near_round_gaussian_transition.jl` failed (exit 1) on the unit's tree: Float32's observed conditioning
  factor fell 4.948 to 2.945 against a nominal 8 (ratio 0.368, below the 0.4 floor): the floor moved to 0.25 (the
  ceiling, where the switch would trust a difference worse than it is sized for, unchanged); halving the Float32 factor
  to 4 measured and not taken (force error 5.5e-6 to 6.0e-6, outer gap 4.0e-3 to 6.9e-3). Other moves: the Float64
  factor 61.94 to 40.53; the Float64 force error (gate 2e-11) 6.11e-12 to 8.16e-12; CUDA parity Float64 1.85e-11 to
  1.15e-12, Float32 1.05e-5 to 2.79e-6. The script is in the gate's CUDA arm.
- Searched, nothing moved: `analysis_twiss`, `turn_modulation`, `cuda`, `examples_validation`, `cuda_validation` green
  with nothing to re-point; `validation/strong_beam_kick_fingerprint.jl` is a two-tree guard with no stored digests (its
  elliptic lines will move; not run); `validation/lattice_magnet_fingerprint.jl` holds no strong beam.

## Suite files and scripts (NUMA node 0, 4 threads, CUDA active)

On `2a44cf5` (before the rebase): `elements_tracking` ok, 10574 passed (first run red at the U2 pin and the docs index;
fixed), 34.0 min (machine loaded); `cuda` ok, 928, 12.2; `analysis_twiss` ok, 110992 (strong-beam duals, F-121), 6.2;
`strong_strong` ok, 34481 (red at F-29 before its re-point), 20.2; `turn_modulation` ok, 2134, 10.9;
`examples_validation` ok, 166, 6.7; `cuda_validation` ok, 277, 24.1; `strong_beam_scales` ok; `core` ok each time;
`validation/tracking_backend_consistency.jl` (CUDA, gate N) exit 0, the elliptic CPU-CUDA px 7 / py 5 ulps, 761.4 s
against 1800 (other units' processes on the GPU); `validation/faddeeva_bigfloat.jl` PASSED; device IR probe
(`u3_device_ir.out`): the standalone kernel compiles in both precisions, every strong-beam kind and line tracked on CUDA
in both. On the rebased tree (`937fd35`): only the two rounding files and core.

## Not run
`only=artifact_observers` (stopped to rebase); the other suite files on the rebased tree; the gate;
`strong_beam_kick_fingerprint.jl`.

## Surprises
1. A top-level `for` loop cannot see methods redefined inside it (it runs in its starting world age): the first cost A/B
   probes measured `src/` under every variant name (equal px hashes); kept as `u3_cost_worldage_*`.
2. `muladd` gives context-dependent results: constant folding did not fuse where runtime code did, so a literal-argument
   test was 1 ulp off; now `fma`.
3. Johnson's continued fraction is not machine precision everywhere: up to 10.7 eps near x = 6, y < 1, and 23 to 29 eps
   from its shortcuts.
4. The composed line's twin without the strong beam (the note's section 1, item 5) was never on `main`: nothing to
   retire; U1 should not add it.

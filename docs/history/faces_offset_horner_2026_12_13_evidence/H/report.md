# Unit H report: one Horner loop for the Float64 w(z), measured, not adopted (2026-12-13)

## Outcome
No variant meets the owner's rule. Every one-loop variant is faster on the elliptic and nearly round beams, but every one is slower than the tree on the wide 1 mm beam, by more than the run-to-run spread. So no `src/` file changed, and the 40% stays accepted. The commits are evidence only.

## Branch and commits
Branch `worktree-agent-add9928989612512d`, base `465e4705` (fast-forwarded from `02ed0a53`). Nothing pushed; `main` was not touched.
- `5a492c62` docs(history): unit h's one horner loop for the float64 w(z) measured, slower on the wide beam, the code unchanged
- `0575ce2e` docs(history): unit h's only=core run on its evidence commit

`main` has since moved to `f147fea3` (markdown only). Both commits touch only `docs/history/faces_offset_horner_2026_12_13_evidence/H/`, so a cherry-pick should be clean. I have not rebased.

Evidence: `docs/history/faces_offset_horner_2026_12_13_evidence/H/probes/` (run_logged.sh, h_variants.jl, h_explore.jl, h_cost_gpu.jl, h_cost_gpu_events.jl, h_cost_host.jl, h_bitwise.jl) and `out/` (16 files, each under 91 kB). Bulk output (each variant's full PTX and SASS, the full core log) is in `result/faces_offset_horner_2026_12_13/H/`.

## Baseline on 465e4705 (GPU: no other process; ns per particle per slice, wall clock)
- **W's probe** (`out/baseline_w_cost_series.out`), series / Weideman / series again:
  - elliptic 1 slice: 4.409 / 3.155 / 4.404
  - elliptic 5 slices: 4.305 / 3.123 / 4.303
  - near round eta 0.001: 6.454 / 6.325 / 6.488
  - near round eta 0.01: 7.392 / 6.705 / 7.378
  - wide: 2.997 / 3.285 / 2.995
  - px hashes match W's to the digit.
- **RV3's sorted probe** (`out/baseline_rv3_w_cost_sorted.out`):
  - series: 4.562 as drawn, 3.031 sorted; second pass 4.699 / 3.146
  - Weideman: 3.458 as drawn, 3.423 sorted

## Variants (`probes/h_variants.jl`)
Each variant is installed with `Core.eval` and measured through `invokelatest`, so both backends recompile.
- **a**: one loop; each step's coefficient is an `ifelse` between the two forms' constants, read from one 80-entry table of pairs; the prologue (forming Z) and the epilogue are branched.
- **a_lead**: a with the series padded by a leading zero, as the brief first suggested.
- **b**: prologue and epilogue branch-free (both computed, then selected).
- **c**: one 80-entry table indexed `k + 40` on the series side, `k` on Weideman's.
- **p / pc**: a / c with the prologue run on every lane.
- **q / qc**: a / c with the tree's Weideman arithmetic written out, so the epilogue reuses the prologue's two squares (formed on every lane before the branch) and its reciprocal.
- **q2**: q with the squares formed inside the branch.
- **u**: q2 with the 40 steps written out (`@nexprs`, literal coefficients).
- **uq**: q with u's written-out steps.
- **tu**: the tree, no unification, each loop written out. Used only to attribute uq's gain.
- **weid**: 4a15e55e's Weideman-only evaluation, for reference.

**Trailing zero instead of leading zero.** The series table is its 39 coefficients followed by a 0. Its 40th step with c = 0 is exactly the tree's epilogue product (iz)q: the only difference is the sign of a zero, which the final `1 +` absorbs. So the series lanes do exactly the tree's arithmetic. a_lead differs from the tree on the host at 2 of 400008 points: z = -0 + 0i and -0 + 0.49i, where it returns imaginary part -0.0 instead of 0.0.

**What the real kernel looks like** (`cuda_track_gaussian_strong_beam_kernel!`; the kick is inlined, and its only `.func`s are the two throw helpers):
- No variant's loop was unswitched: there is one loop per call site (4 instead of the tree's 8), unrolled by 2, with one `selp.f64` per step.
- Registers: tree 171; a, b, p, q 166; c, pc, qc, tu 167; u, uq 185.
- In u and uq, LLVM turned the 40 selects into 40 phi'd constants per form.

## Timing: device clock (`out/cost_gpu_events_r5*.out`)
CUDA events around the kernel launch. Each number is the median of 5 interleaved round medians; spreads are 0.006 to 0.043. No other process was on the GPU in any of the three runs. Percentages are against the tree; negative means faster.

| fixture | tree | q | qc | uq | u | a | c | p / pc | b | weid |
|---|---|---|---|---|---|---|---|---|---|---|
| elliptic, 1 slice | 4.319 | 3.109 (-28%) | 3.108 | 3.100 | 3.105 | 3.162 | 3.165 | 3.109 / 3.108 | 3.108 | 3.065 |
| elliptic, 5 slices | 4.226 | 3.098 (-27%) | 3.094 | 3.088 | 3.090 | 3.147 | 3.145 | 3.102 / 3.101 | 3.117 | 3.071 |
| near round, eta 0.001 | 6.312 | 6.240 (-1.1%) | 6.237 | 5.047 (-20%) | 5.046 | 6.291 (within spread) | 6.293 | 6.234 / 6.235 | 6.244 | 6.196 |
| near round, eta 0.01 | 7.155 | 6.565 (-8.3%) | 6.564 | 5.781 (-19%) | 5.780 | 6.618 | 6.620 | 6.558 / 6.562 | 6.562 | 6.517 |
| **wide 1 mm** | **2.907** | **2.951 (+1.5%)** | 2.948 | **2.940 (+1.1%)** | 2.925 (+0.7%) | 2.932 | 2.930 | 3.042 / 3.043 | 3.242 | 3.195 |
| elliptic, sorted by side | 2.849 | 2.866 | 2.859 | 2.854 | 2.840 | 2.861 | 2.860 | 2.944 / 2.941 | 3.107 | 3.064 |

- Every variant is slower on the wide beam beyond the spread. The third run repeats it: tree 2.901, u 2.920, uq 2.937, q 2.947, tu 2.948.
- tu (written out, no unification) is slower than the tree everywhere, by 0.6 to 2.4%. So uq's 19 to 20% near-round gain needs the unified loop as well as the written-out steps. I could not explain it further; it repeats across two runs (5.047 / 5.039).
- The wall clock (W's measure) agrees, for example wide: tree 3.016, q 3.059, uq 3.051. But it carries a host-side state of about 3 ms per `track!` call that came and went between blocks (`out/cost_gpu_r4.out`, 4 rounds). That inflated the wall-clock spreads to about 0.3 ns, which is why the device clock decides.

## Decision by the rule (coordinator's reading)
The rule needs the median below the tree's by more than the spread on every fixture. The wide beam fails for every variant. The best variants that keep the tree's device results bit for bit, q and uq, are slower there by 0.043 and 0.033 to 0.036 ns, against spreads of 0.016 or less.

This follows from how the wide beam works. All its particles take the series, so its warps never diverged and there was nothing to remove. The tree's series loop, with one uniform load per step, is already the least work for those warps, and any per-lane selection adds something to each step.

**Not adopted: the code is unchanged and the 40% stays accepted.**

**For the owner, if the wide-beam condition is revisited:** uq gives the tree's results bit for bit on both backends. It is 27 to 28% faster on the elliptic beam and 19 to 20% faster on the nearly round beams, 1.1 to 1.3% slower on the all-series wide beam, and 10.5% slower per host call in the series region. q is the cheaper rewrite: -27/-28%, -1.1%, -8.3%, +1.5% on the wide beam, and host cost within 1 ns of the tree.

## Accuracy and bitwise evidence (`probes/h_bitwise.jl`, `out/bitwise.out`)
- **p, pc, q, qc, uq** match the tree's w bit for bit on the host and on the device (broadcast kernel) in every region of W's dense grids. Regions covered: the series, Weideman's form, the continued fraction and both its shortcuts, the reflection below the axis, |z| = 1 stepped by ulps, and signed zeros; 585 to 29241 points per region.
- **In the real kernel**, the px and py of 1e6 particles after 170 turns match the tree's bit for bit on all six fixtures in every round, for tree, p, pc, b, q, qc, uq and tu.
- **a, c, u, q2** match the tree on the host but not on the device in Weideman's region: the NVPTX backend contracts |L - iz|^2 or the epilogue's denominator differently.
  - u's device reads 5.18 eps from the 256-bit w on W's grid across |z| = 1, against 4.49 for the tree's device.
  - a's reads 4.54 against 4.05.
  - Both exceed the rule's 0.05-eps allowance.
- Because nothing changed, no declaration was re-read and no pin, digest or bound moved.

## Host CPU cost (`out/cost_host.out`, `out/cost_host_t4.out`; NUMA node 0 idle at 20% CPU, node 1 at about 3950% from F's runs)
- **Per call, one thread**, median of 21 interleaved sweeps:

| point set | tree | q | qc | uq |
|---|---|---|---|---|
| series grid, \|z\| < 1 | 54.96 | 55.87 | 56.01 | 60.75 (+10.5%) |
| Weideman's region | 70.31 | 70.31 | 68.93 | 70.76 |
| where the kick evaluates, [0, 6]^2 | 68.68 | 68.57 | 68.53 | 70.15 |
| the elliptic beam's z1 and z2 | 59.61 | 59.90 | 60.11 | 65.31 |

- **CPU kick** at 4 threads (5 rounds) and 16 threads (3 rounds): every variant falls within the tree's run-to-run spread. The spreads are large (3 to 33 ns per particle per slice at 4 threads, 0.1 to 8 at 16), so no change was resolved either way.

## Runs, with result lines and minutes
All runs were on 465e4705 with no `src/` change, NUMA node 0, and nothing else on the GPU.
- Baseline: W's probe (exit 0, about 1.5 min); RV3's sorted probe (exit 0, about 1 min; my first attempt failed on a relative path and was rerun).
- h_explore: 6 runs, all exit 0, 2 to 3 min each.
- h_cost_gpu (wall clock, 7 variants, 4 rounds): exit 0, 10 min.
- h_cost_gpu_events: three runs, exit 0, 7.2 / about 6 / about 5 min.
- h_bitwise: exit 0, about 1.5 min.
- h_cost_host: one run failed on a bug in my own probe and was fixed; then 16 threads exit 0 (1.7 min) and 4 threads exit 0 (4.6 min).
- `only=core` on `5a492c62`, from a detached worktree under /tmp (since removed), CUDA active: core.jl ok, 26 units, 406 passes, 0 failed, 0 errored, 0 broken, 0 exactly-once violations, 5.1 min. The 29 other suite files did not run. Excerpt: `out/suite_core_5a492c62.excerpt.out`.

## What did not run
- elements_tracking, rounding_float64 and rounding_float32 (the brief's adoption checks), the backend-consistency scripts, any run with `CUDA_VISIBLE_DEVICES=`, the full gate. None is owed, because nothing under `src/`, `test/` or `validation/` changed.
- No 256-bit errors were computed for the variants that match the tree bit for bit; they are equal by identity.

## Findings not fixed
1. **Supports RV4-3 (the coordinator's note; I touched no docstring).** On the tree itself, device-against-host reads up to 3.573 eps of |w| in Weideman's region at |z| = 1 (stepped by ulps) and 3.442 across |z| = 1 (W's grid G2). The docstring says "within 2.6 eps"; block (2c)'s bound is 4. Both are pre-existing. Reproduce with `h_bitwise.jl` (variant `tree`).
2. **A host-side cost of about 3 ms per `track!` call came and went between measurement blocks** in a long probe process (wall clock only; the device clock does not show it). Cause not identified. Reproduce with `h_cost_gpu.jl 4 tree p pc b a c weid` (`out/cost_gpu_r4.out`).
3. **uq's 19 to 20% near-round gain on the device is unexplained.** tu shows that writing the steps out without unifying is slower.
4. **`out/explore.out` was produced before `h_explore.jl` took a list of variants.** It ran tree, weid, a, a_lead, b and c; the probe's default list now includes p and pc as well.

About 1.2 hours of work; well within the 5-hour budget.

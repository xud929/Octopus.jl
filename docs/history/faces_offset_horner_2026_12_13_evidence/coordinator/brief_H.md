# Unit H brief: one Horner loop for the Float64 w(z), measured, adopted only on a clear win (RV3-18; 2026-12-13)

You are unit **H** (effort xhigh). Read `briefs/common.md` beside this file first. Your BASE is **`465e4705`**; your
wrapper is `.../bin/jl-H`; CPU on NUMA node 0 (`numactl --cpunodebind=0 --membind=0`, the GPU's node); **you have the
GPU's timing priority** (F and the reviewer check `nvidia-smi` before long GPU runs; still state the co-tenants of every
timing). Evidence dir: `docs/history/faces_offset_horner_2026_12_13_evidence/H/`. Read also the lessons "A warp that
straddles a branch pays for both sides", "`Base.tail` of a long tuple compiles to a dynamic call on the device", "A
Float32-accurate function in Float32 arithmetic: ..." (the device contracts a plain product into an `fma`), "`muladd`
folded at compile and fused at run time can differ by one ulp" and "A top-level `for` loop runs in the world age it
started in".

## The item

The owner's answers 1 and 2 of this session (`docs/HANDOFF.md` section 8): the `docs/todo.md` row "The near-origin
series costs the elliptic Float64 GPU kick 40% by warp divergence" and the third review pass's lead RV3-18
(`docs/history/simplification_batch_s4_2026_12_13_evidence/RV3/RV3_leads.md`, RV3-18; unit W's report `W/report.md`).

Unit W's Maclaurin series below |z| = 1 (`_faddeeva_w_series_reim`, `src/math/SpecialMath.jl:676`, 39 terms) beside
Weideman's N = 40 form elsewhere below the continued fraction's region (`faddeeva_w_upper_reim`, `:397`) made the
elliptic Float64 strong-beam kick on the GPU 4.41 to 4.56 ns per particle per slice against 3.15 with Weideman's form
alone (F6's 110 x 12 um beam, 1e6 particles, RTX 4500 Ada). The reviewer sorted the particles by the side of |z| = 1
each of the two Faddeeva arguments falls on: 2.94 on the series against 3.21 on Weideman's form, so the whole price is a
warp evaluating both loops. Both forms are one Horner loop of 39 to 40 complex steps `p <- p a + c` on one argument
(Weideman's `Z = (L + iz) / (L - iz)`, the series' `iz`); only a short prologue (the complex division forming Z) and
epilogue differ. The proposal: one loop over per-lane coefficients (each lane selecting its table), the prologue and
epilogue the only branches, so the warp's instruction stream stays uniform; its unknown price is the coefficient
selection (two constants and a select per step, or a table in constant memory read at divergent addresses).

## The owner's rule (answer 2)

**Adopted only on a clear win: faster on the elliptic, near-round and wide beams alike, and w(z)'s accuracy against the
256-bit grid unchanged. Otherwise the code stays as it is, the measurement is recorded, and the 40% is accepted.**
The coordinator's reading of it, which you apply and state in your report:

- *Faster*: on every fixture of W's cost probe (F6's elliptic beam at 1 and 5 slices, the nearly round beams at eta
  0.001 and 0.01, the wide 1 mm beam), the median time per particle per slice below the current tree's by more than the
  run-to-run spread, the arms interleaved (A, B, A, B: at least three rounds each, one process per variant or `@eval`
  at top level as W's probes do), the co-tenants stated. The CPU (host) cost of the kick must not get worse beyond
  noise either (state it: per call on W's grid and per kick on the same fixtures, threads pinned).
- *Accuracy unchanged*: preferably **bitwise identical** w on the host and on the device to the current tree on W's
  dense grids (`W/probes/w_series_check.jl`, `w_origin.jl`, `w_device64.jl`: the series region, the region near
  |z| = 1 on both sides, Weideman's region, the reflection below the axis): then no declaration moves. If a variant is
  not bitwise identical, its worst error in eps per region against the 256-bit w must not exceed the current's by more
  than 0.05 eps, and the strong-beam rows of the rounding files are re-read.

## The work

1. **Baseline** on the base tree: W's cost probe (`W/probes/w_cost_series.jl`, its preludes) and the reviewer's sorted
   probe (`RV3/probes/rv3_w_cost_sorted.jl`), so this session's numbers rest on today's GPU state, not the last
   session's.
2. **Variants**, each measured as above: at least (a) one loop with the per-step coefficient chosen by `ifelse` between
   the two forms' constants (series padded to 40 terms with a leading zero, which the first step from zero reproduces;
   check bitwise), the prologue's Z and the epilogue branched; (b) the same with the prologue and epilogue branch-free
   (both computed, selected), if (a) still diverges; (c) a coefficient table indexed by the lane's form, if the
   compiler materializes (a) badly. Look at the device code of the real kernel (the physics is in the extern
   `julia_fusedTrack_*`, not the entry kernel; A/B by `@eval`-redefining the Octopus method so both backends recompile
   in the newest world). Every product of a compensated step stays an explicit `fma`.
3. **Decide by the rule.** If a variant wins: install it in `src/math/SpecialMath.jl` (one method for host and device;
   the Float32 functions untouched), its comments carrying the measured cost and the rule's numbers; tests: the existing
   Faddeeva Float64 testsets stay green (they assert the series to the bit and the device against the host); add a
   test pinning the unified loop to the two reference forms bitwise on a grid on the host, and on the device where CUDA
   is active (a named skip otherwise), shown red on a planted one-coefficient defect. If none wins: change no `src/`
   file; commit the probes and their outputs, and report the numbers for the ledger.

## Checks (if a variant is adopted)

The routing row "Change CUDA-reachable or concurrent code": every branch compiles as device IR; the backend-consistency
scripts (`validation/README.md` names them; at least `validation/tracking_backend_consistency.jl` and the strong
beam's); `only=elements_tracking` and `only=rounding_float64` WHOLE on your final tree with CUDA active and once with
`CUDA_VISIBLE_DEVICES=`, from a detached worktree of your commit under `/tmp`; `only=core`. Commit subject e.g.
`perf(math): the float64 w(z) as one horner loop over per-lane coefficients, ...` (or `docs(history): ...` for
evidence only). Your FINAL MESSAGE is your report (the coordinator saves it). Stop and report after about five hours in
any case.

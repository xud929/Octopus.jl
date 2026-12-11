# Fix unit FX2 report (plan step 9d), saved by the coordinator from the unit's message

Commit b73fa8a on branch fx2 (parent 2f4c92c). Probes/outputs: /tmp/claude-octopus-s9d/FX2/probes/, out/.
Leads: R1-5 (cost), R1-4 (pins on the compiled route), R2-2 (route vs stored design at the existence edge), R2-5
(complex-step texts), R2-6 (O4's formation cost), R2-8 (tripwire names).

1. Designs memoized: `_formed_design` keeps every Float32/Float64 design and every complex step of either in
   `_DESIGN_MEMO`, keyed on the element type, the formation and the exact argument values; 4096 designs, FIFO
   eviction, thread-safe, reset in `__init__`; 262 B per entry, 1.41 MB full. ForwardDiff duals are not keys (their
   `isequal` and `hash` read only the value). No off switch (every memoized number is the formation's own bits).
2. A dual's design takes its VALUE from its primal's memoized design (bitwise the Float64 element's); PARTIALS from
   `_ExactForms` in the dual type for the exact bend (first derivatives within 3.1e-16 of the largest on 18 cases,
   second 2.4e-16; 293 random bends first 1.0e-15, second 7.0e-15; design level 1.1e-16 / 7.7e-16; the kernel's forms
   in the dual type gave a Hessian 1.5e-12 off near b0 = 2h, so not used), from a 128-bit BigFloat dual for the
   drift-kick body (a Float64 dual reads the angle partial 1.4e-13 of the largest, the drift's turn against the kick's
   design term, over the testsets' 1e-13; at 80, 96, 128 bits every tracked derivative equals the 256-bit dual's).
3. `_ExactForms` series stop at the first term the sum absorbs both ways (provably the full count's bits; checked in
   the suite over |u| 2^-40 to 1, both signs).
4. Stored bits unmoved: fingerprint vs 2f4c92c 344 bitwise, 0 differ (CPU, CUDA, both precisions); 6048 designs of
   3024 random bends bitwise 2f4c92c's (both measured before the last edit, which affects only complex steps'
   existence check).
5. R1-4: the bend accuracy pins run on the compiled bend (unit K's rows and design-orbit pin, F-161's band and
   on-axis pin, the WB seam); the b0 -> 0 law and the complex-step Jacobian keep their on-the-fly check and gain a
   compiled twin. Bounds re-derived (4x measured, power of two), only tightened: F-161 z rows 16/64/64/64/64/64 ->
   16/16/16/32/32/8 (compiled worst 2.29/2.21/3.23/4.98/4.74/1.89); unit K transverse 32 -> 16 on two rows (3.11,
   2.96); z rows and seam bounds 4/4/32 unchanged (compiled 0.93/0.85/5.31 F64, 0/0/7.0 F32); compiled twins: the
   b0 -> 0 floor 8 ulp (residual 1.76), symplecticity 16 eps (worst 4).
6. R2-2: `_dk_design_exists` reads the design that will be stored; `_design_round(T, nothing)` lets the named guard
   fire; four edge instances in the route testset (red on 2f4c92c: 4 MethodErrors + the guard message). R2's
   `edge_error.jl`: no compile errors; Float32 edge angles 3.842865228652954, 2.3385353088378906, 3.8975589275360107
   compile to the plain body (their stored design dies); the Float64 order-4 angle to the drift-kick body; 401-angle
   Float32 scans 0 failures. `_dk_design_dies` passes `op.h`, signature and meaning unchanged.
7. R2-8: the tripwire drops `_dk_kick_angle`, adds the compile-only functions, asserts every listed name exists, and
   a drift-kick bend through the curved potential must walk `_dk_curved_kick`. R2-5: texts corrected (LatticeMagnet
   docstring, theory note 5.2 and 5.4, `_dk_body_design`, `_design_wide`, `_dk_route`, the derivative testset's comment;
   the testset's 1e-13 complex-step bound kept).
8. New in src: `_DKDesignForm{M,ORDER}` (replacing the drift-kick closure), `_formed_design_wide`, `_design_memoized`,
   `_DesignMemo`, `_memoized_design`, `_design_memo_stats`, `_design_memo_reset!`, `_design_partials`,
   `_DESIGN_PARTIALS_PRECISION = 128`, `_design_primal`, `_design_with_value`, `_series_settled`; ext: the dual
   `_formed_design`, `_design_with_value`, `_series_settled`; `src/Octopus.jl` `__init__` resets the memo. New testset:
   "A formed design is memoized and a dual's takes its value from the memo: identical bends form once, a changed value
   forms again, the bound evicts (plan step 9d fix unit FX2)" (red on 2f4c92c, UndefVarError).

Cost (pinned cores 20-23, ABAB, one process per tree, min of two reps; out/cost_table.txt, costs_final.out,
ramp_table.txt, formcost2_complex_final.out), 53aa7dc | 2f4c92c | FX2:
- arc recompile after a quad knob, exact / dk (ms): 4.83 / 4.80 | 12.0 / 26.2 | 5.15 / 5.30
- recompile after the bends' own k1 knob (ms): 4.99 / 4.94 | 12.6 / 26.1 | 5.33 / 5.61
- recompile allocation exact (MB): 12.9 | 21.5 | 14.8
- warm arc compile F64 exact / dk (ms): 3.17 / 3.13 | 10.5 / 19.8 | 3.44 / 3.18
- R1 cell repeated point gradient / Hessian (ms): 0.127 / 0.203 | 0.973 / 3.53 | 0.133 / 0.190
- R1 cell fresh point gradient / Hessian (ms): 0.142 / 0.177 | 0.985 / 3.48 | 0.287 / 0.361
- dk cell fresh point gradient / Hessian (ms): 0.130 / 0.177 | 2.49 / 8.96 | 1.91 / 6.22
- ramp recompile-route overhead per turn, 64 particles, median of 12 pairs (ms): 22.2 | 38.4 | 28.1 (noisy, pairs
  spread 16-58 ms; every ramp lookup a memo hit, 2624 hits 2 misses, a hit 0.23 us; the direct recompile +0.3 ms over
  53aa7dc; the remaining ~5 ms not attributed to formation)
- one F64 bend exact order 4 repeat / fresh (us): 37 / 36 | 225 / 244 | 43 / 160
- one F64 bend dk order 4 with k1, k2 repeat / fresh (us): 41 / 40 | 515 / 535 | 44 / 416
- R2-6 dk k1 potential M 8, F64 / complex fresh (us): 21 / 25 | 506 / 1640 | 368 / 1760
- R2-6 curved_order 12, F64 / complex fresh (us): 27 / 33 | 769 / 2750 | 707 / 2850
- any route repeated (memo hit) (us): - | 205-2870 | 18-32
Near 53aa7dc within ~7 % wherever values repeat; a fresh exact-bend gradient/Hessian ~x2.0; a fresh formation 1.25-4x
cheaper than 2f4c92c but 2.5-15x 53aa7dc's; a complex step at a fresh value about as on 2f4c92c. Not recovered (todo
row proposed): fresh formation (exact 100-160 us, dk 140-700 us vs 26-40) and dk dual partials (0.2-1.5 ms per bend);
recovering needs double-double arithmetic or an error-free form of the drift-kick design.

Checks: only=elements_tracking,core,contracts_metadata green on the final tree, CUDA active: core 25 units 398 passes
4.8 min; elements_tracking 120 units 9074 passes 29.2 min; contracts_metadata 21 units 1313 passes 17.8 min; no skips,
exactly-once violations 0; the device testset ran (20 passes). Extracted green: the touched testsets, both derivative
testsets, "ForwardDiff differentiates the lattice", "script mode picks up the ForwardDiff rules", the CUDA device testset.

Candidate lessons: check a cheaper derivative route on second derivatives too; a ForwardDiff dual cannot be a memo key;
the worktree guard's "git" check fires inside a Bash heredoc (substring of "sigdigits", "digits").

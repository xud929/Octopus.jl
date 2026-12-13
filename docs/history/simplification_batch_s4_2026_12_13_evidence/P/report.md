## Unit P report (rounding simplification batch, fourth session, 2026-12-13): review leads RV3-20 and RV3-19

The branch is `worktree-agent-ab9b815b49a40c19b`, rebased onto main `bc63cee7` (S landed) with no conflicts and S's rows kept. Its head is **0ba4af3c**, ready for integration. I pushed nothing, did not write `main`, and edited no ledger files.

- **fdd0c4cb** `fix(contracts): the pitched frame's exact bounds declared from where their b begins, its faces' offset on z a cause of its own; the kicked body's limit states its measured onset`. Files: src/elements/misalignment.jl, src/elements/lattice_magnets.jl, src/contracts/rounding_reader.jl (two rows), test/suite/common.jl (two witness entries, new helper `rounding_suite_pitched_frame`), test/suite/rounding_float64.jl and test/suite/rounding_float32.jl (one new testset each; the RV2-9 case narrowed), plus probes and outputs.
- **0ba4af3c** `docs(history): unit p's checks on fdd0c4cb, ...`: the suite and extracted-run excerpts, with their accounting in the message.

### 1. RV3-20: the decision and its measurements
I took the threshold form, but at a pitch sine of **2^-15**, not 2^-14: 2^-14 failed on the scan. I confirmed the reviewer's correction first: below the threshold the B is z's alone, in Float64.

**Scan.** 2000 particles, both arms, every turn up to 3. Pitches 1e-8 to 10 mrad: 12 below 2^-14, 18 above, dense from 2e-5 to 1e-3. 14 magnets of 0.2 to 3 m, pitched in x, in y and in both: quadrupoles (3 m k1 0.5, 2.5 m k1 2.5 o4, 0.4 m, 0.2 m), sextupoles (0.25 m in x and in y, 2 m, 3 m k2 20), octupoles (1 m and 3 m k3 300), multipoles (2 m, 3 m), and bends (1 m 0.1 rad, 3 m 0.3 rad). Also 6 m and 10 m straight magnets, and offset-only frames. Results are in `P/out/summary.out`.

**Why 2^-14 failed.** A 3 m octupole of k3 300 pitched in x and y reads py **1.08** of C_A max(envX, 1) at 6.1e-5 in Float64.

**Below 2^-15**, worst ratio to X (Float64 / Float32):
- straight magnets, x, px and py, magnets to 10 m: **0.46 / 0.26**;
- Float32 z: **0.50**;
- curved py: 0.18.
- Float64 z reads B at every pitch from 1e-8 up, up to 35 on a 10 m magnet.

**The B's mechanism for z** (`P/out/zoffset_base.out`). `_misalign_frames` forms the faces' s-offset, L/2 - (L/2) cos p, as a difference of two numbers near L/2.
- In Float64 it is off by up to an ulp of L/2 at any pitch. On a 3 m quadrupole that is 2.8e-16 m per face, so an on-axis particle's z moves 194 ulps of the beam's z scale per pass.
- In Float32, cos p rounds to 1 below about 3e-4. The offset becomes 0 and its error is L p²/4, which grows with L·p².

**The new declaration: two causes replace "a pitched frame (a misalignment's pitch up to 10 mrad)".**

| | "a pitched frame's momenta (a misalignment's pitch sine from 2^-15 up to 10 mrad)" | "a pitched frame's face offset (z, a misalignment's pitch up to 10 mrad)" |
|---|---|---|
| Coordinates | x, px, py | z |
| Exact bound | 32768, from 2^-15 (`_DECLARED_PITCH_EXACT_MIN` = 2^-8 of the 10 mrad quantum) | **8192** in Float64 at any pitch; **4096** in Float32 from 2^-15 |
| CPU-against-CUDA bound | D's: 16384 times the quantum, from 2^-14 (`_DECLARED_PITCH_CC_SCALE_MIN`, unchanged) | none: G judges z |
| Census | py at most 6179 / 7801, px 3480 / 4216: no more than D read | z at most 1191 / 957 on magnets to 3 m (rule 8192 / 4096); 6 m and 10 m read 2317 / 2294, within it |

- Between 2^-15 and 2^-14, CPU and CUDA differ by at most 25 ulps (G ratio 0.78), which is G's own rounding, so G still judges there.
- z's CPU-against-CUDA difference is at most 22 ulps (0.69 of G).
- **The misaligned curved element's Float64 exact bound goes 16384 → 32768.** Below 2^-15 a pitched bend's x and px are held by it alone: a 3 m bend pitched 3e-7 in y reads px 4565 and x 3530 (rule 32768). Float32 stays 65536 (5110).
- **D's Float32 finding is resolved.** The offset-only 1 m bend (pitch sine 7.45e-9) is now under no pitched cause, and py is read by X and green.

**Merged bounds per coordinate**, straight pitched magnet without translation, before → after:
- below 2^-15: x, px, py and z were 32768 → x, px, py by X; z 8192 in Float64, X in Float32;
- 2^-15 to 2^-14: x, px, py stay 32768; z 32768 → 8192 / 4096;
- from 2^-14: x, px, py exact 32768 and CPU-against-CUDA 16384·q, unchanged; z exact 32768 → 8192 / 4096, and z's CPU-against-CUDA bound 16384·q → G;
- on bends, the curved element still covers x, px and z (Float64 now 32768); the translation is unchanged.

**New set rows** (default 3 turns, no pin moved):
- "quadrupole of 3 m pitched by 0.02 mrad in x and y (RV3-20)": the face offset's Float64 witness (2.74 of X) and the momenta's outside row.
- "quadrupole of 3 m pitched by 1 mrad in x and y (RV3-20)": the face offset's Float32 witness (6.21) and its census row.

**Bounds tripwire on fdd0c4cb** (Float64 / Float32):
- face offset: exact 8192 / 4096 against the rule's 4096 / 2048, from 593.1 / 458.5 ulps;
- momenta: exact 32768 against 32768; CPU-against-CUDA 16384 against 16384;
- curved element (Float64): 32768 against 16384, from 2646.
- 13 / 11 causes are read, each bounding a coordinate.

**Tests that probed the old behavior:**
- The RV2-9 testset now expects the 3 m quadrupole at 1e-7 declared in Float64 only (it reads A in Float32, 0.16).
- D's planted-defect testset: its CPU-against-CUDA assertions are unchanged and green.
- The witness table's pitched entry is split in two.
- The beyond rows (still undeclared) and the bounds tripwire are unchanged in code.
- `validation/tracking_backend_consistency.jl` reads the set's rows; I did not run it.

**Red first.** The new testsets run on bc63cee7's src read **26 pass / 20 fail in Float64 and 27 / 20 in Float32** (`P/out/redfirst_bc63cee7.out`). On the base, a 256-ulp px defect planted on a 0.4 m quadrupole pitched 1e-5 (both precisions), and a z defect in Float32, were caught by G only, never by X. The offset-only bend's py was declared. The defect is planted on the CUDA arm through the reader's `cuda_series` hook, because the reader has no hook for the CPU arm. The tests assert X's own message ("CUDA px … from the 256-bit result").

### 2. RV3-19: the kicked body's documented limit now states the measured onset
Below the many-steps edge, a kicked body reads A up to 8 rad per pass at 4 to 31 steps:
- at most **0.978 / 0.998**, both at 6 rad with 24 steps;
- 0.946 / 0.741 at 3 rad; 0.45 / 0.54 at 4 rad; at most 0.41 / 0.37 at 8 rad.

It reads B beyond 8 rad, with the onset somewhere between 8 and 12.4 rad:
- at 12.4 rad: 1.11 to 1.99 in Float64 from 8 steps (A at 4, 0.88); 1.02 to 2.29 in Float32 at 4 steps and from 16 (A at 8 and 11, 0.78 / 0.98);
- at 2 steps it reads B from 8 rad (81 / 67).

D's Float32 second share had stopped after 23 of 32 points. I re-measured the rest (`P/out/kickfill_Float32_n2000.sum.out`): at 12.4 rad, 4 / 11 / 20 / 31 steps read 1.024 / 0.975 / 1.769 / 1.653; at 8 rad, 4 to 31 steps read A. The remedy wording ("more steps no remedy") is unchanged.

### Checks
All suite runs were on fdd0c4cb, from the detached worktree `/tmp/claude-octopus-sb4/P/tree_fdd0c4cb`, pinned to node 0, with `only=rounding_float64,rounding_float32` (which brings in core).

| Run | core.jl | rounding_float64.jl | rounding_float32.jl | Accounting | Wall |
|---|---|---|---|---|---|
| CUDA active | ok, 26 testsets / 406 passes, 5.3 min | ok, 13 / 3827, 26.8 min | ok, 7 / 3621, 23.7 min | 46 units expected, 0 exactly-once violations, 0 fail / error / broken | 26.8 min |
| `CUDA_VISIBLE_DEVICES=` | ok, 26 / 405, 1 broken, 5.0 min | ok, 13 / 3825, 3 broken, 22.1 min | ok, 7 / 3618, 4 broken, 18.6 min | 46 units, 0 violations | 23.7 min |

- With CUDA inactive, the broken counts are named skips, including each CPU-against-CUDA bound NOT JUDGED; D's run read the same 3 / 4 / 1.
- GPU co-tenant before the CUDA run: one other julia process (pid 3911893). Each output's header records its tenants.
- Extracted on fdd0c4cb, the two new testsets: 46/46 and 47/47.
- On 52020d86, whose src equals fdd0c4cb's: the RV2-9 testset 18/18 and D's testset 58/58. The first version of my helper wrongly expected px undeclared at 10.1 mrad, where the translation bounds it at 4096; that is fixed in fdd0c4cb.
- Excerpts are in `P/out/`; full logs are in `result/simplification_batch_s4_2026_12_13/P/`.

### What did not run
- The full gate.
- `elements_tracking` (not touched).
- `validation/tracking_backend_consistency.jl` with the two new rows on the GPU.
- No timing was done.
- Pitched misaligned lines (girders, `_misalign_frames_from`) were not measured.

### Proposal (a kernel rewrite, not made)
In `_misalign_frames`, form the faces' s-offset from small quantities, as (L/2)·2 sin²(p/2), instead of L/2 + (-(L/2) cos p).
- **Expected gain:** z's face-offset B goes from up to 1191 ulps (3 m) and 2317 (10 m) to a few ulps, and Float32 represents L p²/4 instead of 0.
- **Consequences:** the face-offset cause would go away in both precisions, X would read z on every pitched straight magnet, and the Float32 length limit below would disappear.

### Findings not fixed
1. **Float32 z below 2^-15 grows as L·p².** A 10 m quadrupole reads 0.47 at 3e-5 (and 1.10 at 6e-5), so a straight magnet beyond about 20 m pitched just under 3.05e-5 would read B undeclared. X reports it loudly; this is stated in the why text as past what was measured. Reproduce with `QuadrupoleSpec(L=10.0, k1=0.05, nst=16, x_pitch=6.0e-5)` in Float32, using `P/probes/p_read.jl`'s `long` scan.
2. **Float64 z grows with ulp(L/2).** Straight magnets longer than 10 m were not measured.
3. **The Float32 offset-only curved frame still has a nonzero pitch sine.** `_frame_pitch_sine(only(_rounding_compiled_ops(_cross_backend_in_precision(SBendSpec(L=1.0, angle=0.1, nst=4, x_offset=1e-4), Float32))))` returns 7.45e-9. It is harmless now that the threshold is above it.

### For the coordinator
- `docs/design/rounding_simplification.md` and the ledger should name the two new causes and the curved element's Float64 32768.
- RV3-20 and RV3-19 can close.
- `/tmp/claude-octopus-sb4/P/tree_fdd0c4cb` is left registered for re-reads; remove it with `git worktree remove`.

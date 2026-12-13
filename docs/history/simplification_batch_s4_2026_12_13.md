# The rounding simplification batch, fourth session (2026-12-13): the follow-ups, units W, D, S and P, the third review pass

The batch's fourth session under `docs/design/rounding_simplification.md` (the note): the follow-ups the third session
left ([record](simplification_batch_s3_2026_12_12.md), section 7), approved at the session's interview with every answer
as recommended ([handoff](../HANDOFF.md) of `04d71c19`, section 8). Evidence:
[`simplification_batch_s4_2026_12_13_evidence/`](simplification_batch_s4_2026_12_13_evidence/README.md). Predecessor:
[the third session](simplification_batch_s3_2026_12_12.md).

## 1. The interview and CI run 530

Section 1 of the handoff of `1295e006` verified (`main` level with `origin/main` at `1295e006` after a fetch, the tree
clean, the main checkout and `paper-cpc` the only worktrees, no job running, the GPU idle), with two differences: CI run
530 (id 49074904800, `1295e006`) was still running at the interview, and `/tmp` held 5.4 GB of finished sessions'
scratch in sixteen entries, not the 3.9 GB of four. CI run 530 came back green after the interview: 62 min 57 s, the
rounding files 15.9 and 16.0 min on the runner, `mpi.jl` 59.2 against run 529's 47.7 (the runner's variance); recorded
in the ledger archive's CI table (`3055bb5b`).

The owner's answers, one interview, every one as recommended: (1) the batch's follow-ups this session, plan step (10)
the next; (2) RV2-1: Johnson's term count sized for Float64 and the near-round Float64 factor re-calibrated on the fixed
w in the same change; (3) the Float32 w(z)'s prices accepted; (4) the declarations' findings measured and decided in the
session, a declaration by the census's rule (the translation's bound scaled by max(envX, 1)) or a documented limit, a
kernel rewrite only proposed; (5) the Float32 face cause removed; (6) RV2-2, RV2-10 and RV2-11 fixed; (7) push on a
green gate; (8) the old `/tmp` scratch removed (done at the start: `/tmp` 10 GB free after); (9) the Perlmutter harness
not yet run, carried. Setup as recommended. Committed as `04d71c19` with the evidence directory indexed.

## 2. The work

Three units and a reviewer (Claude Opus 5.5), each in an agent worktree and a depot of its own
(`result/simplification_batch_s4_2026_12_13/bin/jl-*`), launched together on `04d71c19`; a fourth fix unit (P) later
for the reviewer's RV3-20. The handoff's split was rebalanced by the coordinator before launch (section 4). Integration
in the order the units finished: W by cherry-pick (its branch on `04d71c19`, `main` on the ledger commit), then D and S
rebased by themselves onto `main` and fast-forwarded, then P. Each unit's report, saved from its final message, is
`<unit>/report.md` in the evidence directory; the numbers below are theirs.

### 2.1 Unit W (xhigh): the Float64 w(z) sized for Float64, the near-round calibration, the wide strong beam

Commits `78ae28a9`, `2982862f`, `3b78067c`, `e064caf4` (report `de6813f7`).

- **The continued fraction (RV2-1, the owner's answer 2).** `_faddeeva_w_cf_reim` at Johnson's count plus one level:
  1.81 to 1.95 eps on RV2's region grid (13926 points), 19036 random points and a dense zone grid (108432 points, |z|
  10 to 400), against 23.45 to 31.98; in exact arithmetic Johnson's count is one level short of 2^-54 at 10 <= |z| <
  160. 1.7 to 2.4 ns a call more on the host; the Float64 GPU kick near round 6.03 -> 6.28 ns per particle per slice.
  Six zone points in the suite's Faddeeva testset at 2 eps, red on the base (22.64 eps at (46.3, 44.7)).
- **The near-round Float64 factor on the fixed w.** Observed 3.84 at 64's edge (the script red), 3.32 at 8, 4.64 at 4,
  4.21 at 2; the theory note's convention (the measured factor rounded up to a power of two) gives **8** (outer edge
  4.4e-4 -> 2.62e-4; the response error 5.32e-12, the force's 1.41e-12 on the final w, CUDA parity 6.5e-13, ratio 0.41).
  BigFloat's factor derived from Float64's (its edge 1.39e-19). The blend row moved to eta 2e-4, a row at 3e-4 for the
  elliptic side. Float32 unchanged (2.945, green). The theory note's sections 7, 9 and 11 made true. The reviewer read 8
  sound (RV3-8: 2.50 on a correctly rounded w).
- **The near-origin w (the reviewer's RV3-1, the coordinator's decision).** W first documented the wide Float64 beam as
  a limit of the Faddeeva difference; the reviewer read it with the 256-bit w correctly rounded and found Weideman's form's
  own error near the origin (up to 5.75 eps at |z| < 0.1) behind it (the 1 mm beam 3.05 to 31.9 of the bound on the tree,
  0.49 to 4.14 with w correctly rounded). The coordinator took the fix as a w-accuracy fix under the owner's standing "one
  Float64-accurate w on both backends", not a kernel rewrite, bounded by a cost stop of 2x the kick. W's Maclaurin series
  below |z| = 1 (39 terms from one 256-bit generator): 0.25 / 0.42 / 0.80 / 1.44 / 3.15 eps below |z| 0.01 / 0.2 / 0.5 /
  0.8 / 1 (the reviewer 3.54 at 0.98); the device bitwise to the host (72400 points); `Base.tail` of the 39-tuple compiled
  to a dynamic call on the device and was replaced by a whole-tuple loop. Its price: the elliptic Float64 GPU kick 4.41 to
  4.56 against 3.15 ns, all of it warp divergence across |z| = 1 (the reviewer's RV3-18: sorted, 2.94 against 3.21);
  an owner item (section 7).
- **The wide strong beam (F7's finding 2, the owner's answer 4).** With the series the 1 mm beam reads 0.49 to 0.96 at
  eta 0.2 to 0.8: the documented limit beyond the near-round range withdrawn, a row at eta 0.5 (0.666). Inside the
  near-round range, where the reader's particles stay inside the strong beam's sigma, the residue (the amplification of
  w's rounding: py 398.2 ulps at eta 0.01) is a declared cause of its own, guarded on `_strong_beam_core_radius` < 1
  (dense scan: B from 0.64 down, A at 0.91 and 1.27), x, px, y, py and pz, 2048 by the rule; the near-round cause back
  to px and py at 1024 (its rule 512 / 1024 from 116.8 / 138.4 ulps) after the reviewer's RV3-15 (one widened cause had
  held x, y and pz of all 22 near-round rows at 2048). Deeper in the core the reading grows as 1/(R_max sqrt(eta)) (a 2 mm
  beam at eta 0.005: 1200 ulps): the row "A wide Float64 strong beam ..." stays open for it.
- Runs: 16 suite files on `b265a55d` (= `3b78067c`), CUDA active, 746 units, 0 exactly-once violations, 27.9 min;
  `elements_tracking` and `rounding_float64` with CUDA hidden, 172 units, 0 violations; the near-round script, the
  BigFloat Faddeeva script and the backend script green; the kick fingerprint's digests moved by the fraction and the
  series, each listed in the report.

### 2.2 Unit D (high): the declarations' findings

Commits `56c13f59`, `e77db998`, `ada71a6a`, `7d7eb3b0`, `723322a1`, `49e84d64`, `2d619513` (report `7fa7721f`).

- **The Float32 face cause removed** (the owner's answer 5): it bounded nothing on the base; the one instance it covered
  keeps z bounded by the misaligned curved element's cause.
- **RV2-10:** every lattice-magnet declaration gated on survival over the turns the reader judges (up to 3), read through
  the one `_ROUNDING_SURVIVAL` hook on the magnet as tracked, misalignment and tilt wraps included (the reviewer's RV3-3:
  F7's translated quadrupole had been read as surviving while its displaced beam lost 298 of 400 at turn 2). RV2-10's
  sbend red on the base (x 79.6 > 64), declared and green.
- **The translation** (the owner's answer 4): `DeclaredClass`'s `exact_scaled` keyword makes the bound b max(envX, 1);
  the translation 4096 so scaled, on x, px, y and py (px read B on a 2 m quadrupole k1 2.5 from 0.1 mm, RV3-4). F7's
  finding was the dying beam; survivors reach envX <= 1.57, so no instance reaches the absolute 4096 and a reader-level
  test drives the scaled branch (RV3-10: 32768 ulps green under 4096 x 58, 2^24 red, red with the scaling disabled).
- **The pitched frame (RV2-12, F2's finding 3):** a declared CPU-against-CUDA bound, 16384 by the rule (worst 3348 /
  3582), scaled by the quantum ulp(sin pitch) / ulp(sin 10 mrad) and declared from a pitch sine of 2^-14 (the reviewer's
  RV3-2: the first form, constant at any pitch, let a planted 4096-ulp device defect through at 1e-6 that the base caught
  at 256); on a line holding a pitched member G stays judged, its bound per coordinate max(32 max(envT, 1), the member's
  floor) (RV3-12: the member rule had turned G NOT JUDGED on every line holding a magnet pitched 6.1e-5 or more; the
  reviewer's planted-line table now equals the base's in both precisions). The exact bound 8192 -> 32768 by the rule
  (worst 6179 / 7801). Beyond 10 mrad a documented limit (B growing with the pitch's quantum to 1.2e4 / 1.4e4 at 40 to
  70 mrad), its beyond rows kept.
- **The quarter turn with a kick (F2's finding 1):** a band reaching 4.4e4 to 5.4e5 ulps (a bound of 2^21 to 2^22): a
  documented limit, the quarter-turn declaration narrowed to bodies without kicks (N = 0, NC = 0) turning at least 1.56
  rad per pass, its bounds unchanged; the limit stated by total angle per pass and step count, "more steps" withdrawn as
  a remedy (the reviewer's RV3-5: D's 12.4-rad body re-stepped to 11, 16 and 20 steps read worse). F2's magnet a beyond
  row asserted undeclared.
- **Re-derived by the rule:** the misaligned curved element (8192, 8192) -> (16384, 65536) (Float32 15200 ulps on a 3 m
  bend); the many-steps regime's py measured A (at most 0.24), not added; the quarter turn's 65536 kept at twice the
  rule (small observation (4): the 400-particle worst 5690 to 6647). The bounds tripwire credits every cause naming a
  coordinate with that coordinate's readings, and a new check requires every cause to bound something.
- Runs: on the rebased head `2d619513`, CUDA active, both rounding files and core, 44 units, 0 violations, 24.9 min; with
  CUDA hidden on `93ed1fa3`, 44 units, 0 violations; `elements_tracking` with both on `8b0be643`. Not run on the rebased
  head with CUDA hidden (the rebase had no conflict).

### 2.3 Unit S (high): the solenoid with a multipole and the small ones

Commits `60c85020` to `999b8340` (twelve; report `bc63cee7`).

- **RV2-11:** `_rounding_instance_set(T; labels)` returns the rows with the moved and stale pins; the suite judges every
  row, a moved one at min(pinned, derived) turns, the turns testset red by name per moved row; the validation scripts keep
  the refusal. With F4's planted defect: judge 1164/1164, declarations 81/81, the turns block red on exactly the 7 rows.
- **RV2-2:** `_faddeeva_dw` picks its form by |z| (the identity below 1, the derivative of Weideman's form at N = 48 to
  |z|^2 45 / 25, the asymptotic series above, the reflection's derivative below the real axis): against the 256-bit w' at
  most 6.65 eps (Float64) and 0.49 (Float32) on |z| 1e-3 to 1e4 (the base 2.5e8 / 1.9e8), second derivatives 12.8 / 6.7
  (1.5e12); the kick's Jacobian at eta 0.001 82535 -> 8061 eps on W's w; the seam's numbers stated (RV3-11). A testset
  red on the base.
- **The solenoid (F2's finding 2, F7's finding 3, the owner's answer 4):** measured on 1432 band and 468 length instances
  (both precisions and arms, N 2000, every turn to 3): the pi band's declaration covers the plain solenoid and any
  solenoid at nst 1 (the first form's plain-only scope left a declared magnet red, RV3-13), the band -0.13 / +0.16 rad
  about pi per body step (the plain solenoid read B undeclared at 3.25 rad on the base, RV3-14), its bound split on |ks|
  (RV3-17): 2048 up to 8.5 /m (worst 404 / 279 ulps), 16384 to 140 /m (worst 3012 / 3008), undeclared above (a 0.03 m
  solenoid at pi reads 4103, a documented limit). A solenoid with multipoles at nst >= 2 is a documented limit (B from 1
  to 1.5 rad per step, growing with nst); six Float32 instances at nst 1 just above the band documented.
- **The small ones:** RV2-13 (w(Inf, Inf) = 0 in both precisions; the "no Float64 operation" claim scoped above the real
  axis; the host-IR check reads every invoked method's IR, `dump_module` showing a non-inlined helper only as a
  `declare`); RV2-4 (the Forest-Ruth tripwire parses every `_FR_*` occurrence against an allow-list: 8 of RV2's 8
  synthetic spellings, the old pattern 1); the near-round moments' series sized to the precision (Float32 and Float64
  bitwise unchanged, 256 bits 2^-58.5 -> 2^-252.6); the reader's numbers printed through the correctly rounded decimal.
- Runs: on `999b8340`, CUDA active: `rounding_float64` 12 units, 3753 passes, 25.0 min; `rounding_float32` 32 units, 3545 passes, 22.1 min, and `elements_tracking` 163 units, 8128 passes, 22.9 min (both
  with core, 0 exactly-once violations), finished after S reported and read by the coordinator.

### 2.4 Unit P (high): the pitched frame's exact bound where its B begins

Commits `fdd0c4cb`, `0ba4af3c`, cherry-picked as `f664917a`, `18fb20c2` (report `4fedff2e`), for the reviewer's RV3-20
(Minor: D's exact bound 32768 held at any pitch, so X stopped reading x, px and py of every slightly pitched magnet) and
RV3-19 (Note: the kicked body's limit misquoted D's scan). The reviewer corrected its own lead before P landed: z needs a
bound at every pitch in Float64.

- **The scan:** 2000 particles, both arms, every turn to 3; pitches 1e-8 to 10 mrad (12 below 2^-14, 18 above, dense
  from 2e-5 to 1e-3); 14 magnets of 0.2 to 3 m pitched in x, in y and in both (quadrupoles, sextupoles, octupoles,
  multipoles, bends), 6 m and 10 m straight magnets, offset-only frames. The threshold at 2^-14 failed (a 3 m octupole of
  k3 300 pitched in x and y read py 1.08 of X at 6.1e-5); below **2^-15** x, px and py read at most 0.46 / 0.26 of X
  (Float64 / Float32, magnets to 10 m), Float32 z 0.50, curved py 0.18; Float64 z reads B at every pitch from 1e-8.
- **The mechanism of z's B:** `_misalign_frames` forms the faces' s-offset as `L/2 - (L/2) cos p`, off by an ulp of
  L/2 at any pitch in Float64 (194 ulps of z's scale per pass on a 3 m quadrupole); in Float32 `cos p` rounds to 1 below
  about 3e-4 and the offset to 0 (its error L p^2 / 4).
- **Two causes replace "a pitched frame":** the momenta (x, px, py; exact 32768 from a pitch sine of 2^-15, D's
  CPU-against-CUDA bound unchanged from 2^-14) and the faces' offset (z; exact 8192 at any pitch in Float64, 4096 from
  2^-15 in Float32; no CPU-against-CUDA bound, G judges z, at most 22 ulps). Between 2^-15 and 2^-14 CPU and CUDA differ
  by at most 25 ulps (G 0.78). The misaligned curved element's Float64 bound 16384 -> 32768 (below 2^-15 a pitched
  bend's x and px are its alone: a 3 m bend pitched 3e-7 reads px 4565). D's Float32 finding resolved (the offset-only
  bend's pitch sine 7.45e-9 under no pitched cause, py read by X and green). Two rows (a 3 m quadrupole pitched 0.02 and
  1 mrad in x and y). Red first on `bc63cee7`'s source: 26 pass / 20 fail (Float64), 27 / 20 (Float32).
- **RV3-19:** below the many-steps edge a kicked body reads A up to 8 rad per pass (at most 0.978 / 0.998 at 6 rad with
  24 steps), B beyond 8 rad (1.11 to 2.29 at 12.4 rad; at 2 steps from 8 rad); D's unfinished Float32 points measured.
- Runs on `fdd0c4cb` (its source equal to `f664917a`'s), from a detached worktree under `/tmp`: both rounding files and
  core with CUDA active, 46 units, 0 exactly-once violations, 26.8 min; again with CUDA hidden, 46 units, 0 violations,
  23.7 min (the CPU-against-CUDA bounds named NOT JUDGED). The reviewer re-read P's commit with its pitch probes: no
  violation.

## 3. The third review pass

Reviewer RV3 (xhigh, node 1; [leads](simplification_batch_s4_2026_12_13_evidence/RV3/RV3_leads.md),
[report](simplification_batch_s4_2026_12_13_evidence/RV3/report.md)), launched with the units, read each unit's commits
and, twice, a unit's working tree before it committed; its leads went to the units through the coordinator while they
ran, so every Major and Minor was fixed on its unit's branch before landing. 20 leads: 0 Critical, 4 Major (RV3-1 the
wide beam's limit was w's error near the origin; RV3-2 a CPU-against-CUDA bound constant in pitch blinded G; RV3-3 a
survival check on the bare magnet; RV3-12 the member rule silencing G on whole lines), 7 Minor (RV3-4, -5, -10, -13,
-14, -15, -20), 9 Note; RV3-18 (the series' warp divergence) open. Both rounding files with CUDA hidden on the integrated
tree of W, D and S (`999b8340`, exported outside any checkout): 38 and 32 units, 3751 and 3542 passes, 0 exactly-once
violations, 21.0 and 17.2 min; the base the same way 37 and 32 units. Not covered: CUDA-active suite runs, P's delta in
the rounding files, the other suite files, several units' claims read on the commit without a re-run.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The handoff's split rebalanced before launch: the solenoid with a multipole to S (a file of its own, `solenoid.jl`),
  RV2-10 and the face cause to D (the declarations' code), RV2-2 and RV2-13 to S, the wide strong beam to W (the strong
  beam's declarations in one unit's hands).
- RV3-1's near-origin w taken as a w-accuracy fix under the owner's standing answer (one Float64-accurate w on both
  backends), not a kernel rewrite; a stop at 2x the kick's cost; landed at +40% on the elliptic Float64 GPU kick (the
  price an owner item).
- RV3-10: the translation's scaled bound kept (the owner's answer) with a reader-level test for its branch, F7's finding
  closed as the dying beam it was.
- RV3-12: D's choice between a line floor and an envT that sees the quantum left to D's measurement (it chose the floor).
- RV3-20 fixed in the session by a fourth unit (P) rather than carried: D's widened exact bound held at any pitch made the
  session's own tree read less than the base on slightly pitched magnets.
- The units integrated in the order they finished; W cherry-picked, D and S rebased by themselves onto `main` (their
  conflicts in `_rounding_declaration_beyond_rows` and the witness table resolved by the unit that knew both intents).

## 5. Measurements

Each unit's report carries its tables with probes and outputs. Timings on a shared machine (up to five Julia processes,
the GPU shared; each GPU timing names its co-tenants). The rounding files' minutes in the units' runs: `rounding_float64`
21.0 to 27.3 min, `rounding_float32` 17.2 to 24.9, with other units' processes beside them.

## 6. The gate

The session touches `src/` (the Float64 w(z) both backends evaluate, CUDA-reachable; the strong beam's near-round
switch and declarations; the declared classes, their guards and bounds; the reader's G, its line floor, its instance set
and survival; the solenoid's and the misalignment's declarations; the ForwardDiff extension's rule), tests (the rounding
files, the common helpers, `elements_tracking.jl`), validation (the near-round calibration) and documentation: the
matrix's rows for element kernels, contracts and acceptance, CUDA-reachable code and concurrency surfaces; the full gate,
CUDA active. It ran in its parallel form, CUDA active, in the coordinator's depot, from a detached worktree under `/tmp`
of the commit carrying this record and the next handoff (the session's final tree), preceded by `only=core` on the same
tree (`result/simplification_batch_s4_2026_12_13/gates/run_gate.sh`, logs `only_core_<commit>.log` and
`full_gate_<commit>.log` there; the scripts copied in the evidence directory's `coordinator/`); beside it, both rounding
files with `CUDA_VISIBLE_DEVICES=` on the same commit (`run_cpu_only_both.sh`, logs `cpu_only_rounding_float*_<commit>.log`),
since the session changed checks that read CUDA quantities (the lesson of CI run 528). A pre-gate of the same form ran
on `4fedff2e` (every unit landed, before this record) while the ledger was written. The push followed only a green gate;
a red one would have stopped it and been recorded in the next handoff. The AVX2 arm: the push's CI run stands in for
it.

## 7. Questions for the owner (the next handoff asks them)

1. The next session: plan step (10), the turn-modulation redesign's design note (the plan of record), as before.
2. The near-origin series' price (row "The near-origin series costs the elliptic Float64 GPU kick 40% by warp
   divergence"): accept, or RV3-18's single Horner loop over per-lane coefficient tables measured as a small batch.
3. The kernel rewrites proposed (row "Kernel rewrites proposed by the simplification batch's fourth session"): the near-
   axis quadrature, the quarter-turn bend, the pitched exit face, the curved element's frame change, the translation's
   steering, the multipole solenoid's Strang loop: which, if any, and when; each would remove a declaration or a
   documented limit.
4. Carried: the Perlmutter harness.

## 8. Ledger

Closed into the archive (section "Rows closed by the simplification batch's fourth session"): "The rounding policy's
simplification batch" (the batch done in four sessions), "A stepped bend whose kick carries a gradient ..." (D, P), "A
solenoid with a multipole ..." (S), "The pitched frame: CPU and CUDA differ beyond G ..." (D, P), "The Float32-accurate
w(z)'s prices ..." (the owner's answer 3), "Johnson's continued fraction ..." (W), "The Faddeeva function's ForwardDiff
rule ..." (S), "A lattice magnet surviving fewer than 3 turns ..." (D), "One row off its pinned turns ..." (S), "G's
envT misses a coordinate quantized ..." (D), "A strong translated quadrupole ..." (D), "Small observations of the
simplification batch's third session" (its items done; (1), (2), (5), (8) carried). Marked: the plan of record (next,
step (10)), "The strong beam's Faddeeva difference loses digits ..." (W), "A drift-kick or `:exact` body of many steps
..." (D, P), "A misaligned curved element's frame change ..." (D, P), "Moderate cancellations the rounding triage found"
(D, P, S), "A wide Float64 strong beam ..." (W: open, named by the wide core's cause). Opened: "The near-origin series
costs the elliptic Float64 GPU kick 40% by warp divergence" (an owner item), "Kernel rewrites proposed by the
simplification batch's fourth session" (seven proposals, owner items), "Small observations of the simplification
batch's fourth session". The todo header's latest closure points here. Index: this record and the evidence directory in
`../README.md` (the directory's marker on the base `04d71c19`). Lessons: in `../experiences.md`, from "A limit is the
formula's only once every approximate function in it reads exact" on. The design note's "as landed" line names the
session's units. At the approval: CI run 530 in the archive's CI table (`3055bb5b`).

## 9. Not verified

- CI's conditions beyond the two rounding files: only those two ran with CUDA hidden (by the reviewer on `999b8340`, by
  unit P on `fdd0c4cb`, beside the gate on the final tree); the other files' CPU arms are CI's to run.
- `validation/tracking_backend_consistency.jl` on unit P's two new rows (the script reads the set; the gate's
  `cuda_validation.jl` runs it at its own settings).
- The validation scripts beyond those each unit names: the triage's full mode, `lattice_cells.jl`,
  `lattice_magnet_fingerprint.jl`; W's scripts on `3b78067c` itself (its source differs from `2982862f` in
  declarations, comments and one row).
- Every timing on a shared machine; no data-centre GPU measured; RV3-18's sorted timing is a probe, not a kernel.
- D's findings the reviewer did not reproduce (a wrapped line's survival read bare; a reference keeping no particle read
  as a failed verification): rows, not fixed.
- One-thread runs.
- The Perlmutter harness (carried).

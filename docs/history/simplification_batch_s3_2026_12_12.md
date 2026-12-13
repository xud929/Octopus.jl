# The rounding simplification batch, third session (2026-12-12): the review's fixes, the owner's answers 1 and 4, the second review pass

The batch's third session under `docs/design/rounding_simplification.md` (the note; its section 11: "the third the fixes
and the gate"), approved with changes at the session's interview ([handoff](../HANDOFF.md) of `6829867`, section 8).
Evidence: [`simplification_batch_s3_2026_12_12_evidence/`](simplification_batch_s3_2026_12_12_evidence/README.md).
Predecessor: [the second session](simplification_batch_s2_2026_12_11.md).

## 1. The interview and CI run 527

Section 1 of the handoff of `2d2b1ed` verified with no difference (`main` level with `origin/main` at `2d2b1ed` after a
fetch, the tree clean, the main checkout and `paper-cpc` the only worktrees, no job running, the GPU idle). CI run 527
(id 48970387114, `2d2b1ed`) read green before the questions: 62 min 58 s, six shards 30 min 8 s to 62 min 32 s; the
first CI run of the two rounding files, their CPU halves 12.9 and 12.2 min against the 18.9 and 16.9 the minutes table's
cpu column held; `elements_tracking.jl` 21.9 against run 526's 22.5. Recorded in the ledger archive's CI table.

The owner's answers, one interview (the handoff's section 8): (1) the Float32 strong beam on the GPU: a Float32-accurate
w(z) in Float32 arithmetic, designed and measured this session and landed if it holds (not the recommended Float64
evaluation); (2) RV-3's two bounds re-derived by the rule, a B at 1.03 to 1.75 of the bound kept declared; (3) a
ring-level check of the drift-kick step designed as a later analysis (not documentation alone); (4) the warning's loss
rule measured at 0.1 m for both models and adopted if clean; (5) scope and setup as recommended; (6) push on a green gate;
(7) the Perlmutter harness carried. Committed as `6829867` with CI run 527 and the answers on their rows.

The coordinator's first commits: `05afd5a` (`test/suite_minutes.tsv` rewritten from the second session's gate and CI
run 527's join notice: the row "Small observations of the simplification batch's second session", item (14)) and
`df4f7f0` (the evidence directory indexed before the units started, so no unit adds its own copy).

## 2. The work

Six fix units, one reviewer, then a seventh fix unit for the reviewer's RV2-9 (Claude Opus 5.5), each in an agent worktree and a depot of its own
(`result/simplification_batch_s3_2026_12_12/bin/jl-*`), launched together on `df4f7f0`: F1 (xhigh, node 0: the reader's
verification, scale and suppressing branches: RV-2, RV-5, RV-7, RV-9, RV-11's third part, RV-12, RV-17), F2 (high, node
0: the declarations' bounds, guards and witnesses: RV-3, RV-4, RV-8, RV-11's first two parts, RV-13, the small
observations (3) to (7)), F3 (high, node 1: the widening through T, the backend script's reasons, MPFR's caches: RV-6,
RV-16, RV-10), F4 (high, node 1: the rows' turns and stream ids, the kick fingerprint: RV-14, RV-15, observation (8)), F5
(high, node 1: the owner's answers 4 and 3 on the warning), F6 (node 0 with the GPU's timing priority: the owner's answer
1), the reviewer RV2 (xhigh, node 1: the second pass). Briefs in `result/simplification_batch_s3_2026_12_12/briefs/`
(copied into the evidence's `coordinator/`).

Each unit committed on its branch; the coordinator fast-forwarded or cherry-picked it onto `main` in the order the units
finished (F5, F4, F2, F6, F1, F3), told the running units and the reviewer what had landed (each running unit rebased),
saved each report from the unit's final message (the harness refused a subagent's own `report.md`, except F6's) and
retired each worktree, branch and depot.

### 2.1 Unit F5: the warning's loss rule at 0.1 m (`4be8c1d`; high; the owner's answers 4 and 3)

C3o reads a probe lost beyond 0.1 m (`_DK_SURVIVAL_LOSS`) for the drift-kick magnet and its twin alike. Every count of
U6 and U7 reproduced first on the base (27,548 magnets; the implementation's verdict equal to the harness's on all).
Off-axis survivals 212 -> 0; against the truth at 0.1 m no silent loss added on any grid (14 of 662 silent, 431 with the
old criterion), false alarms 0 of 2930; against the 1 m truth 168 losses become silent (each an off-axis twin) and 520 new
warnings are probes beyond 0.1 m; 0.2 m keeps 72 off-axis survivals, 0.05 m leaves two 1 m-warned losses silent: neither
adopted. Adopted on the owner's rule. The order-2 row's eight are silent now (their twins lose the probe beyond 0.1 m),
R1-1's losses warn and its two survivors warn; the ESR and HSR silent; remedies up to nst 62 on order-2 rectangular bends
(a small observation). Answer 3: the warning's docstring and the theory note state the single-magnet limit and name the
ring-level row. Three warning testsets re-pointed (red 31/59/58 with 7/5/16 failures on the base), one new.

### 2.2 Unit F4: the rows' turns and stream ids, the kick fingerprint (`fbcf4e4`, `11374c9`, `2aa53f5`, `8b6807e`; high)

RV-14: `_ROUNDING_ROW_TURNS` pins the 14 rows whose turns are not 3 (1 turn: the five accelerating-cavity lines and the
0.5 rad per step body; 2: the composed line, two Forest-Ruth pure dipoles, the order-2 survival edge, the four strong long
magnets), `_rounding_turns_problems` refuses a build naming every moved row, the survival check reached through a
`ScopedValue` hook (a survival cut one pass short red by name; on the base the long quadrupole's row went from 2 to 1 turn
silently). RV-15: `_ROUNDING_STREAM_IDS` gives the six drawing rows fixed ids claimed through `claim_rng_id!`; every row
the same instance in any build (274 of 274 against 268 on the base), tested over all rows built alone and a second whole
build. The kick fingerprint across U3: all ten configurations move, and restoring `erfcx(-im z)` reproduces `41d30e9`'s ten
lines bit for bit: every move is U3's w(z) (the largest, 1.57e-12 of x's scale, a configuration carrying particles to 4 m).

### 2.3 Unit F2: the declared classes' guards, bounds and witnesses (`1782a0b`, `a0fca9f`, `3997243`; high)

The base re-read first (both precisions, both arms, N = 400 and 2000, turns 1 to 3). RV-3 by the owner's answer 2: the
near-round Float64 exact bound 8192 -> 1024, the skew body's Float32 2048 -> 1024, the near-round witness at 1.03 kept
declared; every bound now the census's rule per cause and per coordinate. RV-4: guards compared in the op's own precision
and moved to their measured onsets: near round eta < 0.08 (was 0.2), many steps nst >= 64 in Float64 and >= 24 in Float32
(was 32; Float32 nst 24 was an undeclared B on the base), pitched frame (0.1 mrad, 10 mrad], translation > 0.5 mm (was
0.1 mm), solenoid within 0.1 rad of pi (was >= 3.0), patch on max offset x max angle > 1 mm, skew content |ks[n >= 2]| >
0.03 at order 4 only; the quarter turn and the misaligned curved element kept, with the factor stated (their B comes and
goes with the parameters). RV-13: `DeclaredClass` keeps its causes, a coordinate bounded by the causes that name it.
RV-8: the marker rows on a misaligned quadrupole and crab dispersions, edge rows added (284 rows per precision); the
magnets beyond 10 mrad read B (1164 / 761 ulps) and stay out of the set as undeclared witnesses. RV-11: the witness
table's precisions derived, the hand list of todo titles removed, a tripwire holding each bound within twice the rule
from the suite's own reading; observation (7): no `docs/todo.md`, a named skip. Red first 16 of 17 on the base. Findings
not fixed: section 7 and the ledger.

### 2.4 Unit F6: a Float32-accurate w(z) in Float32 arithmetic (`61bf9e7`, `4fde59f`; the owner's answer 1)

Step 1 located the error: w's own Float32 rounding (3.4 to 4.7 eps) amplified about 1/eta by the difference (host X 0.86
to 1.22 with w in Float32 and everything else in Float64; 0.13 to 0.29 with w in Float64). Candidates measured for
accuracy against the 256-bit w over 300,000 points (U3's grids, a [0, 60] x [0, 20] sweep, 126,333 near-round arguments),
the GPU kick and ring turn, and the host call. Landed: Weideman's form at N = 22, L = 3.9441538f0 (coefficients in 512
bits, one source) below |z| = 6, the asymptotic series at 8 terms above; error-free pairs where the rounding is made (u, Z,
the last 8 Horner steps, the final combination); products as `fma(a, b, 0)` because the GPU compiler contracts a plain
product feeding an add. 0.4989 eps at most; every Float32 strong-beam row within X and G on both arms with no Float32
declaration (host X 0.288, CUDA 0.240, G 0.578 at N = 2000, every reading equal to the Float64 evaluation's); the Float32
GPU turn 5.04 to 5.47 ns (committed Float64 evaluation 23.6 to 24.1, before U3 5.79 to 6.11); no `double` in the device
IR, no `.f64` in the PTX; Float64 bitwise unchanged. Prices (owner items): the Float32 CPU kick 43 to 45 / 35 ns against
35 / 24 to 25, the lower half plane's reflection up to 36 eps.

### 2.5 Unit F1: the reader's verification, scale and suppressing branches (`9ceb52a` .. `dc48685`; xhigh)

RV-2: `_exact_reference_check` nudges each input coordinate alone on 16 kept particles by 2^-180 and a central +-2^-40, the
response ratio 2^140 within 2^-20 above a floor; census over every row: genuine worst 1.06e-8 / 2.15e-8, narrowed w(z)
25 of 25, `_asin_or_dead` 4 of 4, `_ps_or_dead` 190 of 193 (benign misses); a one-sided large step mis-read a crab cavity
at 50 THz (1.04e-6), hence the central difference; +56 s per rounding file; CHECK lines per instance. RV-5: per-particle
peaks folded over the reference's kept particles (RV's 300-ulp defect read 25 ulps green on the base, 200.3 red here).
RV-17: the reader's G through `_rounding_g`, the member rule once; a one-sided loss red. RV-9/RV-12: losses attributed
from the task's loss record, "nothing judged" red, every unjudged turn and a `:cpu` row's G named. RV-7: witnesses (12)a-e
(a category C thin RF cavity at 100 THz, envX 2.1e4). RV-11's third part: `_rounding_verdict`, the one rule for the suite
and the triage (a declared no-route reason named). Finding: `_near_round_moments_0_6` truncates in BigFloat (2^-60.9).

### 2.6 Unit F3: the widening, the backend script's reasons, MPFR's caches (`1ef3091e` .. `287bcf6a`; high)

RV-6: inside the draw seam a BigFloat `SpectralNoise` synthesises the arm's table in S and widens it exactly (rounding
sigma and the band through Float32 first would synthesise a different table: 35 of 64 entries), `_widening_kept_fields`
names the floats the rule keeps; knob expressions resolved then rounded through S (`_resolve_knob_value`, one body;
`resolve_knobs` evaluates each knob once again after F3's own regression); a tripwire on the widened spec of 280 spec
instances per precision, the fallback's users listed, RV's three cases equal to the arm entry by entry. RV-16: the backend
script accepts only the declared-member reason and fails naming any other (its base let a beam killed whole pass), its
phrase checked against the reader at start-up, the reader's file found through `@__DIR__` in script mode (F3's own
defect, found by its whole run). RV-10: MPFR's caches warmed to 4096 bits in `__init__` (4.3 ms of a 520 to 550 ms load);
today's design forms read none of the four constants (the warm guards a future form). Runs on its tree: the rounding
files, `elements_tracking`, the backend script whole (282 + 282 within G) green.

### 2.7 Coordinator

The approval, CI run 527 and the answers on their rows (`6829867`); the minutes table (`05afd5a`); the evidence
directory indexed before the units (`df4f7f0`); seven briefs; each unit's integration and report; the first ledger pass
(`48f9990f`); the rounding files and `elements_tracking` on the integrated tree of the six fix units (`e50a223a`, from a detached worktree, node 0, CUDA active: `rounding_float64.jl` ok 24.3 min, `rounding_float32.jl` ok 22.1, `elements_tracking.jl` ok 24.5, `core.jl` ok beside each, 0 exactly-once violations; logs `result/simplification_batch_s3_2026_12_12/gates/only_*_e50a223a.log`); the second ledger pass (`5bd3d541`); the design note's "as landed" line; the
record, the lessons, the handoff, the gate.

### 2.8 Unit F7: the guards F2 narrowed, back where no B is left undeclared (`3d98a2d3`, `43a1561c`; high; lead RV2-9)

Launched after the second pass's leads, on `687f14d4`. The edge rule (the coordinator's, from F2's brief and RV2's
direction): the base's edge with the factor stated, unless a dense scan of long and strong magnets reads every instance
beyond a narrower edge at most about 0.8. Pitched frame: any pitch sine above 0 (a 3 m quadrupole reads 5.3 to 8.3 times
the bound from a pitch of 1e-7), the factor 13 stated; translation above 0.1 mm (0.02 to 0.1 mm read at most 0.24), the
factor 53; the drift-kick content guard as the base's (skew content B from k1s 0.01), the factor 85 / 43 at order 2; many
steps from 32 in Float64 and 20 in Float32 (F2's 24 left a B at 22 and 23), the factor 27; near round below eta 0.2 (B at
0.1, 0.12 and 0.13 on three of five beams), the factor 11. F2's comparisons in the op's precision, per-cause bounds and the
patch's edge kept. RV2's six cases rows of the set (284 -> 291 rows per precision) or witnesses, a structural testset (19
assertions, red 0 of 19 on the base), the drift-kick declaration testset back on the content guard (red 46 / 13 / 1 on the
base, green 60). No bound or pin moved. RV2-3: the near-round theory note's factors made true (40.53 / 2.945, measured on
the elliptical side's outer error; the Float64 factor the continued fraction's truncation, RV2-1). Runs on its tree: the
two rounding files whole (22.7, 20.9 min), `elements_tracking` (22.2), `core`. Findings not fixed: a strong translated
quadrupole beyond the translation's absolute bound while X passes it; a wide Float64 strong beam B outside every
declaration; the solenoid's x and y outside F2's band; the Float32 many-steps edge's small margin.

## 3. The review's second pass

Reviewer RV2 (xhigh, node 1), launched with the units, read-only but for its evidence
([leads](simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md),
[report](simplification_batch_s3_2026_12_12_evidence/RV2/report.md)): U3 and U5 with the neighbour audit of the w(z) (both
backends, the ForwardDiff rule, the near-round path), of the Forest-Ruth helper and of the misaligned identity, then each
fix unit as it landed, then the two rounding files on the integrated code (green: 3384 and 3269 passes, no instance red).
0 Critical, 2 Major, 4 Minor, 7 Note. **RV2-1** (Major, pre-existing): Johnson's continued fraction with his fitted term
count reads up to 23.5 eps (30.6 at a random point) for 20 <= |z| < 160 (the base's `erfcx` the same); one more term
brings it to 1.48, but then the near-round validation's Float64 conditioning factor falls from 40.53 to 3.84 and its floor
goes red: the factor 64 calibrates the fraction's truncation; no instance of the set reaches the zone; a row and an owner
question. **RV2-9** (Major, unit F2's): five narrowed guards leave a B undeclared just outside their new edges (a 3 m
quadrupole pitched 0.7e-4, a 2 m sextupole pitched 5e-5, eta 0.085, a Float32 octupole offset 0.45 mm, skew content 0.025,
and F2's own many-steps magnet at 5 of 7 step counts between 48 and 64), declared and green on the base: fixed in the
session by unit F7 (section 2.8). Minor: RV2-2 (the ForwardDiff rule cancels as |z| grows, up to 2.1e5 eps at eta 0.001),
RV2-10 (declarations gated on survival at 3 turns while a row is read at the turns it survives), RV2-12 (G's envT a
lottery on a coordinate quantized by a large intermediate: F2's finding 3 explained), RV2-8 (F1/F2's per-coordinate bound
reaching G: resolved on `main`). Notes RV2-3 to RV2-7, RV2-11, RV2-13. Found sound: U3's Float64 function elsewhere, U5's
helper and identity, F1's verification (the band witness still refused), F3's widening, F4's pins and ids, F6's function
(at most 0.488 eps on the reviewer's grids, no Float64 operation in the Float32 kick's device IR).

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The handoff's F1 to F4 regrouped by file: RV-17 to F1 (`_rounding_g` lives in the reader's file), RV-9 to F1 (the
  reader's loss comparison), RV-8 and RV-11's first two parts to F2 (the rows and the witness table that serve the
  declarations), RV-14 and RV-15 to F4 (the instance set's builder), RV-10 to F3; two new units for the owner's answers 1
  (F6) and 4 (F5); the reviewer launched with the units, on U3 and U5 first, the fixes as they land.
- F6's acceptance conditions (every Float32 strong-beam row within X and G on both arms with no Float32 declaration,
  reading at most about 0.7 of the bound at N = 2000; w at most about 1 eps of Float32; the Float64 path bitwise
  unchanged; the calibration passing; the GPU turn substantially below 24.0 ns): the coordinator's reading of "lands it
  if it holds".
- F5's adoption rule: the owner's (no new silent loss, the off-axis survivals removed), false alarms reported beside it;
  0.05 and 0.2 m measured as sensitivity only, never adopted without the owner.
- `test/suite_minutes.tsv` rewritten by the coordinator at the start (a mechanical step; CI's shards of this push use it).
- RV2-9 fixed in the session by a seventh unit (F7, high) rather than carried: it was the session's own regression (F2's
  edges left instances undeclared that the base declared), so the push would otherwise have carried it. RV2-1 carried: a
  pre-existing accuracy gap whose fix moves the near-round Float64 calibration, a decision for the owner.
- The integration order was the order the units finished; each running unit was told what landed and rebased (F1 resolved
  F2's per-coordinate edits in its half of the reader); F3 had rebased onto the coordinator's ledger commit, so its branch
  fast-forwarded (a cherry-pick of it started empty and was aborted).
- The superseded run of the rounding files on `b2d7f4d` (stopped after 5 minutes when F3 landed) kept under
  `gates/superseded/`.

## 5. Measurements

Each unit's report carries its tables with probes and outputs; the numbers above are theirs. Timings on a shared machine
(up to seven Julia processes; the GPU shared, unit F6 timing with the co-tenants named and idle at each measurement).
F6's GPU turn: three runs, every variant in one process. F5's compile costs pinned to one core under a load of 22 to 27.
F1's nudge cost from the census (83.8 / 85.2 s against 27.8 / 29.4 per precision). F3's `__init__` by `@time_imports`.
The suite minutes per file read in each unit's `only=` runs: `rounding_float64` 20.1 to 23.2 min, `rounding_float32`
18.4 to 21.9, `elements_tracking` 19.7 to 22.9, with other units' processes beside them.

## 6. The gate

The session touches `src/` (the reader, its verification and its element-boundary hook in the CPU route, a concurrency
surface; the declarations and their guards; the widening through T; MPFR's warming at load; the warning's loss rule; the
Float32 Faddeeva function both backends evaluate, CUDA-reachable; the knobs' resolution), tests (the rounding files, the
common helpers, `elements_tracking.jl`, the minutes table), validation scripts (the backend script, the triage, the
near-round calibration's comment) and documentation: the matrix's rows for element kernels, contracts and acceptance,
public numerics, CUDA-reachable code, concurrency surfaces and test infrastructure; the full gate, CUDA active. It ran in
its parallel form, CUDA active, in the coordinator's depot (`result/simplification_batch_s3_2026_12_12/bin/jl-CO`), from a
detached worktree of the commit carrying this record and the next handoff, the session's final tree, preceded by
`only=core` on the same tree (`result/simplification_batch_s3_2026_12_12/gates/run_gate.sh`; logs `only_core_<commit>.log`
and `full_gate_<commit>.log` there). The push followed only a green gate; a red one would have stopped it and been recorded
in the next handoff. The AVX2 arm: the push's CI run stands in for it.

## 7. Questions for the owner (the next handoff asks them)

1. The next session: the batch's follow-ups (the rows below) or plan step (10), the turn-modulation redesign's design note.
2. RV2-1 (row "Johnson's continued fraction is not Float64-accurate at 20 <= |z| < 160 ..."): size the term count for
   Float64 and re-calibrate the near-round Float64 factor on the fixed w in the same change, or keep both.
3. The Float32-accurate w(z)'s prices (row "... the CPU kick and the lower half plane"): accept the slower Float32 CPU kick
   (43 to 45 / 35 ns against 35 / 24 to 25) for one function on both backends, and keep the lower half plane documented.
4. The declarations' findings: the stepped bend with a gradient near a quarter turn per step, the solenoid with a
   multipole, the pitched frame's CPU-CUDA gap and the range beyond 10 mrad (with RV2-12's envT), the translated strong
   quadrupole against an absolute bound (a bound scaled with envX?), the wide Float64 strong beam: measure and propose in a
   follow-up unit, each a declaration, a rewrite or a documented limit.
5. The Float32 face cause that never binds (small observation (3)): remove it.
6. RV2-2 (the ForwardDiff rule's derivative for large |z|), RV2-10 (the declarations' 3-turn survival gate), RV2-11 (one
   row off its pin: throw, or judge the rest).
7. Carried: the Perlmutter harness.

## 8. Ledger

Closed into the archive (section "Rows closed by the simplification batch's third session"): "The 256-bit reference's
verification cannot see a data path narrowed in code" (F1), "Two declared bounds are wider than the census's rule on the
integrated tree" (F2), "The Float32 strong beam on the GPU evaluates w(z) in Float64: a Float32 turn 4.3 times slower"
(F6), "The large-step warning's `:exact` twin keeps the probe on orbits far off axis" (F5), "Small observations of the
simplification batch's second session" (items done; (1) and (2) carried), "The simplification batch's first review pass:
its Minor and Note leads" (F1 to F4, F7). Opened: the quarter-turn body with a gradient, the solenoid with a multipole, the
pitched frame's CPU-CUDA gap and the range beyond 10 mrad (F2); the Float32 w(z)'s prices (F6); the third session's small
observations; Johnson's continued fraction (RV2-1), the ForwardDiff rule (RV2-2), the 3-turn survival gate (RV2-10), one
row off its pin (RV2-11), G's envT on a quantized coordinate (RV2-12); the translated strong quadrupole and the wide Float64
strong beam (F7). Marked: the plan of record and the simplification row (the batch done), the near-round, many-steps,
misaligned-curved, patch and skew rows (F2's guards, then F7's), the pitched-frame row (RV2-12). At the approval: CI run 527
in the archive's CI table. The open table: 66 rows at the session's start, 72 at its end (six closed, twelve opened). Index:
this record and the evidence directory in `../README.md`. Lessons: in `../experiences.md`, from "An edge read off a few
scan points is not an onset" on. The design note's "as landed" line names the session's units.

## 9. Not verified

- The second review pass did not re-review unit F7 (landed after it); F7's edges rest on its own dense scans (CPU arm but
  the strong beam), not on the CUDA arm of every scan.
- The validation scripts beyond those named in each unit's report: the triage's full mode, `lattice_cells.jl`,
  `lattice_magnet_fingerprint.jl` on the integrated tree (each unit ran the ones its change reached).
- Every timing on a shared machine (up to seven Julia processes, the GPU shared); F6's GPU turn with the co-tenants idle at
  each measurement; no data-centre GPU measured.
- One-thread runs (no unit judged one useful; the scale's 1-versus-4-worker invariance is a testset).
- RV2-1's fix, the declarations' findings, RV2-2, RV2-10 to RV2-12: rows, not done.
- The Perlmutter harness (carried).

## 10. Addendum (2026-12-13): CI run 528 red, and its fix

CI run 528 (id 49041548370, `bce06940`, the session's push) came back red on shards 5 and 6 (the owner's download of its
logs; copies in `result/simplification_batch_s3_2026_12_12/CI528/`): unit F2's new tripwire `rounding_suite_declared_bounds`
held each cause's CPU-against-CUDA bound to twice the rule from the suite's own CPU-against-CUDA readings, and on CI's
runners, which have no GPU, there are none: the rule was 0 and the assertion read `32768 <= 0` (the quarter turn, both
precisions) and `4096 <= 0` (many steps, Float32). Each rounding file stopped at that testset (9 later units of
`rounding_float64.jl` and 4 of `rounding_float32.jl` unrun, the join's 15 violations); shards 1 to 4 green (57 min 37 s).
Every run of the session, the units', the coordinator's and the gate's, had CUDA active, so none took that path; the
matrix's "CI has no GPU, so green CI covers CPU testsets only" has its converse, and a check reading a CUDA quantity needs
both.

The fix (`7ed58a5e`, `test/suite/common.jl`): without a CUDA arm the CPU-against-CUDA half is named ("NOT JUDGED: CUDA
inactive, no CPU-against-CUDA reading") and skipped visibly with its reason, as the suite's other CUDA-inactive branches
are; the exact half is judged either way, and with CUDA active nothing changes. Checked on `7ed58a5e` with CUDA hidden
(`CUDA_VISIBLE_DEVICES=`, CUDA.functional() false as on CI; `result/simplification_batch_s3_2026_12_12/gates/run_cpu_only.sh`,
logs `cpu_only_rounding_float*_7ed58a5e.log`): `rounding_float64.jl` ok, 11 units, 3479 passes, 2 broken (the reader's
CUDA-inactive skip and the quarter turn's NOT JUDGED), 20.3 min; `rounding_float32.jl` ok, 6 units, 3344 passes, 3 broken
(the reader's skip and the two NOT JUDGED), 16.4 min; `core.jl` ok beside each; every testset unit run exactly once. Then
the full gate in its parallel form, CUDA active, with `only=core` before it, on the commit carrying this addendum and the
updated handoff, before the push (logs `only_core_<commit>.log`, `full_gate_<commit>.log` beside the others). The lesson:
`../experiences.md`, "A check that reads a CUDA quantity needs a run without CUDA before the push". The archive's CI table
holds run 528.

## 11. Addendum (2026-12-13): CI run 529 green, and the gate's default worker count derived

CI run 529 (id 49066828101, `95768e2c`, the fix's push) came back green in 53 min 44 s, the rounding files whole on the
runner for the first time with the session's code (`rounding_float64.jl` 19.2 min, `rounding_float32.jl` 12.8; the
archive's CI table).

The owner asked, the same session, whether the parallel gate's cap of 8 workers was still needed, and then to change it
in the session. The cap's own reason (`test/runtests.jl`: "past which the critical path, the slowest file, no longer
moves") held when it was set (the parallel gate's stage 2: about 93 worker-minutes, `mpi.jl` 17 min the slowest) and no
longer did: the suite's files summed to 292.6 worker-minutes against a slowest file of 27.5, so 8 workers made the gate
wait on the cap. Measured on one tree (`95768e2c`, CUDA active, the host otherwise quiet, one after the other; evidence
`simplification_batch_s3_2026_12_12_evidence/coordinator/workers/`):

| workers at a time | wall | worker-minutes | the slowest file |
|---|---|---|---|
| 8 (the cap; the session's gate) | 37.3 min | 292.6 | `mpi.jl` 27.5 |
| 11 (the derived count) | 29.5 min | 300.5 | `cuda_validation.jl` 29.5 |
| 16 (the threads term alone) | 27.9 min | 311.7 | `cuda_validation.jl` 27.9 |

Every testset unit ran exactly once in each (905). At 11 and 16 the wall is the slowest file's own time (its CUDA arm
1749 and 1655 s), so the derived count takes nearly all of the gain with five fewer processes. The change (`test/runtests.jl`):
the third term of the default is derived at the run from the files it selected, `⌈their minutes in
test/suite_minutes.tsv (the run's device column) ÷ the slowest one's⌉`, beside half the host's threads per worker and one
worker per 6 GiB, at least 1; the banner prints each term; `parallel=<N>` still sets it; CI's four-core runners still get
one. `test/suite_minutes.tsv` rewritten from the session's gate (`95768e2c`, the cuda column) and CI run 529 (the cpu
column), which the derivation reads; `docs/design/testing_lanes.md` section 6 states the new default with these numbers.
The full gate ran at the new default on the commit carrying this addendum before its push (logs beside the others).

# The rounding policy's simplification batch: its design note (2026-12-11)

The session that wrote the design note of the rounding policy's simplification batch under the handoff the owner
approved on 2026-12-11 ([`../HANDOFF.md`](../HANDOFF.md) as it stood at `dbb3c88`, section 8): the note
[`../design/rounding_simplification.md`](../design/rounding_simplification.md) (proposed), the measurements it rests on
(the 256-bit routes of the strong beams, the drawing kinds and the runtime rows; case L's accumulation per element
pass; the gate cost of the generic rule), its independent review. No code changed. Evidence:
[`simplification_note_2026_12_11_evidence/`](simplification_note_2026_12_11_evidence/).

## 1. The interview and CI run 524

The state of the handoff's section 1 verified with no difference (`main` level with `origin/main` at `634d7d3`,
fetched; the tree clean; the worktrees the main checkout and `paper-cpc`; no job of the session's; the GPU idle). CI run
524 (id 48718885255, `634d7d3`) was still running at the interview and came back green: six shards and the join in
65 min 21 s, 05:12:13 to 06:17:34 UTC; shard 1's `mpi.jl` 61.3 min against 46.7 in run 523 while every other suite file
was flat or faster (`elements_tracking.jl` 17.7 against 22.9, `lattice_machine.jl` 15.7 against 21.2): an observation,
item (6) of the row "Small observations of plan step 9d" (whether the bends' formation at compile on every MPI rank
costs it, or the runner differed). The owner's answers (one interview, in two dialogs of four and three questions):
the setup as recommended (the note's author a subagent at max effort, one measuring unit in a worktree, one reviewer
at xhigh); (1) the large-step warning's trigger a survival criterion with its grid, not q; (2) the faces and the
dipole fringe from b0 + kn[1], PTC's total, confirmed against PTC's source; (3) the batch takes in all three
pre-existing items of plan step 9d; (4) the fresh formation's cost accepted; (5) the push on a green gate without asking
again; (6) the Perlmutter harness not yet run. Committed as `dbb3c88` with CI run 524 and the formation-cost row closed
into the archive.

## 2. The work

Three subagents (Claude Opus 5.5), each with a depot of its own (`result/simplification_note_2026_12_11/bin/jl-*`) and
a brief in the evidence (`probes/coordinator/brief_*.md`); every report and the leads were written by their authors
to the session's scratch and saved in the evidence (`reports/`, `review/`).

### 2.1 Unit M: the measurements (default effort, an agent worktree at `634d7d3`, probes only)

M1, the strong beams' 256-bit route: three seams, not the two the ledger named (`eigvals(::Symmetric{BigFloat})`,
whose only reader is the 6x6 covariance's PSD check at construction, the kernel diagonalizing the 2x2 position block
in closed form; `erfcx(::Complex{BigFloat})`; `_near_round_conditioning_factor`, which refuses BigFloat by name); a
256-bit w(z) (the Taylor series below |z| = 14.08 at a working precision raised by log2(e)|z|^2, the asymptotic series
above, the lower half plane by reflection) within 2^-256.1 of the 1024-bit series on 2508 points, 26 of 27 strong-beam
instances verified in 256 bits. Answer (8)'s numbers (2000 particles, 3 turns): the elliptic family in Float64 within
C_A max(envX, 1) with the host's `erfcx` (4.1 to 32.5 ulps of scale, 0.06 to 0.41 of the bound), outside it with the
device's Weideman form (229 to 1345, 2.5 to 17.2 times; the same form run on the host reproduces it: the algorithm, not
the device); Float32 within it with every algorithm; Weideman on both backends brings CPU against CUDA from 228 to
1332 down to 2 to 10 without moving either arm's distance from exact; BBSCL's tabulated w(z), emulated, is
Float32-grade (8.2e7 eps of w at worst in Float64). New: the Float64 near-round beams 134 to 1029 ulps of scale from
exact on both backends with either algorithm, a B (the unit read it as the near-round switch's balance at C_BE = 64;
the review located it in the plain Faddeeva difference, section 3). M2, the drawing kinds (rf and
crab modulation, the exciting radiation element in two forms): one seam serves all, the 256-bit run consuming the arm's
own draws widened exactly; all four A (1.4 to 4.5 ulps; the triage's 92 ulps for the Float32 radiation element was the
draw's rounding). M3, the other no-route rows (the runtime rf rows, the turn-table cavity, the particle tunes, the
composed line): all prototyped and measured A. M4, case L at 4, 8, 16 and 32 cells, 1, 3, 10, 20 turns, both
precisions: no fit in the class's per-turn scale (scatter x9 to x26, the scale dipping at some counts), d = 3.2 sqrt(P)
(Float64) and 4.0 sqrt(P) (Float32 against a reference built from Float32 parameters) in a steady scale; CPU against
CUDA within 1.62 envT everywhere; the fingerprint's `whole_line` now 70.0 / 134 ulps of z (Float64 / Float32; 345 to
454 recorded by plan step 9b), cause not bisected. M5, the gate cost (4 threads, warm): eager 743 s at 400 particles
and 3626 s at 2000 (class turns), lazy 365 s and 1763 s, the strong beams 50 of 458 instance-precisions but 1490 of the
1763 s (the probe's untuned 256-bit w(z)). Defects found (reported, not fixed): a Float32 row's 256-bit reference is
built from the Float64 literals, not the Float32 instance's parameters (on case L, 8 cells, 20 turns, 199 ulps from the
literal reference and 107 from the Float32-parameter one); the turn table's BigFloat refusal advises a conversion that
cannot be done; the triage's leaf check rejects rule parameters converted at use; `ParticleLinear6D` refuses BigFloat by
name. Report: `reports/M_report.md`.

### 2.2 Author N: the note (max effort, the main checkout, the note only)

A draft of 510 lines with the measuring unit's numbers as placeholders, the note of 703 lines once they landed, then two
fix passes on the review (848 lines, then 892) (`reports/N_report_interim.md`, `reports/N_report_final.md`,
`reports/N_report_fixes.md`). Its own probes (CPU): the census of the class machinery on `634d7d3` (28
`_cross_backend_rounding` methods, 70 class constructor calls, 28 edges, 69 regime literals, 194 regime rows per
precision, 28 UNMEASURED per precision), the B items' CPU against CUDA over the envelope at 1, 3, 10 and 100 turns from
the triage's records (every B row within 32 x envT at 3 turns, not at every count: the quarter-turn bend 1181 x at one
turn), the pre-existing items (R2-14 wider than its row, later read as the old metric's artifact, section 3; a new
Float32 B, the drift-kick dipole off h by 0.1 %; the strong long magnets alive at one pass, lost in the defocusing plane
at three), the warning's candidates on the reviewers' 508 magnets (C3o: no silent loss, no false alarm, against q's 6 or
14 and 3), case L re-read in a causal scale, the declared instances' cost. PTC's convention for the faces read in two
source copies on this host.

### 2.3 Coordinator

The approval, CI run 524 and the ledger; the briefs; the answers to the author's five interim questions and the
points of unit M's report it had to take up (the coordinator's message, section 4); the reviewer's leads to the author
(section 3); the record, the evidence, the lessons, the handoff, the gate.

## 3. The note's review

One reviewer (Claude Opus 5.5 at xhigh effort, read-only, its probes on the CPU and the GPU under the lock), two
passes; the leads in the evidence (`review/R_leads.md`, `review/R_leads_pass2.md`), the author's dispositions in
`reports/N_report_fixes.md` and the note itself.

**The first pass** (on the 703-line note): five Major, seven Minor, five Info. R-1: in the note's first steady scale
the R1-1 lens row, named the exact check's red witness, read 3.3 / 3.6 ulps (its 840 the per-turn scale's dip). R-2:
the Float64 near-round B extends to about eta 0.1 (the host arm 2.26 to 0.92 of the exact bound from eta 0.005 to
0.07), the plain Faddeeva difference's cancellation, not the switch; no regime row between eta 0.01 and 0.98; in
Float32 the host-run Weideman form 1.13 / 1.07 of the bound at eta 0.05 / 0.07. R-3: a line holding a declared member is
judged by G, which fails on two of the elliptic class's own lines (36 and 75 times envT). R-4: 16 sqrt(P) red on case L
sliced at nst 8, order 4 (k 22.5 / 26.6 needed). R-5: the CUDA compile of the added lines (case L 50 to 63 s at 8 cells,
270 to 374 s at 32, per precision) missing from the gate estimate. Found sound: the 256-bit w(z) against MPFR's `erfc`
on the imaginary axis (2^-256.4), Laplace's continued fraction at 2048 bits (2^-256.2) and a 1536-bit series across the
switch; the PSD check by Cholesky, BigFloat and ForwardDiff duals included; the PTC citations (two line numbers
corrected); the strong beams unit M did not choose reproducing its split. The author's fix pass (703 -> 848 lines): the
element-boundary scale (the largest |c| of the reference at every element exit, recorded inside its run: the sliced
line 69 ulps, k needed 6.0 / 8.7), the lens rows the metric's witnesses and the policy's item 7 closed, the near-round
B declared to eta 0.2 with rows across eta, G NOT JUDGED and named on a line holding a member declared against CPU-CUDA
(question 15, new), an `arms` field (case L judged by X on the CPU arm only), the rounding measurement in two suite
files by precision (gate wall estimated 27 to 29 min), the staging reordered (U4 folded into U1; U1 integrated on U2's
tree).

**The second pass** (on the 848-line note): R-1 to R-5 resolved in the text; one new Major, R2P-1: for a single element
the adopted scale is the turn-end steady scale, and in it six of R2-14's 35 B readings (the four weakest, the two worst)
read A, 0.07 to 0.81 of the bound (the worst px 6019 -> 11.8 ulps), the 3-turn scale dipping up to 512 times below an
earlier turn end: plan step 9d's Major, taken into the batch by the owner's answer 3, is probably the old metric's
artifact, pending the census's re-read of all 35. Five Minor (G NOT JUDGED also covers the backend script's composed
Float64 line and every line holding a quarter- or half-turn bend; the triage's quick mode and `:cpu` rows; the stale-
declaration tripwire against C_A(P) without envX; k's Float32 margin 1.6, not 1.8, rising with turns; the removal
tripwire naming five of eight metric keys), three Info. Found sound: the lens rows A in the element-boundary scale
(computed independently), k = 16 on three lines the author did not run, every other declared B still B in it, the new
rules implementable, the first pass's minors fixed (fourteen anchors spot-checked). The reviewer withdrew two of its own
first-pass claims (R-11's count, R-15) and R2-14 as R-16's example. The author's last fix pass (848 -> 892 lines): R2-14
presented as likely the old metric's artifact, U5's work on it conditional on the census; G NOT JUDGED's reach stated
(the composed line in Float64 until U3, with a twin without the strong beam beside it; lines holding a quarter- or
half-turn bend in their declared precisions); the quick mode runs no `:cpu` row; the stale-declaration tripwire on X's
test with each witness's own envX; k's Float32 margin 1.6; the removal tripwire on the `:rounding_class_` prefix; the
element-boundary hook in the CPU route's elementwise plan, its reduction a concurrency surface.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The evidence layout the note cites (`probes/N/`, `probes/M/` with M's probes and outputs merged, `probes/R/`,
  `reports/`, `review/`); M's `.tsv` data tables kept whole, logs over 110 KB as excerpts.
- M5 extended mid-run to the lazy envelopes' cost and trigger counts (the author's proposal needed them).
- The author's two findings carried into the existing row "The `:exact` curved body's class off the curvature ..." as
  items (4) and (5), not new rows; the Float64 near-round Faddeeva difference a row of its own (a B, policy section 3);
  unit M's small defects one row ("Small observations of the simplification note's session").
- The PTC source reading taken as the confirmation the owner asked for; no MAD-X/PTC run.
- The note's length (892 lines at the end) accepted, tables a probe derives pointed to rather than copied.
- An untouched-coordinate check asked of the note (the classes' bitwise claim on coordinates an element never writes is
  structural, not rounding): the author derived it from the 256-bit run.
- The suite's particle count for the new reader: 400 (the author's choice confirmed; 2000 costs 23 to 42 min).
- The BBSCL row not closed: its tabulated-w(z) lead measured, the decision is the owner's answer (8).
- The mpi.jl minutes of CI run 524 recorded as an observation, not investigated (no MPI change this session).
- A second review pass on the fixes (the same reviewer, resumed), since the fix pass changed the metric itself; it found
  the one Major the first had not (R2P-1). No third pass: the last fixes are text, checked by the coordinator (every
  file the note cites present in the evidence; the questions consistent with the body).

## 5. Measurements

The note's sections 3 to 7 and 10 carry every number with its probe; unit M's report carries the per-instance tables
(`probes/M/m1_table.md`, `m4_fit_*.out`, `m5_*.out`). Times: unit M's timings pinned (cores 0 to 3 for M5, its other
probes on other cores; the GPU under a lock), the author's warning cost pinned (40 to 47); the host carried the units'
other runs, unpinned.

## 6. The gate

The change is documentation plus the evidence's probe scripts (`.jl`, `.py`, `.sh` under `docs/history/`), so the
matrix's "docs plus anything else" row: the full gate. No file under `src/`, `test/`, `validation/`, `profiling/` or
`examples/` changed. The full gate in its parallel form, CUDA active on a GPU free of other jobs, in the coordinator's
depot (`result/simplification_note_2026_12_11/bin/jl-CO`), from a detached worktree of the commit carrying this record,
the session's final tree, preceded by `only=core` on the same tree (the evidence's documentation and control-character
sweeps); logs `result/simplification_note_2026_12_11/gates/only_core_<that commit>.log` and
`full_gate_<that commit>.log`. The push followed only a green gate; a red one would have stopped it and been recorded
in the next handoff. The AVX2 arm: the push's CI run stands in for it.

## 7. Questions for the owner (the next handoff asks them)

The note's section 12, fifteen questions with defaults: (1) a declared class keeps an exact bound beside its CPU
against CUDA bound; (2) the CUDA split class untouched, a later row; (3) the contract judges G only; (4) the rounding
files' CPU halves on CI; (5) the warning at order 4 only; (6) the fingerprint's CUDA arrays judged by G per tree; (7)
bitwise CPU against CUDA pins only for designed spellings and RNG identities; (8) the strong beam: one Float64-accurate
w(z) on both backends (unit U3), the elliptic Float64 class declared until then, BBSCL's table not adopted; (9) the
Float32 drift-kick dipole off h rewritten where the cause is the design, else declared, R2-14 worked on only if the
census finds a B; (10) the contract's metrics renamed without alias; (11) the Float32 reference through T; (12) the
element-boundary scale with C_A(P) = max(64, 16 sqrt(P)), k re-read by the census, the policy's item 7 closed; (13) the
near-round Float64 beams a declared B until a cure reaching eta 0.1; (14) the untouched check; (15) G NOT JUDGED and
named on a line holding a member declared against CPU-CUDA. Beside them: R2-14 probably the old metric's artifact
(the owner took it into the batch as a Major with answer 3); the batch's first session's scope; the push. Carried: the
Perlmutter harness.

## 8. Ledger

Closed into the archive (dated note "A row closed by the owner's answers at the simplification note's interview"): "A
fresh design formation and a drift-kick dual's partials cost more than before plan step 9d" (accepted). Opened: "The
strong beam's Faddeeva difference loses digits in Float64 near round (eta below about 0.1)" (a B, pre-existing), "Small
observations of the simplification note's session" (five items). Marked: the plan of record and the simplification row
(the note written), the warning's trigger and the faces' dipole (decided), the `:exact` class row (in the batch; items
(4) to (6) added, (6) the second pass's R2P-1), the heartbeat row (carried), "Small observations of plan step 9d" (item
(6), CI run 524's `mpi.jl`), the BBSCL row (its lead (2) measured). The header's "Latest implementation closure" updated
to plan step 9d (it still named plan step 9b). At the approval: CI run 524 in the archive's CI table. The open table: 57
rows at the session's start, 58 at its end (one closed, two opened). Index: the note, this record and its evidence in
`../README.md`; a pointer from `../design/rounding_policy.md` section 7. Lessons: four sections and "Small lessons of
the simplification note's session" in `../experiences.md`.

## 9. Not verified

- Nothing of the note is implemented; every route is a probe-only method (unit M's `m_common.jl`), every proposed
  name a proposal.
- The author's probes ran on the CPU only; unit M's CUDA arms ran on the RTX 4500 Ada. The untouched-coordinate check,
  a ScopedValue's inheritance by Octopus's worker tasks, the turn table's digest over Float64 values, the
  element-boundary hook in `src/` form: not prototyped (the note's section 12). The Cholesky PSD check under BigFloat
  and ForwardDiff duals was checked by the reviewer (`R/r_cholesky_psd.out`).
- The per-pass rule's k from one ring (case L) at four line lengths and four turn counts.
- The gate time of the new reader is an estimate from unit M's pinned runs, not a gate run.
- `whole_line`'s move from 345 to 454 ulps to 70 is not bisected.
- R2-14's 29 readings the reviewer did not re-read, in the new metric; the element-boundary scale on the CUDA arm and
  with envX; k beyond 3 turns at order 4; the composed-line twin (a proposal).
- CI run 524's `mpi.jl` minutes not investigated.

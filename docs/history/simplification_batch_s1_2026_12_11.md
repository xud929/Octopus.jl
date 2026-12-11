# The rounding policy's simplification batch: its first session (2026-12-11)

The first of the three sessions of the batch the design note
[`../design/rounding_simplification.md`](../design/rounding_simplification.md) stages (its section 11), under the
handoff the owner approved on 2026-12-11 ([`../HANDOFF.md`](../HANDOFF.md) as it stood at `94781b4`, section 8): unit
UF (the pole faces and the dipole fringe read b0 + kn[1]), unit U0 (the census, measure-only), unit U6 (the large-step
warning's survival criterion) and unit U2 (the 256-bit routes in `src/`). Evidence:
[`simplification_batch_s1_2026_12_11_evidence/`](simplification_batch_s1_2026_12_11_evidence/) (each unit's probes and
outputs, the units' reports as their final messages gave them, the coordinator's briefs).

## 1. The interview and CI run 525

The state of the handoff's section 1 verified with no difference but one stale number (the note is 892 lines, not
848): `main` level with `origin/main` at `6cfd0f3` (fetched), the tree clean, the worktrees the main checkout and
`paper-cpc`, no job of the session's, the GPU idle. CI run 525 (id 48757552270, `6cfd0f3`) read green before the
questions: six shards and the join in 49 min 17 s; `mpi.jl` 45.5 min against 61.3 in run 524 and 46.7 in run 523, on
the same `src/` and `test/` as run 524, so run 524's minutes were the runner's (item (6) of the row "Small observations
of plan step 9d" closed on it). The owner's answers, one interview of four questions: every default of the note's
fifteen questions approved as written (the note's status now approved); R2-14's work in unit U5 conditional on the
census; the scope and setup as recommended (UF alone, then U0 on the GPU at xhigh effort and U6 on the CPU in
parallel, then U2; agent worktrees and depots of their own; the coordinator at xhigh; the full gate, CUDA active, at the
end); the push on a green gate without asking again and the units' worktrees retired once integrated; the Perlmutter
harness not yet run. Committed as `94781b4` with CI run 525, the ledger rows the answers move and the note's status.

## 2. The work

Four subagents (Claude Opus 5.5), each in an agent worktree and a depot of its own
(`result/simplification_batch_s1_2026_12_11/bin/jl-*`), U0 on NUMA node 0 with the GPU, U6 on node 1; briefs in the
evidence's `coordinator/`, reports in its `reports/`. Each unit committed on its branch; the coordinator fast-forwarded
or cherry-picked the commits onto `main` (patch ids checked equal), wrote the evidence's index and the ledger, and
retired each worktree.

### 2.1 Unit UF: the faces read b0 + kn[1] (`67b1a4d`; effort high)

`_bend_strength(b0, kn)` is `b0 + kn[1]` (`b0` where the magnet has no kn), PTC's total `BN(1)`, read in both copies on
this host (MAD-X 5.03.06's `libs/ptc/src/`, Bmad's `forest/code/`: the SBEND's `K(1)=B0+K(1)`, `Sn_mad_like.f90:1626` /
:1716; the faces through the generic `FACE`, which resolves to `NEWFACER`, not the `FACER` the note cited; `FRINGE_dipoleR`,
`wedger`, `EDGER`; `MULTIPOLE_FRINGER` keeping only `AN(1)` at J = 1 under the bend fringe). A magnet with only one of the
two nonzero sees it bit for bit as before. Red first: the new testset 31 of 49 failing on `94781b4` (the twins 2.0e-6 apart
in px, the dual b0 4.81e-6 in x), 49 of 49 after (the twins within their integration, 9.8e-13; the dual 1.1e-17; the CUDA
arm 2.9e-12). No existing pin or committed digest moved; the lattice-magnet fingerprint gained four cases, eight arrays
differing from the base by design, 352 bitwise. Targeted checks: `elements_tracking.jl`, `ptc_elements.jl`,
`madx_ptc.jl`, `cuda.jl` green; `validation/tracking_backend_consistency.jl` (CUDA) 790 s. Two observations (a row):
PTC's exact face-curvature map is `NEWFACER`'s exact form where Octopus implements `FACER`'s expansion (unmeasured: no
PTC comparison sets h1/h2), and the multipole fringe without the bend fringe sums kn[1] without b0 (twins 3.2e-8 apart).
Report: `reports/UF_report.md`.

### 2.2 Unit U0: the census (`3962dce`; effort xhigh; measure-only)

The triage in full, both precisions, CPU and CUDA, on `65d772b` (UF's tree), with unit M's seams installed by probe, the
widening through T, the note's 23 added rows and case L at 32 cells (CPU arm): 578 instance-precisions at N = 2000 and
again at 400, both metrics (today's and the element-boundary scale, recorded inside the 256-bit run op by op and checked
bitwise against an unhooked run on 1300+ references). Results: the no-route list empty, every reference verified once
the tune sources and noise sigmas are widened through T; the adopted metric moves 37 instance-turns B to A and none A to
B; **R2-14 0 of 35 B** in the adopted metric on both arms (the CUDA arm's distance measured for the first time), so unit U5
does nothing for it; the Float32 drift-kick dipole off h A against the reference through T (its B was the parameters'
rounding); k = 16 confirmed (worst need 6.35 in Float64, 13.5 in Float32 order 4 at 3 turns), 64 kept as the floor; the
Float32 order-4 per-pass growth traced to the Forest-Ruth coefficients the kernel rounds and the reference does not (a
row); the survival threshold 0.25 on FX1's 15444 instances (no missed death at 0.29 or below), the strong long magnets
alive at 2 passes there; the row rule keeping 166 of 194 rows per precision, nine edges surviving as guards; the
declared list with its bounds (`out/declared.out`); three B regimes no row reached (a body of many steps, with G failing
in Float32 at nst 64; any misalignment of a curved element; the patch with offsets at one turn: a row); the untouched
check red only on misaligned markers (`x + dx - dx`); G on the quarter-turn bend depending on N; the patch beyond its edge
B from 20 turns; the costs (the lazy reader with the declarations 357 / 319 s at N = 2000, 101 / 85 s at N = 400, the
strong beams' 256-bit w(z) more than half). Report: `reports/U0_report.md`.

### 2.3 Unit U6: the large-step warning's survival criterion (`1196109`, cherry-picked as `5202a71`; effort high)

Measured first on grids the criterion was not tuned on (FX1's two order-4 grids, 7722 instances; the regime rows; the
ESR's 747 drift-kick bodies; the DBA ring, three combined-function rings and the ESR against their `:exact` rings over
1000 turns): C3o at 30 passes, margin 2, amplitude 1e-4 (the note's proposal) leaves 2 of 189 losses silent (two
K0 = 1.01 h magnets losing off-momentum particles after pass 30) and warns on none of 1004 magnets whose drift-kick model
keeps everything, against q's 49 and 10; the ESR's bodies silent; the DBA ring at 1.2 rad per bend and nst 2 loses its
beam where `:exact` keeps it, q silent and C3o warning with the remedy nst 3, which keeps it; one lattice-level false
alarm (DBA at 0.6 rad per bend, nst 1: the beam lives, the optics move). Then implemented: `_warn_dk_large_step` on C3o
against the `:exact` twin, scope unchanged (order 4), the remedy searched to nst 64, any number type judged on the Float64
magnet of its primal values, verdicts memoized per magnet, the judging magnets' designs in a private memo (the shared
design memo moved plan step 9d's pinned counts; unmemoized formations doubled a warned compile). Red first: 11 of 21
failing on the base for the defect's reason; green 21, 58 and 35 in the new, the re-pointed and the memo testsets. Cost:
a fresh warned compile 430 to 520 us against 140 to 220, a memo hit unchanged, a knob scan 0.90 to 1.14 ms a step against
0.81 to 0.87. Order 2 (question 5, scope kept): 103 silent losses on FX1's order-2 grids, 98 of which C3o would catch (a
row). Targeted checks: `elements_tracking.jl`, `examples_validation.jl` green. Report: `reports/U6_report.md`.

### 2.4 Unit U2: the 256-bit routes in `src/` (six commits, cherry-picked as `c9269c2` to `ce09058`; effort high)

Every seam of the note's section 3 moved into `src/`, each red first: the covariance's PSD check as a Cholesky of
`cov + tol I` (the same verdicts at the edge, BigFloat and ForwardDiff duals carried); `faddeeva_w(::Complex{BigFloat})`
in four forms (the asymptotic series, Laplace's continued fraction, a Dawson-integral form, reflection) within 2^-256.1 of
a 1024-bit series on 2508 points and every switch (`validation/faddeeva_bigfloat.jl`), 1.4 to 11 times faster per call
than the note's prototype (a whole 256-bit run of the round beam with 3 slices 6.13 s against 16.38); BigFloat given
Float64's near-round factor (its outer edge 2.3e-19, the note's 1.3e-19 corrected); the draw seam a scoped shadow type
set only by `_with_exact_reference`, seen by the CPU route's worker tasks and not by a task created before it, the
refusals standing outside it; the turn table's BigFloat digest over its Float64 values (Float64 and Float32 digests
unchanged) and the refusal's advice followed by a test; the runtime RF rows' one builder and its 256-bit reference;
`ParticleLinear6D` in BigFloat; the widening through T in `_cross_backend_in_precision` (`_widen_through`; Float32 pins
re-read, one bound tightened 128 -> 64 by its own rule, Float64 bitwise); `_no_exact_route` with its tripwire both ways
over a derived instance list (978 passes); the triage's fallbacks removed, a column for the Float32 rows' literal
reference added. Every one of 580 instance-precisions routes and verifies through `src/` alone; the full triage (CUDA,
16 threads) "532 rows, every 256-bit reference verified" in 2901 s; its quick mode 125 s. Found and fixed in the unit's
own code: a Dawson stopping rule that never held at z = 0; a deadlock between Julia and MPFR in threaded BigFloat runs
(cured by warming MPFR's constant caches in `_with_exact_reference`); the composed line's lost particles' NaN reaching
the BigFloat w(z). Targeted checks: `core`, `beam_core`, `turn_modulation`, `emittance_interface`, `analysis_twiss`,
`elements_tracking`, `cuda` green; the backend script (CUDA) 784 s. Report: `reports/U2_report.md`.

### 2.5 Coordinator

The approval, CI run 525 and the ledger; the four briefs; the evidence's index (the UF commit's directory needed its
`indexed-wholesale` marker: `core.jl`'s architecture check read its files as unindexed in the unit's own run); each
unit's integration and the ledger it moves; a re-walk of UF's and U6's `src/` diffs (the faces' change additive where one
term is zero; the warning host-side, its memo under the design memo's lock); two units' leftovers stopped (U6's wait
loops, whose `pgrep -f` pattern matched their own command line; U2's deadlocked triage process, still holding the GPU in
its removed worktree); the record, the lessons, the handoff, the gate.

## 3. What the census hands to the next session

Unit U1 (the reader, the removal, the tripwires, the two suite files) takes from `U0/out/`: the declared list with its
bounds per precision and turns, its guards and witnesses (`declared.out`, `witness.txt`); the rows the row rule keeps
and the edges that survive (`rowrule.out`); the instance table's turns at the threshold 0.25 (`table_turns_025.out`);
the survival check's two exemptions (field-free curved frames, aperture rows); the untouched check's reds on misaligned
markers; k = 16 with the floor 64. Unit U3 (one Float64-accurate w(z) on both backends) starts from the device
algorithm's declared bounds and the strong beams' rows across eta. Unit U5's three pre-existing items are reduced by the
census to none (R2-14 A, the off-h dipole A through T, the margins holding); the next handoff proposes the Forest-Ruth
coefficients in their place (question 1 below).

## 4. Decisions the coordinator took (engineering defaults, recorded)

- U2 launched on U0's tree while U6 still ran (both touch `test/suite/elements_tracking.jl` in different testsets);
  the cherry-picks applied cleanly, and the merged tree's first whole run is the gate.
- The census's new B regimes, the Forest-Ruth coefficients and the order-2 losses recorded as rows for the owner and
  the next session, none acted on (outside the approved scope).
- The note corrected beside its text where a unit found it wrong (the near-round edge in BigFloat; `NEWFACER`), the
  original kept.
- The design note's question 4 example (CI's `mpi.jl` 61.3 min) annotated with run 525's 45.5 beside it.
- No independent review this session: the approved setup places the reviewer's first pass in the second session,
  after U1.

## 5. Measurements

Each unit's report carries its tables with their probes and outputs; the evidence README maps the files. Timings:
U6's compile costs pinned to one core of node 1 with a suite on neighbouring cores; U0's and U2's run times on a shared
node (stated as such in their reports); the GPU held by one unit at a time.

## 6. The gate

The change touches `src/` (element kernels' face field, the warning, the strong beam's PSD check, now a Cholesky for
every type, BigFloat methods, the draw seam: a concurrency surface, the turn table's digest, `_cross_backend_in_precision`),
tests, validation scripts and documentation: the matrix's rows for element kernels, contracts and acceptance,
CUDA-reachable code, concurrency surfaces; the full gate, CUDA active. It ran in its parallel form, CUDA active on a GPU
free of other jobs, in the coordinator's depot (`result/simplification_batch_s1_2026_12_11/bin/jl-CO`), from a detached
worktree of the commit carrying this record, the session's final tree, preceded by `only=core` on the same tree; logs
`result/simplification_batch_s1_2026_12_11/gates/only_core_<that commit>.log` and `full_gate_<that commit>.log`. The
push followed only a green gate; a red one would have stopped it and been recorded in the next handoff. The AVX2 arm:
the push's CI run stands in for it.

## 7. Questions for the owner (the next handoff asks them)

1. The Float32 order-4 integrator's Forest-Ruth coefficients (row of that name): the kernel forms a set consistent in T
   (moves every Float32 order-4 result; the census's need falls from 31 to 5.4 at 20 turns when the coefficients are
   rounded alike), or the reference rounds them through T (a documented seam).
2. The order-2 drift-kick body's silent losses (row of that name): widen the warning to order 2 (C3o catches 98 of 103),
   or document.
3. The census's B regimes beyond the note's list (row of that name): declare each with its own row in unit U1, or
   rewrite first.
4. The untouched check's reds on misaligned markers: short-circuit a misalignment on an element with no field and no
   length (the identity it is), or declare it.
5. The survival threshold 0.25 with its two exemptions, and the strong long magnets at 2 passes in the instance table.
6. The second session's scope (U1, U3, U5 with question 1's work, the review's first pass), the gate and the push.
7. Carried: the Perlmutter harness.

## 8. Ledger

Closed into the archive (section "Rows closed by the rounding simplification batch's first session"): "The faces'
dipole when b0 and a kick dipole are both set" (UF) and "The large-step warning's trigger is the rounding class's design
term, not a survival criterion" (U6). Opened: "Small observations of the simplification batch's first session" (nine
items), "The Float32 order-4 integrator's Forest-Ruth coefficients are rounded in the kernel, not in the 256-bit
reference", "The census's B regimes beyond the note's list", "The order-2 drift-kick body's silent losses: the
large-step warning's scope". Marked: the plan of record and the simplification row (the session done), the `:exact`
class row (items (1), (3) to (6) closed on the census and U2's widening; item (2) and the survival check to U1), the
near-round strong beam row (decided: a declared B), the BBSCL row (lead (2) closed), `measure_execution`'s follow-ups
(item (8), the CUDA split class), "Small observations of plan step 9d" (item (6) closed on CI run 525), "Small
observations of the simplification note's session" (items (1) to (4) closed by U2), the heartbeat row (carried); the
header's latest closure. At the approval: CI run 525 in the archive's CI table. The open table: 58 rows at the
session's start, 60 at its end (two closed, four opened). Index: this record and the evidence directory in
`../README.md`. Lessons: three sections and "Small lessons of the rounding simplification batch's first session" in
`../experiences.md`.

## 9. Not verified

- No independent review of the units' code this session (the second session's first pass); the coordinator re-walked
  UF's and U6's `src/` diffs only.
- The merged tree (U6 and U2 both editing `elements_tracking.jl`) was first run whole by the gate.
- U6's lattices: two families beside the ESR; its order-2 numbers on FX1's grids only.
- U0's timings on a shared node; the Forest-Ruth check on case L only (the design memo may hold designs formed with
  the unrounded coefficients); the solenoid's onset below pi per step; an unpitched outside row for the pitch class.
- The MPFR deadlock not reduced to a test; threaded BigFloat code outside `_with_exact_reference` keeps the hazard.
- UF's `NEWFACER` observation unmeasured (no PTC comparison sets h1/h2).

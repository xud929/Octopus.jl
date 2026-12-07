# Plan step 6: unit J (the cross-backend rounding classes) and the owner's answers to plan step 5b's questions (2026-12-07)

**Status (2026-12-07): done; the full gate is recorded in section 5.** Plan step 6 of the owner's decisions of
2026-12-04/05 ([record](owner_decisions_2026_12_05.md)), carried out under the handoff the owner approved
on 2026-12-07 in one interview (`../HANDOFF.md`, section 8): unit J (the `../todo.md` Watch row
"Cross-backend rounding classes: composition, regime, algorithm", with the radiation class row folded in,
the quick path the owner decided on 2026-10-24), and beside it, sharing its gate, the work of the owner's
eleven answers to plan step 5b's questions, the Green-cache convergence study included (the owner's
answer 2; the one answer that differed from the session's recommendation, a todo row).

Probes, logs, unit reports, patches and the study's run outputs are kept untracked under
`result/plan6_2026_12_07/` and `/tmp/claude-octopus-plan6/` (the owner's usefulness rule of 2026-09-15);
every number below is quoted from the unit's report or the review's leads there.

## 1. The interview and CI run 516

The handoff's state was verified as recorded (`main` level with `origin/main` at `f726c0c`, the tree
clean, two worktrees, no job); the one difference was CI run 516 (id 47753649398) on `f726c0c`, still
running at 05:21 UTC. It completed green at 05:40:33 UTC (six shards and the accounting job), the group
watch's first run under dash (plan step 5b's not-verified item). The owner approved the handoff as written
and answered every question in one interview (`../HANDOFF.md`, section 8): the eleven answers, the setup
of section 4, the push after the green gate, the answers' work beside unit J, and a red CI 516 to be fixed
first (not needed).

## 2. The units

Five units in agent worktrees at high effort, each at `f726c0c` (`origin/main`), each running Julia
through a wrapper with a depot of its own (`result/plan6_2026_12_07/bin/jl-<unit>`), integrated as
`git diff f726c0c` in its own commit. The cut differs from the handoff's suggestion in one place: the
elliptic kick's algorithm class went with the other element declarations (JC), since it is a
`CrossBackendRounding` declaration and needs the new measurement point, while the Float32 ids are
solver-level (JF).

**Unit JC, the element rounding classes** (`1a3bfe6`): `CrossBackendRounding` gained `turns` and
`regime`, required keywords checked in the inner constructor; a line takes its members' minimum turns;
one regime table, `_cross_backend_regime_instances()`, read by the class testset,
`validation/tracking_backend_consistency.jl` and `ElementTrackingBackendConsistencyContract`; regime
guards for F-162 (a bend turning a quarter turn or more, a straight pole face without a dipole), the
radiation element inside its maps (8 -> 512, py measured 78), F-118 (roundness judged at every point the
kernel evaluates); F-101 by option (2b), the `:ulp` class naming the two Faddeeva algorithms, 2048 ->
4096, the algorithm difference (Kx 599.5, Ky 209.9 ulps of scale) measured on the host in the suite;
F-103 (ulps in the representation's own type; NaN payloads agree); F-105 (a written frame follows the
line rule). Measured and decided: F-100 (the pitched marker's growth table, 95.5 / 223.5 / 671.5 /
1951.5 / 6431.5 ulps at 1 / 3 / 10 / 30 / 100 turns: gradient amplification, the reason (1b) was not
taken), U32-3 (declared at its point; no kernel rewrite: small-quantity forms identified, below), F-120
(closed by `32b2b57`, fix batch 3 unit I; pz 2.0 of 8).

**Unit QA, the dispersion's stated error and the census** (`4704626`), the owner's answers 1 and 11:
every certified route reports `graph_error` (and `PhysicalOptics.graph_error` / `eta_error`), the zero
graph below the cap stays certified with that error, no new acceptance constant;
`docs/theory/twiss_dispersion.md` section 8.9. The census selects "4b-B registry, description, snapshot
lines, the real validate" with its `_CENSUS_CONTRACT_DRIVEN` entry; the contracts that can reach a route
are derived from `src/contracts/`. Census: 13,035 rows, 0 mismatches.

**Unit QE, elements and lattice** (`3022112`), the owner's answers 5 to 9: a flag is a Bool on every
route (1104 route checks failed on the base), a knob-driven flag judged where the knob resolves; the
stored-`nothing` split stated in one sentence at nine schema meanings and four docstrings;
`_REFERENCE_CHAIN_KINDS` derived from the registry, a declared PTC `gamma0` checked in the reference chain
and beside a ramp; the Gaussian's four slice-offset keywords refused when given, `nothing` included, and
no longer stored (a stored `nothing` refused through a `nothing_only` entry of `_REMOVED_STORED_KEYS`,
since `offset_slices!` writes real offsets under the same keys); the declared-key rule the eighth
placement guard.

**Unit JF, strong-strong precision** (`d50fb93`), unit J's Float32 ids, U37-7 and the owner's answers 3,
4, 10: every PIC, Gaussian-PIC and spectral collide converts its kick scales to the beams' type through
one rule (`_collide_kick_scales` / `_collide_scale`); Float64 scales on Float32 beams now give the Float32
solver's run bit for bit (2364, 2253 and 511 of 2688 coordinates differed); F-28 (one device-safe
`_slice_bin`), F-30 (the CUDA sequential Gaussian returns the solver's Float32), F-27 / F-33 / F-37
declared, U37-7 (the device lane `fma`), the `:lattice` aspect warning beyond 25,
`_pic_contract_cuda_async`. JF also converted `luminosity_scale`; the review undid it (section 3).

**Unit QC, the cross-turn Green cache's convergence study** (`c0f73df`), the owner's answer 2: 142 CPU
runs of `validation/slice_interpolation_emittance_growth.jl` on `f726c0c` (600 turns, 15 slices, seeds
1-4 per point, about 5 h 45 min of run wall time). Every arm and cache setting follows growth = a + b/N
(the fits predicted the 1M-particle runs within 1-9 %), converging to about the same a (3.5-4.2e-6 per
turn at grid 64), a floor that is the setup's early relaxation (the first ~50 turns grow at 2.0e-4 per
turn in every arm), not the solver's; the solver's artefact is the b/N term. At fixed N the grid does not
converge (grid 128 grows 46 % faster than 64). **The lever is the cell size, not the mesh held across
turns**: the cache solves on cells 1.35x the requested size; an uncached grid 49 with matched cells
reproduces most of the effect; holding adds -3.6 % (slice pair, unresolved) and -10.4 % (node, t -6.1,
partly coverage: 15 dropped particles against 2,193). b falls 21 % (slice pair) and 25 % (node).
**Uncached, `:node` equals `:slice_pair` at every point**: the 2026-11-05 node assessment's "+14 to
+22 %" compared a cached slice-pair baseline with an uncached node arm (an addendum was appended to its
untracked dossier, `result/two_solve_node_2026_11_05/README.md`). The cached arms are closest to the
converged growth at every N, as any coarser mesh is in a harness with nothing physical to resolve; the
standing decision on node-solve caching (solves shared between slice pairs within one collision) is a
different mechanism and is not reopened. The harness gained three overrides with the cache settings read
back off the solver into its meta row, a header-drift check and a tag naming grid, particles and turns (a
grid-128 run had overwritten the grid-64 file of the same seed); the theory note's section 11 has its node
rows and a new 11.1; `validation/README.md` the tables. Run outputs: `result/plan6_2026_12_07/qc_runs/`.

A CPU checkpoint after JC, QA and QE (`3022112`, seven shared suite files, 364 testset units once, green)
and a CPU fast lane after JF (`d50fb93`, 28 files, green) preceded the review.

## 3. The independent review, its fix units and the neighbour audit

Two reviewers at xhigh, read-only in worktrees of their own, from the code against the requirements: R1
on JC and QA, R2 on JF and QE (leads `/tmp/claude-octopus-plan6/R1/leads.md`, `R2/leads.md`). Both
found, independently, that the batch's gate would be red: `validation/tracking_backend_consistency.jl`'s
composed line held PTC cavities at gamma0 = 22.4 beside a thin cavity at 100, which QE's answer 7 now
refuses (R1-7 = R2-3). JC's "89 instances green" was measured on JC's tree, before QE landed. R1 also
showed the measurement points were stated but not enforced (R1-1 to R1-5, R1-8, R1-11) and QA's stated
error first order (R1-6); R2 that JF's luminosity conversion summed a Float32 beam's luminosity in
Float32 (R2-1) and the Float32 PIC class was measured at grid 32 only (R2-2).

Three fix units at high effort on `d50fb93`, under decisions the coordinator wrote into their briefs:

- **FX3** (`eee9b9c`, R1-6): the stated error is the Newton-Kantorovich radius 2 e_D / (1 + sqrt(1 -
  2 theta)), theta = 2 ||M_lr||_2 e_D / sigma_min(J_D) <= 1/2, unavailable (`:singular_coefficient`,
  the detail naming the condition) above; eta's (D31), first order too, closed the same way. Red on
  `d50fb93` on 69 of 192 rows; over 28407 family rows every stated error covers (worst 0.9965, both CPU
  arms); the benchmark maps and identity fixtures keep theirs, the D12 weak cavity's four routes lose
  theirs; other values bitwise.
- **FX1** (`2b64075`): the point is turns, regime and one beam (the first 10000 particles of
  `_contract_default_initial_rep`), and every class is measured at every turn count up to its turns:
  **the ulps of a coordinate's scale are not monotone in the turns** (a bend just under 1.56 rad per pass
  measured px 218 ulps at 2 turns, within 64 at 3), which refuted the coordinator's "a max over fewer
  turns" premise on its first run. One reader (`_tracked_rounding_class`, the line the task tracks,
  survey-bound, any line form), one judgement (`_cross_backend_judgement`: judged at or below the point,
  NOT JUDGED above it or outside every measured regime), one tracking protocol; every regime stating a
  range guarded on the kernel's quantity against 14 `_ROUNDING_EDGE_*` constants with rows at and beyond
  each edge, `measured = false` beyond the last; every pole face takes the face class whatever its
  dipole; the chromatic strong-beam drift's `sqrt(1 - q) - 1` (an eps(1.0) on pz) its own regime;
  fourteen bounds rose by the x4 rule at the new point; the script's PTC cavities share the line's
  reference (the refusal is right); the Float32 multipole fringe (`NF = T(j + 2) / T(j)`, found by JC:
  Float64 on the host, InvalidIRError on the device).
- **FX2** (`2dc4640`): the luminosity scale read unconverted at eleven collide sites (the coordinator's
  decision: the owner's answer 3 named the kick scales), the CPU overlap buffers in the luminosity's type
  and the overlap extrema widened before the mesh subtracts them (one-slice fixture: 4.8e-7 off on
  `d50fb93`, 0.0 after; a scale of 1e40 finite); the Float32 PIC class at two stated points (grid 32 /
  4000 particles: 2e-4 / 1e-5 / 2e-6; grid 128 / 50000: 2e-3 / 4e-5 / 1e-5), the gap tracking CUDA's own
  run-to-run spread (0.6-1.5x); R2-4 (a `nothing` over a placement's own declared reference refused);
  R2-5 to R2-7.

The coordinator routed `test/suite/cuda.jl`'s three class readers through the one reader and judgement
(`167bc6d`; the wrapped-beam table and the two-beam attribution now must come back JUDGED; GPU 13/13,
102/102).

**The neighbour audit** (the same reviewers, a second pass on `167bc6d`; `R1/leads2.md`,
`R2/leads2.md`): every earlier lead closed (R1-1 to R1-7, R1-9, R1-11; R1-8 as to turns; R2-1 to R2-7),
each re-run on its own probes. New: S1-1 (a NOT JUDGED class left the contract `passed`, while the
docstrings said "never a pass"), S1-2 (the class testset admitted an unmeasured registry class), S1-3
(the face classes' worst case, a field-free magnet with pole faces, unmeasured: px 38285 ulps at 0.1 rad,
169894 at 0.5), S1-4 (edge numbers hand-copied into regime words), S1-5 (the particle half of the point
has the turns' flaw: a shorter prefix has a smaller scale); R2b-1 (sized: the routes that run in the
beams' type overflow a Float32 luminosity to NaN or Inf without a word, threshold about 1e26 on R2's
fixture; pre-existing), R2b-2 (the derived luminosity scale was already Float32 before the batch, so the
default configuration sums a Float32 beam's overlap in Float32, 5.0e-7 to 2.9e-6), R2b-3, R2b-4 (nits).
One more fix unit, **FX4**, on `167bc6d` (`1efb0fb`): the judged particle counts one set,
`_cross_backend_measured_particles()` = {400, 1024, 2000, 10000}, each read from its reader's source and
measured as a slice of the 10000-particle run (a quadrupole with 0.5 rad faces: 87059 ulps at 400 particles
against 57701 at 10000), any other count NOT JUDGED (S1-5); the contract's status its tolerance verdict, a
NOT JUDGED class never a pass of the class, every in-tree caller asserting `:rounding_class_judged` at its
point or saying it checks the tolerance only, under a parser tripwire (S1-1); only beyond-edge rows may be
unmeasured (S1-2); the field-free pole face measured (45108 ulps at 0.1 rad, 229704 at 0.5) and the face
bounds raised by the x4 rule to 262144 and 1048576 (S1-3); the numbers in regime words checked against the
edge constants (S1-4); R2b-2 (the default configuration's Float32 overlap sum stated), R2b-3, R2b-4. The
backend-consistency script at the gate's N = 2000 and its default 10000: 125 instances within their
classes, 13 beyond-edge rows NOT JUDGED.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The cut of the units (section 2).
- R2-1: the luminosity stays in its own type; the kick scales follow the beams' type (the owner's answer
  3 named the kick scales; the conversion cost a Float32 beam's luminosity three decades and risked
  overflow).
- R1-8 / R1-11 / S1-5: a class is judged at or below its point, and the point's turns and particle counts
  are measured at every value a reader judges at; elsewhere NOT JUDGED, loudly.
- R1-5: no stated range without a guard; beyond the last measured range the class is unmeasured and
  readers say NOT JUDGED.
- S1-1: `ElementTrackingBackendConsistencyContract`'s status stays its tolerance verdict; a NOT JUDGED
  class does not change it, and the class's own metric and message say so.
- QE's answer-8 mechanism (`nothing_only`: the keys carry `offset_slices!` data): accepted as the reading
  of answer 8.
- QA's census: the two extra contract-driven blocks that reach routes stay unselected (they duplicate the
  contracts family's rows).

## 5. The gate

The full gate in its parallel form, CUDA active (`julia --project=. --threads=4 -e 'using Pkg;
Pkg.test(julia_args=["--threads=4"])'`), on `27be009` (tree `9a122a0`, clean: the code of `1efb0fb` and
`c0f73df` with this record before its gate section), this host (an NVIDIA RTX 4500 Ada, no other GPU job,
no agent running, load 1.2 at the start), 2026-12-07 12:18:06 to 12:44:00 UTC: 28 suite files as workers,
at most 8 at a time, every worker `ok`; 754 testset units each once, no exactly-once violation; 171,825
passes, 0 failed, 0 errored, 1 broken (`lattice_machine.jl`'s standing mark, the ForwardDiff branch this
environment does not carry); the CUDA validation arm's scripts 249/249 (15.5 min) and the MPI seam
(`mpi.jl`, 3903 passes) ran; "The run left every package image this process mapped in place" green; wall
24.6 min; exit 0, "Testing Octopus tests passed". Log: `result/plan6_2026_12_07/gates/full_gate_27be009.log`.
The checkpoints before it: the units' and fix units' own runs (their reports), the CPU checkpoint of seven
shared files on `3022112` and the CPU fast lane on `d50fb93` (section 2), the coordinator's GPU run of the
two `cuda.jl` testsets on `167bc6d` (section 3). The markdown-only commit carrying this section, the
ledger's closure line and the next handoff passes the fast lane on its own tree before the push.

## 6. Questions for the owner (the next handoff asks them)

Grouped; each with the measurement behind it in the unit's report or the leads named.

Strong-strong precision and luminosity:
1. **The Float32 luminosity overflow** (R2b-1, pre-existing): on Float32 beams the routes that run in the
   beams' type (every CUDA route, the CPU slice-aligned PIC and Gaussian-PIC, the CPU spectral
   transverse fold) give NaN or Inf without a word once the scale times the overlap passes 3.4e38 (about
   1e26 on R2's fixture; an EIC-class luminosity in m^-2 s^-1 is within a few decades of it). Refuse such
   a scale by name, or widen those accumulators to Float64?
2. **One luminosity type for every solver** (JF Q2, R2b-2): PIC and Gaussian-PIC return Float64, spectral
   the beams' type, the soft Gaussian its solver's type; the default derived scale on Float32 beams sums
   the overlap in Float32 (5.0e-7 to 2.9e-6). One type for all?
3. **The soft Gaussian under answer 3** (JF Q1): it keeps its own promotion (an explicit Float64 solver
   promotes Float32 beams' moments and scales); follow the beams' type too (moves every Float32-beam
   Gaussian result at the 1e-7 class)?
4. Smaller: Float64 luminosity buffers under `field_precision = :single` (JF Q5); the slice-aligned
   luminosity deposits in Float64 for a bitwise one-rank collide under a stated Float64 scale (FX2 Q2);
   a beam-precision field on the PIC backend contract (JF Q4, FX2 Q3); the aspect warning on rank 0 only
   (JF Q3).

Rounding classes:
5. **Kernel rewrites as a later row** (JC Q3, FX1 Q4): the bend faces' px as `px + b1 x1 sin e`, the
   face pair at b1 = 0 skipped (an identity in exact arithmetic), the Lorentz boost's `h0` by unit I's
   identity, the chromatic drift's `sqrt(1 - q) - 1` as `-q / (1 + sqrt(1 - q))`; each moves CPU results
   by the class's current size The faces' bounds, after the field-free rows (S1-3), are 262144 up to 0.1
   rad and 1048576 up to 0.5 rad (FX4 Q1).
6. **Refuse at compile** a curved body turning a quarter turn or more per step, or more than 3.14 rad per
   body step (JC Q4, FX1 Q3)? Today such instances are unmeasured and NOT JUDGED.
7. **The measured ranges** chosen as practical use (FX1 Q1: pitch to 10 mrad, faces to 0.5 rad, half
   crossing angle to 0.03 rad, patch angles to 0.1 rad and offsets to 1 m, x-y coupling to 0.5, solenoid
   to 3.14 rad per step, thin crab cavity to 8 harmonics and strength 100), and a near-round elliptic beam
   row (JC Q2: the algorithm difference alone reaches 2150 ulps there against 4096). Any too narrow?
8. **The bound rule** (FX1 Q2): x4 to a power of two at 10000 particles raised fourteen bounds by one or
   two powers of two; keep, or a fixed margin where the measurement grew?
9. **Float32 in the verdict** (JC Q1): a precision in the point (Float32 rows measured and judged), or
   Float32 as a recorded diagnostic (77 rows within the Float64 bounds today)?
9b. Smaller: the RNG seed as part of the point (FX4 Q3); `validation/lattice_cells.jl` at 1024 particles
   so its CPU/CUDA leg judges the class (FX4 Q4); the gate's N = 2000 as the one guarded copy of a reader's
   count, or the gate reading it from Octopus (FX4 Q2).

Analysis:
10. **A second, a-posteriori error** (QA Q1, FX3 Q2): the stated error is the acceptance's guarantee (3.0e-10
    m at the suppressed point, where the actual error is below 1e-18 m; unavailable on the D12 weak
    cavity although its graph's residual is about 1e-16). Report the Kantorovich bound at the graph's
    actual residual beside it?
11. Smaller: `h_error` (QA Q2); a stated error for the coasting (D24) eta (QA Q3); a dedicated
    determination reason for "certified, but the floor bounds no error" in the frozen vocabulary (FX3 Q1).

Elements:
12. **The PTC cavities' strength beside a ramp** (QE Q1): a plain `strength` is stale under a ramp as the
    thin cavity's is (refused there), but the PTC kinds have no voltage route, so refusing it would leave
    no spelling; accept it documented, or give the PTC cavities a physical-strength route?
13. **A flag on a knob** (QE Q2): read its resolved 0/1 as false/true (the MAD-X translator's live
    `kill_exi_fringe` rests on it), or refuse flags on knobs?

The Green cache (QC):
14. **The default `green_cache_growth = 0.25`** is in effect a 1.35x coarser mesh (no dynamics penalty
    measured; the converged answer unchanged; no field-structure observable measured): keep it, and
    record the effective cell in the run artifact; measure a field-structure observable (tune footprint,
    coherent modes, luminosity) at a production point before any default changes?
15. **The emittance harness's premise** ("all growth is numerical"): name the early beam-beam relaxation in
    its header, and exclude the first 50-100 turns from the slope (moves every recorded number)?

## 7. Amendments to frozen design notes

None: no design note states the rounding-class rule (it lives in the `CrossBackendRounding` docstring);
the dispersion's stated error lives in the theory note (living) and the analysis docstrings.

## 8. Ledger

- `docs/todo.md`: closed into the archive: the Watch row "Cross-backend rounding classes: composition,
  regime, algorithm", the row "The radiation element's declared cross-backend rounding class is exceeded on
  a coupled, dispersive, damping-only element" and the row "Plan step 5b's questions for the owner"; the
  Minor pointer row loses the five Float32 ids (F-27, F-28, F-30, F-33, F-37), and the fix campaign row
  unit J, U32-3 and U37-7; opened: "Plan step 6's questions for the owner" (section 6); the plan of
  record's step (6) done; the latest-closure line.
- `docs/history/todo_ledger_archive.md`: a dated section with the three closed rows as they stood, and CI
  run 516 (green).
- `docs/README.md`: the index entry for this record. `docs/experiences.md`: six lessons ("A count relative
  to a moving scale is monotone in nothing"; "A stated range is a guard, or nothing checks it"; "A bound
  derived by linearization is an estimate until its remainder is bounded"; "A restored precision is only as
  wide as its narrowest input"; "A study's baseline names its cache setting, or the comparison measures the
  cache"; "A unit's green script is a measurement of its tree, not of the batch").
- `docs/HANDOFF.md`: the plan step 7 handoff follows with the gate's record (the consumed plan step 6
  handoff copied to `result/handoff/`).
- The untracked 2026-11-05 node dossier carries the study's addendum (section 2).

## 9. Not verified

- The CUDA arm of the study (QC ran CPU only); grid 256, `:source_slice`, the node arm at grid 128 x 480k,
  growth 1.0 beyond 30k and 300k; any field-structure observable.
- Luminosity under MPI at more than one rank after FX2 (the one-rank pins ran).
- The census's full driver run after FX3 (its in-process families were re-run by FX3's recorder probe;
  the census selection testset runs in every gate).

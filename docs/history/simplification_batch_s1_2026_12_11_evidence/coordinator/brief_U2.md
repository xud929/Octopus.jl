# Unit U2 brief: the 256-bit routes in `src/` (2026-12-11)

You are unit **U2** of the Octopus session that runs the first session of the **rounding policy's simplification
batch** (`docs/design/rounding_simplification.md`, the note, approved by the owner today with every default of its
section 12). Octopus is a Julia accelerator-physics package (the root of your worktree). Read `AGENTS.md` first
(invariants, the verification matrix), then this brief, then the note's **section 3** (lines 206-264) whole, section 9's
rows for the files you touch (lines 661-710), section 11's U2 row and section 12's questions 11 and 14. You IMPLEMENT,
red first, with the blast radius searched. You commit on your own branch; you never push, never touch `main`, never
edit the ledger (`docs/todo.md`, `docs/history/todo_ledger_archive.md`, `docs/experiences.md`, `docs/HANDOFF.md`).

Your unit row (section 11): "the 256-bit routes in `src/` (section 3: the strong beam's three seams with a faster
w(z), the draw seam, the turn-table digest and its refusal's advice, the runtime rows' builder, `ParticleLinear6D`'s
BigFloat, the widening through T), `_no_exact_route`". Done when: "X runs and verifies on every instance (266 today);
the no-route tripwire both ways; the PSD check's probing tests green". Red first: "an elliptic beam's X refused by a
`MethodError`; `M/repro_turntable_bigfloat.jl`'s advice; the leaf check on `rf modulated`, `crab modulated` and the
composed line". The reader (G, X, the untouched check, `DeclaredClass`) is NOT yours: unit U1 writes it next session on
your routes. "X runs and verifies" means, for you: `_cross_backend_in_precision(spec, BigFloat)` builds and the triage's
three verifications (every float leaf a BigFloat; the 2^-180 nudge; the 512-bit agreement on 16 particles;
`validation/rounding_triage.jl:52-58`, `verify_reference!`) pass on every instance of the triage and of the census's
instance set, through `src/` alone, with no probe seam installed.

## Setup (first)

- Your worktree was created at `origin/main`. Bring it to the batch's base: `git merge --ff-only 3962dce` (local
  `main`: unit UF integrated, unit U0's census committed; unit U6, the large-step warning, is still running in
  parallel on the CPU, NUMA node 1, and touches only `_warn_dk_large_step` and its testset: stay off those). Check `git rev-parse HEAD`.
- Every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U2`
  (a depot of its own; never plain `julia`). The GPU is yours for this unit. CPU: `numactl --cpunodebind=0 --membind=0`.
- Scratch: `/tmp/claude-octopus-sb1/U2/` (probes, small outputs); bulk to
  `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U2/`. Each output file starts with the
  command that made it. Write files with the Write tool where you can: a Bash heredoc whose text contains the letters
  g-i-t (even inside `digits`, `longitudinal`) can be refused by the worktree guard. `/tmp` is small.

## The prototypes (unit M's; probe-only, type piracy there; yours must not pirate)

`docs/history/simplification_note_2026_12_11_evidence/probes/M/`: `m_common.jl` (the strong beam's seams, `w_big`, the
draw seam, the Faddeeva switch), `m2_measure.jl` (the turn-table seam), `m3_runtime_rows.jl`, `m3_particle_tunes.jl`,
`m3_f32_params.jl` (the Float32 reference through T), `repro_turntable_bigfloat.jl`; the reviewer's
`R/r_cholesky_psd.jl` (the PSD check as a Cholesky: the same verdicts, BigFloat and ForwardDiff duals carried) and
`R/r_faddeeva_second_method.jl`. Unit U0's census (this session; its report:
`/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/reports/U0_report.md`, its probes in
`docs/history/simplification_batch_s1_2026_12_11_evidence/U0/`) ran the whole instance set with M's seams: its no-route
list, its failed verifications and its costs are your targets and your baseline.

**What U0 found that is yours** (its report is the file above; numbers on tree `65d772b`):
- With unit M's seams (`U0/probes/u0_seams.jl`, a verbatim copy of `M/m_common.jl`) plus the turn-table seam,
  `ParticleLinear6D` allowing BigFloat, the runtime RF rows rebuilt by their own builder and the widening through T
  (`U0/probes/u0_census_lib.jl`, functions `bigT` / `rt`: every stored float parameter, nested spec, `LineEntry`,
  matrix, `TurnTable` entry, `WhiteNoise` sigma (made `WhiteNoise{BigFloat}(BigFloat(T(sigma)))`) and particle-tune
  source rounded through T, then widened), **all 289 instances of the census, both precisions, have a route and
  verify** (leaves, the 2^-180 nudge moving the output 1e-52 to 1e-55, the 512-bit run). Without the widening the
  leaf check fails on `linear6d particle tunes` and the composed line (leaf `line[1].source.groups[1].source`) and on
  `rf modulated` / `crab modulated` (the sigma). That is your target: the same through `src/` alone, U0's
  `bigT` / `rt` your prototype of row 6. The census's instance set (the triage's 266 plus 23 added rows) is built by
  `U0/probes/u0_run.jl`; use it to show "every instance routes and verifies" on your tree, with no probe seam.
- Cost: the strong beams are 57 % of all 256-bit time and 61 % of envX with `w_big` (N = 2000: 268 s of 256-bit runs,
  2031 s of envX over 74 instance-precisions); the costliest single row is the round-at-IP beam with 3 slices,
  Float64, 187 s at N = 2000. Report your w(z)'s time on that row and on the 110 x 12 um elliptic beam, before (M's
  `w_big`) and after.
- **A code constant the widening does not reach** (U0's `c3_fr_coeff.out`): the order-4 kernels form
  `T(_FR_D1) * hstep` etc. from the Float64 Forest-Ruth constants (`lattice_magnets.jl:28-32`, :1973-1974,
  :2065-2066, :2156, :2475-2476); the Float32 arm rounds them, the reference widens the Float64 values, and that is
  the Float32 order-4 lines' per-pass growth (the need 20 / 25.7 / 31 at 3 / 10 / 20 turns falls to 6.35 / 5.7 / 5.42
  with the constants rounded in the reference). NOT yours to change (the kernel's coefficients are a decision for the
  batch's next session): your route's docstring names it beside `SQRTPI` and `SQRT2` as a code constant the widening
  through T does not reach.

## What to do (section 3's table, row by row; each with its red-first test)

1. **The strong beams** (three refusals):
   - the covariance's PSD check (`_validated_covariance`, `src/elements/strong_beam.jl:2345`) as a Cholesky of
     `cov + tol I` (`check = false`, `issuccess`), generic; FIRST read and run the tests probing it (the refusals at
     `test/suite/elements_tracking.jl:1083`, :1405-1459, :1567-1591, and `test/suite/analysis_twiss.jl:8686`, F-121,
     ForwardDiff duals through the check) and keep every verdict;
   - a `faddeeva_w(::Complex{BigFloat})` method in `src/math/SpecialMath.jl` (no piracy on `erfcx`): `w_big`'s Taylor
     series below |z| = sqrt((p + 30) ln 2) and the asymptotic series above, at the current precision p, with a faster
     form near |z| = 14 where the series is slow (a continued fraction, or the asymptotic series' radius lowered with
     the Stokes term handled; measure: unit M's 0.14 to 4.0 ms per call at 256 bits); its accuracy checked against a
     1024-bit series on M's 2508-point grid and across every switch (keep the check as a test or a validation
     script); its docstring names the floors (the note's "Floors of the strong beam's reference": the round Gaussian's
     7-term series, `SQRTPI`, `SQRT2` as Float64 literals);
   - `_near_round_conditioning_factor` (`strong_beam.jl:1859-1862`): BigFloat gets Float64's 64; its test
     (`elements_tracking.jl:1005-1015`) keeps Float16's refusal.
   Red first: an elliptic beam's 256-bit build refused by a `MethodError` on the base.
2. **The drawing kinds** (the radiation element's excitation, the white-noise rules): one seam, a scoped shadow type S
   (the arm's T) set while a reference runs (`Base.ScopedValues`, not a global `Ref`), the BigFloat methods of
   `octopus_normal`, `octopus_normal_pair`, `octopus_uniform01` returning the draw computed in S, widened exactly; the
   preflight (`_refuse_undrawable_counter_draws`, `src/track/phase6d_track.jl:445`) letting a BigFloat line through
   while S is set; outside the scope both refusals stand (`src/math/counter_rng.jl:489`; the derived draws property of
   `test/suite/beam_core.jl:45-296` unchanged). A concurrency surface: the CPU route's worker tasks must see the scope
   (a task created before it does not): test it at four threads, the `Core.Box` tripwire green, thread-count
   invariance. Name the entry that sets the scope (the reference builder, so that a user never sets it by hand).
3. **The turn-table cavity**: the digest over the entries' Float64 values (exact for a table widened from Float64 or
   Float32) at construction and at the compile's re-digest (`src/elements/turn_modulated.jl:302`, :906-907); the
   refusal's advice (`rf_cavity.jl:1422`, `crab_cavity.jl:715`, "convert the table to BigFloat") made true and
   followed by a test, red first (`M/repro_turntable_bigfloat.jl`). A table digest moving is a change to a stored
   identity: find every reader of the digest (run artifacts, provenance, the snapshot) and show a Float64 / Float32
   table's digest unchanged, or say exactly what moves.
4. **The runtime RF rows**: the row's own builder called with BigFloat (`compile_runtime` of the widened spec,
   `_attach_survey`), so the instance table's runtime rows have a 256-bit build (`src/contracts/Contracts.jl`'s regime
   table; `M/m3_runtime_rows.jl`).
5. **`ParticleLinear6D`** (`src/elements/particle_tunes.jl:376`): BigFloat allowed in that one check.
6. **The widening through T** (question 11), in `_cross_backend_in_precision` itself (`Contracts.jl:2937`): a T
   instance's BigFloat build rounds every stored parameter through T first (`BigFloat(T(p))`), rule parameters,
   sources and table entries included (a `WhiteNoise` sigma, `T(rule.sigma) * n` at `turn_modulated.jl:1093`; the
   particle-tune source), so the leaf check passes on `rf modulated`, `crab modulated`, `linear6d particle tunes` and
   the backend script's composed line (red first: the leaf check failing there on the base). The Float64 and Float32
   conversions are unchanged. The 256-bit pins that widen a Float32 instance (`elements_tracking.jl:6331`, :6519,
   :7425) then read the reference through T: re-read their Float32 numbers and re-point them with the number each
   moved by.
7. **`_no_exact_route(op) -> reason::String`**: one hook, a routed default, no method today; its tripwire both ways (a
   kind whose BigFloat build fails without a declared reason is red by name; every declared reason is reached by an
   instance whose build does fail). Where the tripwire runs: beside the class testset's route checks in
   `elements_tracking.jl` (U1 moves it later); a derived instance list (the registry's kinds' points and the regime
   table), not a hand-copied one.
8. **The triage** (`validation/rounding_triage.jl`): drop its "no 256-bit reference" fallback for the families above
   (a failed build becomes red by name), so that its full mode on your tree runs and verifies every instance with no
   probe seam; run it (full, both precisions, CUDA) and report every instance's verification. Its header updated.

## Checks (the matrix's rows: contracts and acceptance, CUDA-reachable code, concurrency surfaces)

- Before each change, find every test probing the old behavior (the section 9 rows name them) and run it red/green.
- `only=elements_tracking.jl`, `only=beam_core.jl`, `only=analysis_twiss.jl`, `only=turn_modulation.jl`,
  `only=cuda.jl`, `only=emittance_interface.jl`, `only=core.jl` on your final tree (one at a time, through your
  wrapper); `validation/tracking_backend_consistency.jl` (CUDA) for its verdict and wall time against 1800 s; the
  device IR of every kernel you touched still compiles (the strong-beam kernel: `faddeeva_w` gains a BigFloat method
  only, the device form is unchanged; say so with the evidence).

## Commit and report

- Commit on your branch (one commit per row of the list above if that reads better, or one), `git commit -F <file>`,
  subject `feat(contracts): ...` or `fix(...)` lower case; body: what, why (the note's section 3, the owner's question
  11), the red-first evidence, the moved pins with numbers, the checks run and "no gate ran: the session's full gate
  covers it before the push"; last line `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Probes and small
  outputs under `docs/history/simplification_batch_s1_2026_12_11_evidence/U2/`.
- Your FINAL MESSAGE is the report (also `/tmp/claude-octopus-sb1/U2/report.md` if the harness lets you): branch and
  commits; per row: the red run, the change, the green run, the moved pins; the 256-bit w(z)'s accuracy and cost; the
  triage's full verification table summary; each suite file run with its result line and minutes; what did not run;
  anything surprising (a defect found on the way is reported with a reproduction, not fixed).
- Rules: `docs/experiences.md`, in particular "A 256-bit reference is as exact as the series inside the kernel", "A
  256-bit reference built from the wider literal is the exact answer to another problem", "A table built lazily
  inherits the scope of its first caller", "A new route to an old state inherits the old route's missing guards", "A
  serializer is the strictest reader of metadata", "A new input type at an entry point is a method on every helper that
  dispatches on the old ones". Stop and report after about five hours of work in any case.

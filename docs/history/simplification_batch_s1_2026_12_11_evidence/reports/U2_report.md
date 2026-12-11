# Unit U2 report: the 256-bit routes in `src/` (saved by the coordinator from the unit's final message, 2026-12-11)

Branch `worktree-agent-a6f88f34bfcc89806`, base `3962dce`, six commits (none pushed): `af36b2b` feat(contracts): the
routes, the widening through T, the no-route hook; `b6dff43` fix(math): the Dawson form looped forever at z = 0;
`20ee981` docs(validation): the w(z) check's measured numbers; `aa27440` fix(contracts): MPFR deadlock fixed by warming
the constant caches; `c60b55d` fix(math): a lost particle's NaN passes through the BigFloat w(z); `0ee1a8d`
docs(history): run evidence. Evidence `docs/history/simplification_batch_s1_2026_12_11_evidence/U2/{out,probes}/`; bulk
`result/simplification_batch_s1_2026_12_11/U2/`.

## Per row
1. **Strong beams.** Red on base (`out/red_routes_base.out`): an elliptic beam's 256-bit build fails with `MethodError
   eigvals!(::Symmetric{BigFloat})`. PSD check: `_validated_covariance` asks whether `cholesky(Symmetric(cov + tol I);
   check=false)` succeeds; verdicts at the edge unchanged (-0.99 tol accepted, -1.01 tol refused, Float64 and Float32 at
   n = 2, 4, 6); BigFloat and ForwardDiff duals go through; the probing tests green (`elements_tracking` :1083,
   :1405-1459, :1567-1591; `analysis_twiss`'s F-121 dual test, its comment updated). `faddeeva_w(::Complex{BigFloat})`
   in `SpecialMath.jl`, no piracy on `erfcx`, four forms: |z| >= sqrt((p + 30) ln 2) M's asymptotic series; y |z| >= 30
   Laplace's continued fraction (modified Lentz); elsewhere a Dawson-integral form w = e^{-z^2}(1 + 2i/sqrt(pi)
   int_0^z e^{t^2} dt), cancelling about 2 log2(e) y^2 bits where Taylor's series cancels log2(e) |z|^2; y < 0
   reflection. Non-finite arguments return the Float64 host value widened (NaN stays NaN). Docstring names the floors
   (`SQRTPI`, `SQRT2`, the 7-term round series). Near-round factor: BigFloat gets Float64's 64; the note's outer edge
   1.3e-19 is wrong: with eps(BigFloat) = 2^-255 it is 2.3e-19; the test still refuses Float16.
2. **Draw seam.** `_DRAW_SHADOW` a `ScopedValue`, set only by `_with_exact_reference(f, T)` (the named entry); inside,
   the BigFloat methods of `octopus_uniform01` and `octopus_normal_pair` (through it `octopus_normal`) return the arm's
   draw widened exactly and the preflight lets a BigFloat line through; outside both refusals stand; the derived draws
   property in `beam_core` unchanged. New testset: bitwise equality with the T draw; refusals outside the scope; a task
   created before the scope does not see it; a BigFloat radiation line under 1 and 4 workers bitwise equal
   (thread-count invariance), within 16 eps of the Float64 run. `core.jl` green (the `Core.Box` sweep included).
3. **Turn table.** `_turn_table_digest`: Float16/32/64 tables keep their own-byte digest (no reader moves: the
   provenance receipt, the equal-digest warnings in `Tasks.jl`, the seed-drift and slot walks, the run-artifact
   attribute; the TOML snapshot uses its own sha256). A BigFloat table digests over its Float64 values; an entry not a
   Float64 value refused by name; taken at construction and at the compile's re-digest. Red on base (M's repro). The new
   testset follows the advice for RF and crab cavities and pins the Float64/Float32 digests. Changes: a BigFloat table
   widened from Float32 gets the digest of the equal-valued Float64 table, not the Float32 table's.
4. **Runtime RF rows.** `_cross_backend_runtime_rows(P, survey)` the regime table's one builder;
   `_cross_backend_runtime_reference(label, T)` builds their 256-bit reference. Red on base: refused.
5. **`ParticleLinear6D`** allows BigFloat (red on base: refused by name).
6. **Widening through T.** `_cross_backend_in_precision(spec, ::Type{BigFloat})` rounds every stored float through the
   instance's T (`_widen_through`): nested specs, tuples, arrays, a line's members and placement overrides, `TurnTable`,
   `WhiteNoise` / `PinkNoise` sigma and particle-tune sources (all widened to BigFloat), Irrationals; integers kept.
   Float64 and Float32 conversions unchanged. The docstring names what it does not reach: `SQRTPI`, `SQRT2`,
   `_FR_D1/D2/K1/K2`. The leaf check passes on rf modulated, crab modulated, linear6d particle tunes and the composed
   line, both precisions. Moved pins (Float32 only; Float64 bitwise unchanged; `out/pins_base.out` vs `out/pins_new.out`):

   | pin | before (CPU / CUDA) | after (CPU / CUDA) | bound |
   |---|---|---|---|
   | drift-kick body, all cases | | moved -0.41 to +0.14 ulps | stands |
   | order-4 pure dipole | 6.89 / 5.77 | 4.02 / 2.63 | stands |
   | order-4, k1 3 at nst 6 | 16.8 / 12.6 | 15.6 / 11.4 | 128 -> 64 (its own 4x rule) |
   | weak-bend frame-arc row, z | 6.41 | 7.89 | stands (64) |
   | weak-bend departure row, z | 3.8 | 1.79 | stands |
   | weak-bend set, overall | | moved -2.0 to +1.5 ulps | all stand |

7. **`_no_exact_route(element) -> Union{Nothing,String}`**: default "routed" with tuple and line walks; no kind declares a
   reason; beside it the one builder `_cross_backend_exact_reference(el, T; label)`. Tripwire in `elements_tracking`
   beside the class testset, over a derived list (registry kinds at their points, frozen examples, regime rows, both
   precisions): 978 passes; red by name for a failed build with no reason, red for a stale declaration, checks every
   declaring method is reached; a witness (a bare runtime op without its label) shows red.
8. **Triage.** Fallbacks gone (no Float64 proxy, no "draws" exclusion); a failed build an error unless declared;
   references built and run inside `_with_exact_reference`; the 512-bit check rebuilds from the T instance; a new
   column for Float32 rows, the literal reference's distance, reported only (over 260 rows median 0.23 ulps, largest 172,
   an order-4 drift-kick at its kick-dipole mismatch edge); header and `validation/README.md` updated; `QUICK_SET` now
   expects a reference for the strong beam.

## Verification and the 256-bit w(z)
- Every instance routes and verifies through `src/` alone (`out/census_routes_s*.out`): 580 of 580 (the triage's 266,
  U0's 23 added rows, case L at 32 cells, both precisions, 16 particles); all three checks (leaves; the 2^-180 nudge
  moving the output 1e-52 to 1e-55; the 512-bit gap below 1e-75).
- Triage full mode, CUDA, 16 threads, on `c60b55d`: "ROUNDING TRIAGE COMPLETE: 532 rows (A 427, B 67, F 38), every
  256-bit reference verified", 2901 s; no-reference list empty. F: 36 strong-beam rows (the T1 ratio reading the
  Float64 CPU erfcx near round and the device's Weideman form against their first exact reference: U0's declared
  classes); two rows the Float32 tilted faced bend's z.
- Quick mode (the gate's CUDA arm): 10 rows, all A, all verified, 125 s (before 102-113 s).
- w(z) accuracy (`validation/faddeeva_bigfloat.jl`, PASSED, 71 s): 2508-point grid asymptotic 2^-256.2, continued
  fraction 2^-256.1, Dawson 2^-256.1; every switch 2^-256.4 at 256 bits, 2^-512.4 at 512; the suite testset one point
  of each form and switch, plus z = 0 and NaN.
- w(z) cost per call: Dawson 0.1-1.4 ms (1.4-2.8x faster than M's `w_big`), continued fraction 0.4-0.8 ms (2.8-11x),
  asymptotic unchanged. Whole reference runs (N = 2000, 3 turns, 8 threads, `out/wcost.out`): round at IP 3 slices 6.13
  s (M: 16.38); 110 x 12 um elliptic 1.10 s (1.54); round at IP alpha 1.56 s (9.18).
- Device IR: the `SpecialMath.jl` and `counter_rng.jl` diffs are additions only (193 lines, 0 removed), BigFloat
  methods only; `faddeeva_w_upper_reim` and the Float32/Float64 draws untouched; `cuda.jl`, the triage's CUDA arms and
  the backend script green.

## Suite files and scripts (wrapper, 4 threads, one at a time)

| file | tree | result | minutes |
|---|---|---|---|
| only=core | aa27440 | 25 units / 398 passes | 4.9 |
| only=beam_core | aa27440 | 2963 passes | 9.0 |
| only=turn_modulation | aa27440 | 2134 passes | 11.9 |
| only=emittance_interface | aa27440 | 367 passes | 4.9 |
| only=analysis_twiss | aa27440 | 110992 passes | 5.9 |
| only=elements_tracking | c60b55d | 10342 passes | 35.5 |
| only=cuda | c60b55d | 928 passes | 11.9 |

Every file passed its accounting, no skips (`cuda`'s first run on `aa27440` passed its tests but failed the accounting
because `c60b55d` was committed mid-run). U2's new tests add ~4.5 min to `elements_tracking` (the tripwire 3m28s, the
widening testset 43 s). `validation/tracking_backend_consistency.jl` (CUDA required, `c60b55d`): exit 0, no failed
status, 784 s wall.

## Not run
No gate. The red-first runs of the seven new testsets used U2's suite files against the base's src
(`out/extracted_red_base.out`, all red). The MPFR deadlock not reduced to a test (its evidence: the full triage getting
past the instance where it hung). The `@element_spec` template and checklist items for `_no_exact_route` left to U1.

## Surprises (found and fixed in U2's own new code)
1. Infinite loop at z = 0 in the Dawson form's stopping rule (every term and the sum 0, so `<` never held); found by the
   validation script (21 minutes in `_faddeeva_big_dawson`); fixed in `b6dff43`.
2. A process deadlock between Julia and MPFR in threaded BigFloat runs: MPFR's process-wide constant cache grows under a
   lock and reallocates through Julia's allocator, which can trigger a GC; threads blocked on that lock never reach a
   safepoint, so the process sleeps at 0 % CPU (the triage's 16-thread run at the strong beam's 512-bit check; backtrace
   `out/triage_deadlock_af36b2b.out`). Fix `aa27440`: fill the caches at max(4096, 4p) bits in `_with_exact_reference`
   before any worker runs. Threaded BigFloat code outside that entry keeps the hazard (a Julia/MPFR matter).
3. The composed line's aperture losses (895 of 2000) leave NaN coordinates; the first BigFloat w(z) threw `DomainError`
   on them; the census's 16 particles never lost one. Fixed in `c60b55d`.
4. The note's 1.3e-19 near-round edge is wrong: 2.3e-19 at 256 bits.

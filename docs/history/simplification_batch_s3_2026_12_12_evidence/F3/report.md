<!-- Unit F3's final report, saved by the coordinator from its final message (2026-12-12; the harness refused the unit's own write). Commits 1ef3091e..287bcf6a on the unit's branch, rebased onto main 48f9990f and fast-forwarded. -->

# Unit F3 report (rounding simplification batch, third session, 2026-12-12)

**Status:** RV-6, RV-16 and RV-10 are fixed with red-first evidence. Every check the brief names was green on 04d766f (main 4fde59f: F5 + F4 + F2 + F6, plus my commits). F1 (b2d7f4d) landed at the end of my five hours, so none of those runs read F1; the rounding files and the backend script still need a run on the rebased tree.

Branch `worktree-agent-a1e5467b5ee67e158`, rebased onto main b2d7f4d cleanly, working tree clean, no process of mine running.

## Commits (on b2d7f4d)

| commit | what |
|---|---|
| `1ef3091e` | fix(contracts): the widening through T reaches SpectralNoise tables and knob expressions, checked on the spec (RV-6) |
| `53fc9503` | fix(elements): MPFR's constant caches warmed at load for the compile's 256-bit designs (RV-10) |
| `c94a888a` | fix(validation): the backend script accepts only the NOT JUDGED reason a set instance can give (RV-16) |
| `ba97677a` | fix(knobs): `resolve_knobs` evaluates each knob parameter once (my own neighbour defect in 1ef3091e) |
| `869b036d` | fix(validation): the backend script reads G's reasons from its own tree when run as a script (my own defect in c94a888a, found by the whole run) |
| `287bcf6a` | docs(history): the suite and script runs |

- **Evidence:** `docs/history/simplification_batch_s3_2026_12_12_evidence/F3/{probes,out}/`. `out/f3_suite_runs.out` has every run row.
- **Bulk logs:** `result/simplification_batch_s3_2026_12_12/F3/`; the earlier trees' logs are under `on_0581eb4/` and `on_a665205/`.
- **`report.md` is not committed:** the harness refuses a report file from a subagent ("Subagents should return findings as text"). Please save this message as `F3/report.md`.
- **Files outside my ownership, each touched minimally:**
  - `src/elements/beam_line.jl`: the `LineEntry` widening method only.
  - `src/Octopus.jl`: one call in `__init__`.
  - `validation/README.md`: one sentence in the backend script's section.
  - `test/suite/common.jl`: `rounding_suite_widening` plus new helpers after it; not F1's rule helpers or F2's witness table.
  - `test/suite/elements_tracking.jl`: a new testset after the design-memo testset, not inside a warning testset.

## 1. RV-6: the widening through T (`1ef3091e`, `ba97677a`)

### SpectralNoise
- **Change:** inside the draw seam (`_DRAW_SHADOW`), `_resolve_turn_rule(::SpectralNoise, slot, BigFloat)` synthesises the table the arm in S synthesises and widens it exactly. Outside the seam a BigFloat cavity behaves as before.
- **Kept fields:** the widening keeps the rule. A new declaration `_widening_kept_fields(::SpectralNoise) = (:sigma, :band, :lb, :ub, :f_rev)` names the floats it keeps (default `()`).
- **Deviation from the brief's first option, decided by measurement:** I did not round sigma and the band through T. The arm's compile reads them in Float64 whatever T. Rounding them through Float32 first synthesises a different table (`out/f3_widen_base.out` part 4):
  - 35 of 64 entries differ (pink);
  - 16 of 64 differ (flat);
  - 17358 of 65536 differ (flat, 2^16 turns);
  - the band edges also choose the bins.

  So I took the brief's alternative, "synthesise in T and widen". The reference now runs the arm's table bit for bit.

### Knob expressions
- `_widen_through(S, ::ElementSpec)` first resolves knobs with `resolve_knobs` (flag rule included), then rounds the values through S.
- A placement's override on a knob goes through the new one-body helper `_resolve_knob_value` (`src/knobs/Knobs.jl`), which `resolve_knobs` now also uses.
- `_widen_through(S, ::AbstractKnobExpression)` covers an expression met anywhere else.
- `ba97677a`: my refactor had made `resolve_knobs` evaluate each knob twice; it reads them once again.

### The tripwire on the spec
`rounding_suite_widened_spec(T)` in `common.jl`, called by both rounding files' widening testsets, checks three things:
- every float of the widened spec of every spec instance of the set (280 per precision on the final tree), at any depth, is a value of T, except the declared kept fields;
- every value the widening hands its fallback `x -> x` holds no float (red by name otherwise);
- RV's three cases (crab cavity with SpectralNoise on phase and strength, RF cavity with SpectralNoise on strength, quadrupole with k1 = `0.3 * 4`): reference tables equal the arm's widened, entry by entry, and the knob quadrupole equals its literal twin leaf by leaf.

### Users of the fallback on the set (each without a float field)
- Bool (93), Int64 (744), UInt64 (8), Nothing (233), String (8), Symbol (335), XYCouplingMode (3);
- Symplectic6DMap (34), NonSymplectic6DMap (21), Radiation6DMap (6), WeakStrongBeamBeamMap (74);
- HirataParaxialDrift (30), ChromaticDrift (4), ExactHamiltonianDrift (3).

SpectralNoise and KnobCall reached the fallback holding floats before the fix; both now have methods.

### Red and green
- **Red (new test on df4f7f0's src, extracted, `out/f3_widen_red.out`):** a prelude supplies `_widening_kept_fields`'s empty default; without it the base errors on the undefined name.
  - Float32: 24 tests, 9 failed — every case red: spec floats off T 10/5/1; the fallback holding floats; compiled tables 64+64 and 64 entries off the arm's; knob k1 1.19999999999999996 against 1.20000004768371582.
  - Float64: 21 tests, 3 failed (the fallback).
- **Green (extracted):** Float32 24/24, Float64 21/21.
- **Probe `f3_widen.jl` on the fixed tree:** 0 table entries off the arm's; 0 of 19 knob-quadrupole leaves off the literal twin's.

### Probing tests and scripts found first
- `rounding_suite_routes` and `rounding_suite_judge`;
- `validation/rounding_triage.jl` and `validation/strong_beam_kick_fingerprint.jl` (callers of the BigFloat widening);
- turn_modulation.jl's BigFloat table testset (no SpectralNoise in BigFloat anywhere in the suite);
- the knob testsets: lattice_machine.jl was added to my runs for this reason.

## 2. RV-16: the backend script's NOT JUDGED reasons (`c94a888a`, `869b036d`)

The script accepts one reason, `_ACCEPTED_NOT_JUDGED`: "the line holds a member whose declared class bounds CPU against CUDA". Both the line arm and the per-instance arm use it. The per-instance arm now fails the run on any other reason, naming the instance, precision, turns and reason. At start-up the script checks that `src/contracts/rounding_reader.jl` still contains the phrase.

How each of G's reasons applies to a set instance:
- **A declared member:** the set can give it. Accepted.
- **Another precision:** cannot occur; the set is built in Float64 and Float32.
- **"No particle is finite on both arms":** a defect of the row.
- **"Above its declared class's n turns":** a defect, because the script reads each instance only at its row's turns, so such an instance would be judged nowhere in the script.
- **The contract's "both arms ran on one backend":** cannot occur; every arm is CPU against CUDA.

Red and green (`probes/f3_backend_synthetic.jl`, CUDA, N = suite; the set cut to 2 rows plus a synthetic aperture of 1e-12 m that kills every particle, in Float32):
- **Base script:** exits 0, "...1 in Float32 NOT JUDGED (named above)", "validation complete".
- **Fixed script:** fails with "G NOT JUDGED for a reason no instance of the rounding set should give ...: no particle is finite on both arms".

Surprising: with the synthetic row in Float64 as well, the base script stopped on the stated atol/rtol, which it reads in Float64 only. So in Float64 the base caught a beam lost whole only by that accident (`out/f3_backend_synthetic_base_f64row.out`).

My own defect (`869b036d`): the first standalone whole run, on 3b5692b, threw `joinpath(::Nothing, ...)`. `pkgdir(Octopus)` is `nothing` when the script includes `src/` itself; the synthetic runs had loaded Octopus as a package, so they missed it (`out/tracking_backend_consistency_whole_3b5692b_red.out`). The file is now read via `@__DIR__`.

## 3. RV-10: MPFR cache warming (`53fc9503`)

- **Change:** `_DESIGN_MPFR_WARM_BITS = max(4096, 4·256)` (4096), and `_warm_design_mpfr_caches()` calls the existing `_warm_mpfr_constant_caches`. `__init__` calls it once. MPFR is built with a shared cache (`mpfr_buildopt_sharedcache_p() = 1`), so one warm serves all threads.
- **Cost:**
  - **`__init__` goes from 0.1 ms to 4.3–4.4 ms** of a 518–552 ms load (`@time_imports`, twice per tree).
  - The warm itself is 3.42 ms from cold, leaving the caches at pi 4505, log2 4573, euler 4096, catalan 4096 (`out/f3_mpfr_warm_cost.out`).
- **Bitwise unchanged:** 96 bends compiled on 1 task and on 8 give identical digests on df4f7f0 and on the fix — design memo 120 entries `8b9b199d4a515b09`, warning designs 74 entries `8c3394a59992fb45` (`out/f3_design_bits_{base,fixed}.out`).
- **Surprising:** on df4f7f0 those 194 formations left every MPFR cache at 0 bits. Today's design forms (`_ExactForms` series and square roots) read none of the four constants. The warm guards a future form; it does not fix a deadlock that can occur now. The docstring says so. No deadlock was reproduced.
- **Test** (new testset in `elements_tracking.jl`): a fresh process reads the four `__gmpfr_cache_const_*` precisions, each ≥ `_DESIGN_MPFR_WARM_BITS`.
  - Red on df4f7f0: 1 pass, 2 errors (undefined constant); the base's caches read 0/0/0/0.
  - Green: 4/4.

## Runs

All runs used NUMA node 1, 4 threads, CUDA active, with the GPU shared; co-tenants are named in each log.

**Final tree 04d766f** (all of these run alongside core.jl, which read 26 units / 406 passes / 0 failed each time):

| check | result | time |
|---|---|---|
| rounding_float64.jl | ok, 10 units, 3328 pass, 0 failed, units expected 36, exactly-once violations 0 | 20.1 min |
| rounding_float32.jl | ok, 6 units, 3269 pass, 0 failed, units expected 32, violations 0 | 18.4 min |
| elements_tracking.jl | ok, 134 units, 8037 pass, 0 failed, units expected 160, violations 0 | 22.5 min |
| backend script whole (`OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate`) | exit 0: 282 Float64 + 282 Float32 instances within G, 0 + 0 NOT JUDGED, four line arms G JUDGED within it | 14 min |

**Earlier tree 0581eb4** (F5 + F4 only):

| check | result | time |
|---|---|---|
| core.jl | 26 units, 406 pass | 5.4 min |
| turn_modulation.jl | 16 units, 2130 pass | 12.4 min |
| contracts_metadata.jl | 21 units, 1318 pass | 19.1 min |
| lattice_machine.jl | 84 units, 4568 pass, 1 broken (the deliberate `@test_broken false` at line 209) | 17.4 min |

Each of these had 0 exactly-once violations.

Rebasing three times as F4/F5, F2 and F6 landed meant stopping and restarting the runs each time; the superseded logs are kept beside the final ones.

## What did not run, and what remains

- **The rounding files and the backend script on the F1-rebased tree** (b2d7f4d + my commits) — about 40 + 15 min.
  - I checked that main's `_rounding_g` still writes the accepted phrase (`_rounding_line_member_reason`, `rounding_reader.jl:153`), so my acceptance and start-up check still match.
  - Optional refinement, not done: derive the phrase from `_rounding_line_member_reason`, or use F1's structured `reason`, instead of the copied text.
- **Not run on 04d766f or later:** turn_modulation.jl, contracts_metadata.jl and lattice_machine.jl (read on 0581eb4 only).
- **Not run at all:** the full gate (the session's), and any CPU-only lane.
- **No CUDA-reachable code changed:** the BigFloat table resolution is host compile code, and no concurrency surface changed.
- **The coordinator's note on counter-relative stream ids in `Contracts.jl`** (~1133, 1391, 1395, 1431, 1435): read, not changed.

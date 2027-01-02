# U1 review of `dual_chain.patch`: does it leave ordinary numeric work alone?

afffd5bde1344ef09cbf950441263a19

Start 1798860287, end 1798864094 (`date +%s`). Base 95722560. The patch's sha256 is 0e288532…9417, which matches `candidates/SHA256`. It applied cleanly. CPU only, Julia 1.12.4. The assigned clone is unmodified.

## Verdict

- **Numeric behaviour:** I found no change in any ordinary line. In 1640 matched end-to-end cases the coordinates, exit references, messages, exception types and programmed-ring digests were identical between the two trees.
- **Live-turn cost:** a live turn allocates the same number of bytes, takes the same time within noise, and infers the same way.
- **CUDA:** all the new code is host only.
- **Defects:** nothing I found blocks the patch on numeric grounds. The most useful finding is a test gap. The roundoff bound in the live comparison can be deleted on either of its two routes and all 413 new assertions still pass, yet valid lines are then refused.

## Findings

### U1-1. The bound of the live check is untested on both routes
Severity: low to medium (test gap; the candidate itself behaves correctly). Confidence: high.

Lines: `src/tasks/turn_plan.jl:598-599` (`_turn_cell_link`) and `:613` (static link, `c.bound`). The test's zero-crossing and closed-bump cases (`test/suite/turn_modulation.jl:4028-4036`) use static phases only, so they exercise the compile check and never the live one.

I made two mutants through `OCTOPUS_EXTRACT_PRELUDE`. M2 makes the live cell link return `nothing` as its bound. M20 makes the static link return `nothing`. With either one, the four new testsets still give 196 + 144 + 58 + 15 passes.

Reproduction: `bash c2/u1/env.sh c2/u1/patched c2/u1/reach3.jl [mutant]`

| Line (dual strength, plain `gamma0 = 3.0` behind) | Candidate | M2 | M20 |
|---|---|---|---|
| A: station with live phase `TurnValue([pi/2,pi/2])`, then ring | ok, `Dual(0.00908071,-0.32113423)` | "refused turn 0 … their derivatives differ" | ok |
| B: station at static `pi/2`, then ring with live `gamma0` | ok, same number | ok | "refused turn 0 … their derivatives differ" |

Adding lines A and B to the existing loop at `:4032` would catch both mutants.

### U1-2. Other changed lines that no new test reaches
Severity: low. Confidence: high for the mutants.

| Mutant (old code restored or guard removed) | New tests | Real consequence |
|---|---|---|
| M16 `Tasks.jl:3776`, `Float64(e0)` in the species message | all pass | A dual `e0` with a heavier plain `mc2` beside a beam reference returns the bare `MethodError` again (`reach3.jl`, case C) |
| M7 `Tasks.jl:3662`, no `_primal` in `_declared_reference_eps` | all pass | A Float32-given dual `gamma0` (3.1f0) beside Float64 3.1 is refused (case D); the candidate accepts it |
| M15, live PTC link reduced to its value (`turn_plan.jl:621-627`) | all pass | Visible only through the flexible `ElementSpec` form: live `e0`, active dual `mc2`, downstream `gamma0` following it (`reach2.jl`) |
| M10, guard "a cavity beside a reference_program takes its energy…" removed (`turn_plan.jl:688`) | all pass | None found. An earlier refusal came first on every route I tried, so the message looks unreachable |
| M1, old rule in `_chain_eps` | all pass | None found in the one case I tried |
| `_local_collision_energy` guard (`strongstrong/interface.jl:5299`) | not mutated | No new test reaches it; the author says the dual case was not run |

Caught by the new tests:
- M13 (`_stored_reference_input`)
- M14 (station gain guard)
- M18 (`_ring_operand`)
- M19 (`ring.gamma`)
- M23 (live derivative comparison removed), by a single assertion, the `idle(1e-12)` case

### U1-3. The species refusal prints a remedy that cannot work beside a `reference_program`
Severity: low. Confidence: high.

`_CAVITY_PARTICLE` (`Tasks.jl:3756`) says "track the beam's coordinates, `execute!(task, beam.rep)`". Under a program the nominal reference is in scope even for a bare representation, so a user already doing that gets the same message. The neighbouring messages take a `ramp` argument for this reason.

Reproduction: `bash c2/u1/env.sh c2/u1/patched c2/u1/reach2.jl`. It tracks a bare `Phase6DRep` with a program.

```
program thin_rf_cavity, e0 knob, dual active mc2: ArgumentError: a cavity's charge and mc2 name the executing beam's particle, … To differentiate with respect to them, track the beam's coordinates, execute!(task, beam.rep)
program rf_cavity, e0 knob, dual active mc2: (the same)
```

I reached it only through `ElementSpec{K}(…)`. The friendly constructors refuse a dual `mc2` beside a knob `e0` earlier. I did not run this line on the base.

### U1-4. One numeric refusal does become an acceptance
Severity: informational. Confidence: high.

`_chain_eps` asks for `zero(T)` instead of testing `T <: AbstractFloat`. With the abstract `numeric_type=AbstractFloat`, a pair of PTC cavities changes status (`c2/u1/abs1.jl`).

| | One cavity | Two cavities |
|---|---|---|
| Base | `0.00501765929309772` | `MethodError` (`eps(AbstractFloat)`) |
| Patched | `0.00501765929309772` | `0.008035234055104014`, equal to Float64 |

This is harmless and arguably better. It does contradict the author's inference that no numeric refusal became an acceptance.

Calling the helpers directly with a String `mc2` also changes the exception text from `Float64(::String)` to `zero(::Type{String})`. I did not find an end-to-end route to that.

### U1-5. The MPI station digest allocates slightly more
Severity: informational. Confidence: high.

`turn_plan.jl:368` splats a mapped tuple into `push!`.

| Stations | Float64, base → patched | Float32, base → patched |
|---|---|---|
| 1 | 1904 → 2080 B | 1584 → 1792 B |
| 2 | 2832 → 3184 B | 2224 → 2640 B |
| 8 | 9488 → 10896 B | 7152 → 8816 B |

That is +176 or +208 bytes per station per turn. The time rises from about 1.7 to 2.0 µs for one station, and from 8.4 to 10.3 µs for eight (Float64, loaded machine). It runs only with more than one rank and a `reference_program`. Digest values were identical in all six cases.

### U1-6. Existing on both trees, not caused by the patch
Severity: informational, a possible ledger row.

The live chain check is free up to 31 cavities and then allocates. The figures are the same before and after the patch.

| Cavities | Bytes per turn | Time of the check |
|---|---|---|
| 31 | 0 | about 0.13 µs |
| 33 | 3,440 | about 5.3 µs |
| 40 | 29,984 | about 50 µs |
| 64 | 159,824 | about 0.26 ms |

## Answers to the questions

**1. Numeric equality.** Three seeded fuzzers ran on both trees and were compared as text after normalising paths: 640 + 640 + 360 cases, zero differences. The last 360 had ForwardDiff loaded.
- **Outcomes covered:** 838 accepted cases, 103 refusals during a live turn, and 397 messages containing "chain broken".
- **Inputs covered:** Float64, Float32, BigFloat, mixed given precisions, integers, rationals and knob expressions. Thin, PTC and crab cavities, and the strength, voltage, `reference=` and physical forms. Bare, scoped and referenced beams, wrong species and wrong energies, and deviations just inside and outside the tolerance. Programmed rings and strong-strong lines behind stations.
- **Complex and exact types:** a further 90 cases, including complex-step strengths, were identical.
- **Direct helper calls:** 2707 calls with odd inputs differed only as in U1-4, apart from file paths in error text.
- **Float16:** thin cavities fail on both trees before the chain, because their wave number is not finite. Float16 is therefore covered mostly by the helper calls.
- **`_station_exit_reference`:** compared with the expression it replaced on 120,000 random stations in Float64, Float32 and BigFloat, including near rest and NaN. 22,155 were refusals. There were zero differences in value, exception type or text.

**2. Cost of a live turn.** One fresh process per tree, warmed up, minimum of many repeats.
- 35 lines covered thin, PTC, accelerating, physical, live `e0`, mixed given precision, and 5 to 64 links. Bytes per refresh and per chain check were identical in all of them.
- Typical chain-check times, base / patched: thin pair 3.9 / 3.7 ns, PTC pair 13.4 / 12.9 ns, 31 links 126 / 125 ns.
- A programmed ring refresh allocates 0 bytes on both trees. `execute!` bytes per turn are equal for 1, 2 and 8 stations.
- `_local_collision_energy` allocates the same: 48 B static; 144 B (Float64) or 96 B (Float32) live.
- `_check_next_link` returns `Nothing`, with no `Any` or `Union` in `code_warntype` and no dynamic call. Links infer as `Tuple{Float64,Float64,Float64,Nothing}`.
- First-execution time is unchanged within noise, with or without ForwardDiff. One 51 s outlier did not repeat.
- Defining `_CAVITY_PARTICLE` after its use does not matter. It is a `const` read when the function runs, and the precompile testset passes.

**3. CUDA.** Host only. I parsed `src` for every use of the eight new helpers. All callers are compile, realiser, refresh, digest or collision-energy functions. No struct field, kick or `track_particle` method is in the diff. I did not compile device IR.

**4. Suite contracts.** No test pins a three-element link or the internals of `_turn_exit_gamma`. Existing pins are on message fragments, `_stored_reference_input`, `_declared_reference_eps`, `_cavity_declared_species` and allocation counts. I ran 368 testsets on the patched tree through the extractor, with 24,080 passes:
- All of `turn_modulation`, `reference_preparation`, `strong_beam_scales`, `beam_reference`, `core`, `ptc_elements`, `element_constructors`, `large_lattice_execution`, `machine_composition` and `emittance_interface`.
- The cavity, chain and station testsets of `elements_tracking`, `strong_strong` and `beam_core`.
- 39 related testsets from `contracts_metadata`, `lattice_machine`, `artifact_observers`, `task_selection`, `lattice_identity` and `analysis_twiss`.
- "The multi-process seam runs under an MPI launcher": 3085 passes at 1 to 4 ranks, including the program check. I added MPI.jl in a scratch environment for it.

Six blocks failed for extractor reasons, not because of the patch. Five `machine_composition` blocks need `TOML` or `CUDA` in `Main`. "The suite's bracket, live (2 of 2)" needs its first half. CUDA sub-checks were skipped.

**5. Red on the unfixed source.** Confirmed, with the author's counts.

| Testset | Base source with the new tests |
|---|---|
| Two cavities | 1 pass, 1 error |
| Accelerating link | 27 pass, 14 fail, 1 error |
| Reference in scope | 45 pass, 21 fail |
| Programmed ring | 10 pass, 6 fail, 1 error |

- The cause is `MethodError … Float64(::ForwardDiff.Dual…)`, the right reason.
- The error that ends the second testset comes from the PTC constructor (`rf_cavity.jl:656`), not from the chain.
- The first testset stops at its first dual track, so its later assertions never ran red. The mutants are the only evidence for them.

I found no needless complication worth changing, apart from the apparently unreachable guard in U1-2.

## Suspicions tested and found false

- `_primal(x) isa AbstractFloat` changes storage of ordinary inputs: no, over 29 values and 4 types.
- Reordered conversion and arithmetic moves the last bit or the tolerance edge: no, tested at 0.999999 and 1.000001 of the tolerance.
- The extra tuple element breaks inference, inlining or the 32-link threshold: no.
- The second dynamic call in `_local_collision_energy` adds an allocation: no.
- Loading ForwardDiff changes numeric results or first-run time: no.
- The unchanged precision rule in `_check_turn_cavity_reference` refuses a live Float32 dual `mc2` that the compile accepts: no, both are accepted (`neigh.jl`).

## Read

- `AGENTS.md`; the whole patch; `dual_chain.md`
- `src/tasks/Tasks.jl`: 1340-1400, 2690-2800, 3270-3860
- `src/tasks/turn_plan.jl`: 1-375, 375-480, 480-705
- `src/tasks/reference_program.jl`: 400-590
- `src/tasks/strongstrong/interface.jl`: 5230-5330, 5960-6060
- `src/elements/rf_cavity.jl`: 1195-1410, 1540-1860
- `src/elements/ptc_finite_length.jl`: 290-330
- `test/run_extracted_testsets.jl`, and parts of the suite files named above
- The author's `numeric.jl` and `numeric_ring.jl`, for comparison only

## Commands

- All runs used `bash c2/u1/env.sh <tree> <script>`, which sets the environment you specified.
- Scripts in `c2/u1`: `fuzz.jl`, `fuzz2.jl`, `fuzz3.jl`, `unit.jl`, `exit.jl`, `cplx.jl`, `perf.jl`, `perf2.jl`, `infer.jl`, `ttfx.jl`, `consumers.jl`, `abs.jl`, `abs1.jl`, `neigh.jl`, `reach.jl`, `reach2.jl`, `reach3.jl`, `reach4.jl`, `four.sh`, `suite.py`. Mutants are in `m/` and outputs in `o/`.
- I deleted the compiled depot, the red tree and the MPI environment to save disk. A rerun precompiles again (about 4 minutes).

## Not checked

- CUDA execution and device IR, `Pkg.test`, the fast lane and the full gate.
- Suite files and testsets not listed above.
- The derivative mathematics (U2), and the combination with `dual_beam.patch`.
- Dual coordinates through a strong-strong task.
- Strong-strong fuzzing with solvers other than the Gaussian one.
- Timings on a quiet machine. The load average was 35 to 65 on 128 CPUs, so small time differences are not evidence; the byte counts are.

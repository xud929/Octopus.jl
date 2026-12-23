# NR2: neighbour review of the knob, element and documentation part of the turn-value fix batch

Tree: /cfs/ad/dxu/Library/Julia/Octopus, uncommitted against 57fedefe. Unfixed twin: .claude/worktrees/tva-base.
Nothing in the repository was edited. Probes: result/tva/probes/NR2/ (p1 to p17, each with its .log).

## Read and run

Read: the full diff of the scope. Whole files or regions around it: Knobs.jl, turn_values.jl, turn_generators.jl,
turn_noise.jl (band to plan), linear6d.jl 415-700, thin_elements.jl, lattice_magnets.jl 4216-4300, turn_modulated.jl,
Knowledge.jl (help, compile_runtime, removed keys), overlay.jl 505-560, toml.jl (knob reader, rollback),
ExecutionMeasurement.jl 385-425, turn_plan.jl 1-330, public_api.md 931-1355, the four test diffs.
Ran (CPU, both trees where a comparison is claimed): 17 probes, every ```julia block of public_api.md in
"Turn values" and "Turn Modulation" except the MPI one, and validation/api_migration_acceleration_baseline.jl.
Not run: the suite, CUDA tracking, the MPI block, Symbolics.

## Leads

### NR2-1 [Moderate, confidence high] src/elements/linear6d.jl:692. The Linear6D refresh now allocates and is twice as slow
Regression of this batch. `map(T, matrix)` runs over a 36-tuple. Base `map` on a tuple of 32 or more entries collects
into a Vector, so the result is not inferred and the element is boxed every turn.
Measured (p9_time.jl, p5_alloc.jl), dynamic `dmu`, W equal to T, so the ordinary line pays too:
| | unfixed | batch |
|---|---|---|
| bytes per refresh, Float32 / Float64 | 0 / 0 | 1264 / 1552 |
| ns per refresh, Float32 / Float64 | 1442 / 1536 | 3197 / 3226 |
| bytes per turn of a one-element task, Float32 / Float64 | 64.6 / 64.6 | 1808.6 / 2528.6 |
| inferred return type | Linear6D{Symplectic6DMap,T} | Linear6D{Symplectic6DMap} |
D10/T10 and stage 1a of turn_values.md ask for allocation-free Linear6D optics. The suite cannot see it: its
allocation checks use crab cavities and drifts.
Verified remedy (p10_fix.jl, in-process redefinition): `ntuple(k -> T(matrix[k]), Val(36))` gives 0 bytes and
1602 / 1633 ns. Add an allocation assertion to the new Linear6D test.

### NR2-2 [Minor, confidence high] src/lattice/toml.jl:2116 and 476-479, src/tasks/ExecutionMeasurement.jl:414-425. Three sibling routes still lose the orphaned readers
`_KNOB_ORPHANS` is consumed by `_knob_dependents_locked`, which only the three entries in Knobs.jl call.
Common start: a, r = 2a, `_forget_knob!(a)`.
(a) The machine reader installs an unset knob with a literal `Set{Symbol}()`.
    p2_knobs.jl: after parse_machine, set 5.0 then 6.0: knob_value(r) = 10.0, 10.0. Correct 10.0, 12.0.
(b) A refused machine document pops the readers while installing, then its rollback deletes the entry without
    putting them back. p2_knobs.jl: declare again at 5.0, set 6.0: 10.0, 10.0. Correct 10.0, 12.0.
(c) `_measure_restore_knobs!` restores the table and not the orphans. p1_knobs.jl: a declared during the measured
    window, restored, declared again at 5.0, set 6.0: knob_value(c = 3*2a) = 30.0, 30.0. Correct 30.0, 36.0.
    Driven through the two internal functions, not through measure_execution.
Not a regression, all three were stale before. The fix is incomplete, and the value is silent. Reach is small since
`_forget_knob!` is internal. Correct: use `_knob_dependents_locked` in (a), restore the popped sets in (b), save and
restore `_KNOB_ORPHANS` in (c). A leaner cure is to derive the readers from the table's expressions at declaration,
with no second state to keep.

### NR2-3 [Minor, confidence high] src/knobs/turn_generators.jl:57. A valid iterator that stores an RNG as its seed is refused
Regression of this batch. `_holds_position` descends into any struct, not only the Base.Iterators wrappers and
closures its comment names, and calls every AbstractRNG field a position.
p12_misc.jl: `struct Seeded; rng::Xoshiro; end; iterate(s, r=copy(s.rng)) = (q=copy(r); (1e-6*randn(q), q))`.
Two iterations give the same first value, the state carries everything and supports deepcopy, which is what
public_api.md asks. Unfixed: accepted, two tasks agree (px = 1.0366878802298655e-6 in both). Batch: "needs a
deterministic iterator with its state returned by iterate. Got Seeded.", which is false of it.
Correct: descend only through Base.Iterators types, Base.Generator and closures, or document the rule and say in the
refusal which field caused it.

### NR2-4 [Minor, confidence high] src/knobs/Knobs.jl:656 and 697. Interpolation in a quoted non-Real knob works for exact reals only, and runs twice
`thunk_arg` is now supplied, but `data` is still evaluated, so each `$x` passes through `_knob_node(x)`.
p3_expr.jl: `s = :b; @knob n3.q2::Expr = :(a+$s)` and an Expr operand give "MethodError: no method matching
_knob_node(::Symbol)" (`::Expr`). `$(1//3)` is refused as a tree literal. `:(a+$(tick()))` stores `:(a + 2)` after 2 evaluations
of tick(). The new test uses `$(1+2)`, the one kind of operand that passes.
Correct: for a declared non-Real type evaluate the thunk alone, once.

### NR2-5 [Minor, confidence high] src/knowledge/Knowledge.jl:2019. The help line omits accepted fields of the Gaussian strong beam
It walks the stored schema. `element_help(:gaussian_strong_beam)` lists `thin` and not kbb, klum, beta or sigma, the
constructor's own keywords. p12_misc.jl: each of the four with a TurnValue tracks two turns.
Correct: for a kind with a stored kernel, list the kernel's live fields under the owner's keywords.

### NR2-6 [Minor, confidence high] src/knobs/turn_noise.jl, `_spectral_band` (`ub <= 0.5`). The Nyquist edge in hertz did not get the slack
p7_nyq.jl: with hi = (N/2)*f/N, 573 of 18000 random f in 1e3..1e6 give hi/f = 0.5000000000000001 and are refused,
e.g. N = 1000, f = 61423.583200792935. Loud, and none of 304004 quarter-hertz frequencies did it. The new sentence in
spectral_turn_table.md, "an edge computed as k*f_rev/N keeps its bin", is false for k = N/2.
Correct: clamp ub to 0.5 within the same 4 eps when f_rev is given.

### NR2-7 [Minor, confidence high] src/knobs/Knobs.jl:656. An interpolated pi is still refused
p3_expr.jl: `x = pi; @knob_expr($x*k)` is refused, `x*k` and `@knob_expr(pi*k)` are accepted. The new comment says
irrationals read "as they do in the macros". The `_knob_node` docstring still lists Irrational as refused.
Same place: `pi*k` with a BigFloat knob, refused before, now rounds pi to 53 bits without a word
(value - big(pi) = -1.2e-16), as the macro already did. One sentence would cover both.

### NR2-8 [Minor, confidence high] docs/guides/elements.md step 2, and the labels around it
(a) "Share that function between the two, as rf_cavity.jl and thin_elements.jl do". thin_elements.jl does not: the
    numeric compile is ThinMultipole(spec, method), the realiser builds through `_native_thin` (READ). Only
    `_thin_strengths` is shared, since this batch, and its absence was the defect just fixed.
(b) The precision refusal of a dynamic magnet still opens with the internal name: "_TurnMagnet: the beam's
    coordinates are Float32 ..." (p11_types.jl, quadrupole and sbend). The batch fixed the remedy half only.
(c) The comment in the new "Removed names" test says "in a machine snapshot and in an overlay". The loop tests the
    overlay only. The snapshot route is right (p16_station.jl), the comment is not.

## Attacked and found sound

- Forget both a knob and its reader in either order, declare again: readers return, values follow (p1).
- Declare again as a program, as a number, bare then set: right each time. A cycle through an orphan is refused and
  keeps the orphan set (p1). A compiled task follows the new and the moved value (p15).
- Orphan memory: input forgotten before reader leaves one small set until reset_knobs!. Harmless, filtered on use (p17).
- Bool knob as factor, addend, exponent, in max, nested, negated: equal to the static value (p3). One exception:
  false*(1/0) is 0.0 statically and NaN in a turn expression, which section 12 of the note covers.
- Dependency walk: caching, invalidation after a move, program to number and back. A shared program knob is lowered
  once, gives the right value in several fields, and a refusal names every field that reads it (p15).
- Irrationals on either side of every binary operator tried, e^x and log(e,x) included, no ambiguity. Float32 knobs
  give the macro's Float64 result (p3).
- Negated literal, NaN and -0.0 included, round-trips (p3).
- Hertz band: 2736 edge pairs, four spellings, N from 2 to 4096, f from 1e-300 to 1e300, zero edge included: no wrong bin
  set. Six refusals, all NR2-6. Equal edges stay refused. Tune bands are unchanged (p6).
- Linear6D: 168 cases (T, raw Float64 key, moving key). 161 equal the fresh compile to the bit, all 84 Float64 ones
  among them. The other 7 are Float32 with the moving tuple itself put in raw: at most 1.1e-11 on coordinates of 1e-5 after three turns, by the stated
  convention that a moving tuple enters in the element's type, and the refresh at nominal equals the base (p4).
  isbits holds. Dual and BigFloat optics refresh in their type and equal the base (p17).
- Thin named strengths: static, knob-held and live `k1l`, both spellings at once refused (p14).
- `_follow_station!`: station misaligned, moving, in a fixed or moving girder, in sub-lines, two stations, moving
  Gaussian: each Gaussian sits at the right energy, no gain counted twice (p16).
- New exports against Base, LinearAlgebra, CUDA, Statistics, Random, Printf, Test, HDF5, FFTW, Adapt, SpecialFunctions:
  no new clash. CUDABackend, description and name clash as before (p8).
- Overlay and snapshot refuse the removed noise keys by name before decoding (p16).
- Table input types: Float16, Float32, BigFloat, Int8, UInt64, BigInt write to a file. Rational and Bool are refused at once (p12).
- delay on an expression, set_knob! and knob_derivative on a program knob: directed messages (p15).
- Documentation: all nine non-MPI turn-value blocks run. Confirmed by measurement: the sign of the cross-spectrum delay, the
  column labels, `entry.phase = (0.1 + WhiteNoise(...),)`, 2^64*TURN, TURN == 1, a start at turn 100, the PTC gains
  92.7 and 31.4 keV against 100 keV, the policy signature. The OU variance follows from the recursion (READ).
- The acceleration baseline script completes, weak-strong ratio frozen/live 1.04 in Float64.

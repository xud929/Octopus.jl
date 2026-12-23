# U1 report: the knob language and the lowering of turn values (independent audit, 2026-12-22)

Tree: commit 57fedefe (`tva-base`), read-only. Julia 1.12.4, four threads, CPU only.

## Region and provenance

Read in full: `src/knobs/turn_values.jl` (537 lines), `src/knobs/Knobs.jl` (1362), `src/knobs/symbolic.jl` (419),
`src/tasks/turn_plan.jl` (600, for the lowering and evaluation; the MPI vote and the reference chain were read, not
probed). Read for context: `src/knobs/turn_noise.jl` lines 1-748, `src/knobs/turn_generators.jl`, the first 150 lines of
`src/tasks/turn_record.jl`, `_checked_reference_program`; `docs/design/turn_values.md` sections 0 to 8 and 11;
`docs/knob_control.md`; `docs/public_api.md` "Knob Control" through "Reading a window".
`docs/history/audit_turn_values_*` and `turn_values_stage*` were searched only after the leads were written: none of the
leads below was found there.

Executed: probes `p1` to `p11` in `result/tva/probes/U1/` (each `.jl` has its `.out`). Run one with
`OCTO_UNIT=U1 /dev/shm/octo-tva/jl --project=. --threads=4 <probe>` from the tree (`p7` also needs
`JULIA_LOAD_PATH="@:/dev/shm/octo-tva/test-env:@stdlib"`). Every lead is MEASURED unless marked READ.

No lead gives wrong physics in the documented spellings. U1-1 is the one silent trap.

## Leads

### LEAD U1-1 [Moderate, confidence high] src/knobs/turn_values.jl:237 (and src/knobs/Knobs.jl:62-69)
Claim: `TURN == n` (or a live knob reference `== number`) is silently `false`, so a condition on the turn becomes a constant.
Mechanism: deferred arithmetic now lets `TURN` and `KnobRef` stand where numbers stand, but `==` against a number falls to
Julia's `===` fallback. Every other comparison throws (`TURN > 3`: MethodError for `isless`), and `@knob_expr(TURN == 3)` is
refused by the whitelist. `==` and `!=` alone return a plain Bool. AGENTS.md: "Loud beats silent". No document warns.
Repro: `p8_misc.jl` (2). `CorrectorSpec(; hkick = TURN == 1 ? 1e-3 : 0.0)` tracked 3 turns gives px = 0.0. A kick on turn 1
gives 1e-3. Also `k = @knob u.k = 2.0; k == 2.0` gives false.

### LEAD U1-2 [Minor, confidence high] src/knobs/turn_values.jl:409 (and src/tasks/turn_plan.jl:14)
Claim: a field expression that is valid on every tracked turn is refused if it is invalid at its nominal, with a message that
does not say so and no documented remedy.
Mechanism: the compile evaluates the whole expression at the sources' nominals (TURN at 0, a table at its default 0). A domain
error escapes raw, naming neither element, field nor nominal. A non-finite nominal is reported as if the field itself were
non-finite. D6 promises a refusal naming field, element, turn value and turn. The suite pins the raw error
(`_turn_nominal(sqrt(TURN - 1))`, `test/suite/lattice_machine.jl`), but `public_api.md`, `knob_control.md` and the
`TurnValue` docstring do not state the requirement.
Repro: `p8_misc.jl` (1), windows starting at turn 1: `1e-6*sqrt(TURN-1)` gives a bare `DomainError with -1.0`; `1e-6/TURN` and
`1e-6/table` (nominal 0) give `corrector: hkick must be finite`. Correct value for `1e-6/TURN` over turns 1-3:
1.8333333333333333e-6. `turn_value` accepts expressions of this class.

### LEAD U1-3 [Minor, confidence high] src/knobs/turn_values.jl:269 (uses at 393, src/knobs/Knobs.jl:800 and 881)
Claim: the predicate "does this knob hold a turn value" walks every path of the dependency graph without memoization, so static
knobs pay 2^depth work where evaluation used to be memoized; the lowering duplicates shared dynamic knobs the same way.
Mechanism: `_has_turn_value(::KnobRef)` recurses into the registered expression with no visited set. `_knob_value_locked` calls
it at each level, and `KnobNamespace` `getproperty` calls it on every read, even of a cached static value. `_lower_turn!`
re-lowers a program-dependent knob at each reference. Before commit 9f9b60e4 neither static path had the predicate. The same
holds for direct arithmetic on a shared subexpression.
Repro: `p9_more.jl`, a static chain where each knob reads the previous one twice. Registry visits at depth 6 / 12 / 18:
`knob_value` after a move 240 / 16,356 / 1,048,536; a cached namespace read 126 / 8,190 / 524,286 (correct: 0 to 1); one
`compile_runtime` 127 / 8,191 / 524,287. Program chain (`p3_dag.jl`): 49,149 tape ops at depth 14, evaluated every turn
(42 suffice). Values are correct. Shallow graphs do not notice.

### LEAD U1-4 [Minor, confidence high] src/knobs/turn_values.jl:397
Claim: the tape is not bitwise `knob_value` when static knobs of another type meet inside a dynamic expression, against section
4.2 ("bitwise the value `knob_value` would compute with the turn values replaced by their values"), and a wide knob is narrowed silently.
Mechanism: each static knob is converted to Float64 separately, while `knob_value` computes the static subexpression in the
knobs' own types first. `knob_control.md` does say dynamic expressions run in Float64, so the note's claim is what fails.
The `_knob_node` refusal (Knobs.jl:146) recommends a BigFloat knob precisely to avoid silent narrowing, and in a dynamic
expression that remedy narrows silently.
Repro: `p8_misc.jl` (3). Float32 knobs V=0.1, g=0.7: static `V*g` tracks 0.07000000029802322; `V*g*(1+z)` with a zero table z
tracks 0.06999999985098837 (relative -6.4e-9). A BigFloat 1/3 knob times TURN returns a Float64 with no message. `p2_tape.jl`:
Int knob 3037000500 squared is 9.22337203700025e18 on the tape, -9.223372036709301e18 (Int overflow) by `knob_value`.

### LEAD U1-5 [Minor, confidence high] src/knobs/turn_values.jl:139
Claim: a Bool knob used as an on/off factor works in a static expression and is refused in a dynamic one, by a message that
calls the knob a "turn source".
Mechanism: `_turn_scalar` serves both source outputs and static knob operands and refuses Bool for both.
Repro: `p5_knobs.jl`: `on*V` gives 2.0; `on*TURN` gives `turn source u1f.on needs finite real values, got true`. An infinite
static knob is likewise refused where its static twin `1/k` gives 0.0. `V*(1 + on*noise)` is the natural noise switch.

### LEAD U1-6 [Minor, confidence high] src/knobs/Knobs.jl:1196-1212
Claim: direct arithmetic does not always build "the same validated tree as `@knob_expr`" (D1).
Mechanism and Repro (`p1_language.jl`): (a) `pi*TURN`, `TURN*pi`, `ℯ^TURN` are refused directly and accepted by the macro; the
refusal suggests a knob of type `Irrational{:π}`. (b) Three or more terms: `a+b+c`, `a*b*c`, `min(a,b,c)` give a nested binary
tree directly and one n-ary node in the macro, so `==` is false (values identical). (c) Arity: `sum` of 33 terms works, the
33-term macro is refused (`+ takes 1:32`), although `knob_control.md` says they share the arity checks. (d) Literal-only
prefixes follow Julia's types directly and Float64 in the macro: `2^64*TURN` at turn 1 is 0.0 against 1.8446744073709552e19;
`10^20*TURN` 7.766279631452242e18 against 1e20; `0.1f0*0.7f0*TURN` 0.07000000029802322 against 0.06999999985098837.
The suite compares `==` for arity 1 and 2 only.

### LEAD U1-7 [Minor, confidence high] src/knobs/turn_values.jl:204
Claim: named outputs, `v.x` (D13), do not exist.
Mechanism: only `getindex` is defined. A NamedTuple nominal or return value is treated as one non-real scalar.
Repro: `p4_sources.jl`: `TurnValue(n->(x=1.,y=2.); name="xy", nominal=(0,0)).x` gives a FieldError listing `source`, `column`;
a NamedTuple nominal is refused; a NamedTuple return gives "returned 1 outputs, expected 2".

### LEAD U1-8 [Minor, confidence high] src/knobs/turn_values.jl:220
Claim: `delay` has no method for a knob reference that holds a source, and none for an expression; both give a raw MethodError.
Mechanism: `delay(v::TurnSource, k)` only, while `knob_control.md` recommends sharing a source as
`jitter = @knob rf.jitter = WhiteNoise(...)`, which returns a `KnobRef`.
Repro: `p9_more.jl`, last line: `delay(jitter, 1)` gives MethodError. Expected: the delayed source, or a directed refusal.

### LEAD U1-9 [Minor, confidence high] src/knobs/turn_values.jl:271 (consumer src/tasks/reference_program.jl:215)
Claim: an alias of a program knob is refused as a `reference_program` with "needs a program knob", though it is one everywhere else.
Mechanism: `_turn_program(::KnobRef)` looks one level deep, while `_has_turn_value` and the lowering follow references. The
`@knob` docstring says "`@knob a = b` makes `a` an alias of `b`".
Repro: `p5_knobs.jl`: `reference_program` on `u1f.E0` accepted; on `@knob u1f.alias = u1f.E0` refused.

### LEAD U1-10 [Minor, confidence high] src/tasks/turn_plan.jl:401 (label at 139; window check in src/tasks/turn_record.jl, `_prepare_turn_window!`, line 133)
Claim: when a source fails, the refusal lists every dynamic field of the line instead of those that read the source, and
unnamed elements carry no index.
Mechanism: `join((b.label for b in p.bindings), ", ")` and the same join over all columns, although each column knows its
`inputs`. The label is `kind name (fields)` with an empty name on a bare tuple. D6 asks for the field and the element; D14 labels
unnamed elements `#<index>`.
Repro: `p9_more.jl`: five correctors, only K3 reads the failing source: the message names K1, K2, K3, K4 and K5. Three unnamed
ones: `corrector  (hkick), corrector  (hkick), corrector  (hkick) refused turn 1`. A field failure names one label with no index.

### LEAD U1-11 [Minor, confidence high, outside the hypotheses] src/knobs/Knobs.jl:440 and 462 (with `_forget_knob!`, 1111)
Claim: after a knob is forgotten and redeclared, knobs that depend on it keep a stale cached value on later moves.
Mechanism: `_forget_knob!` deletes the entry with its reverse edges. A redeclaration builds an entry with empty `dependents`
though the dependent expression still names it, so `set_knob!` invalidates nothing. The comment at 410-418 argues only about the epoch.
Repro: `p9_more.jl`: a=1, b=2a, forget a, `@knob a = 5`, read b (10.0), `set_knob!(a, 6)`: `knob_value(b)` is 10.0, correct 12.0.
Reach: `_forget_knob!` is internal (MAD-X translation rollback, contracts, two validation scripts); `reset_knobs!` is not
affected. Older than the turn-value work.

### LEAD U1-12 [Minor, confidence med] src/knobs/turn_generators.jl:54 (seam, outside the region)
Claim: a rank-3 array or a tuple of numbers given with a nominal becomes an in-order generator, not a table or a refusal.
Mechanism: the table method takes `AbstractVecOrMat`; everything else iterable falls to the generator constructor.
Repro: `p4_sources.jl`: `TurnValue(zeros(2,2,2); name="r", nominal=0)` prints `TurnValue(generator, ...)`; so does `(1.0, 2.0)`.
The docs say only that a vector or matrix is always a table.

### LEAD U1-13 [Minor, confidence high] src/knobs/turn_values.jl:375
Claim: every `turn_value` call re-hashes the source's whole table, so reading a table turn by turn is quadratic.
Mechanism: each call builds a new row, and `_lower_turn!` calls `_check_turn_data`. A `SpectralNoise` is also re-synthesized on
each call (`_prepare_turn_source` with no cache; READ).
Repro: `p10_alloc.jl`: 100 reads of an 80 kB table hash 8,000,000 bytes. A task window hashes once and is not affected.

### LEAD U1-14 [Minor, confidence high] src/knobs/Knobs.jl:685
Claim: a non-Real knob whose right-hand side contains `$` or a library constructor name is refused with "can only be defined
through the @knob macro", although it was.
Mechanism: the plain-Julia thunk is dropped whenever `_knob_macro_data` found an interpolation. Before 9f9b60e4 the thunk was always built.
Repro: `p10_alloc.jl`: `@knob u1m.ex::Expr = :(a + $(3))` is refused. Rare.

### LEAD U1-15 [Minor, confidence high] src/knobs/Knobs.jl:283 against 1205
Claim: negating a literal node breaks the documented `knob_expression(string(e)) == e`.
Mechanism: the macro path folds `-(KnobConst)` into a constant; the operator method builds `KnobCall(:-, [5.0])`, which prints
"-5.0" and parses as a constant.
Repro: `p1_language.jl`: `-(@knob_expr(5.0))` round trip is false, value unchanged. The other 17 forms tried round-trip.

### LEAD U1-16 [Minor, confidence high] src/knobs/turn_values.jl:372
Claim: the plan does not deduplicate turn values by key, as D9 and section 4.2 say; it shares by object identity only.
Mechanism: `findfirst(t -> t === s, row.sources)`. `public_api.md` and the code comment say identity, so the note is stale.
Repro: `p5_knobs.jl`: two equal tables give two row sources. Values are unaffected.

### LEAD U1-17 [Minor, confidence med, READ] src/tasks/turn_plan.jl:39
Claim: a strong beam's `coupling` is physical, is refused as dynamic, and falls outside the metadata-derived coverage D3 asks for.
Mechanism: its `ParamMeta` type is `Any`, which `_turn_domain` maps to false, so a coverage tripwire cannot see it.
`GaussianStrongBeamSpec` refuses it by name with a remedy (covariance entries), but neither D3 nor `public_api.md` lists the exception.
Repro: `p6_boundary.jl` prints `coupling::Any` as fixed on `thin_strong_beam`.

### LEAD U1-18 [Minor, confidence high] src/knobs/Knobs.jl:753 and src/knobs/symbolic.jl:188
Claim: for a program knob, `set_knob!` and `knob_derivative` advise acting on inputs that do not exist.
Mechanism: both messages assume every expression-defined knob has independent inputs.
Repro: `p5_knobs.jl`: "set its independent inputs instead"; "differentiate with respect to its inputs ()".

## Clean, with the evidence

- **Tape against `knob_value` and against Base** (`p2_tape.jl`): 100,082 dynamic trees over all 26 operators at arities 1, 2, 3,
  4, 5, 7, 17 and 32, plus deep random trees; operands include signed zeros, denormals, 1e300, `floatmax`, Inf and NaN. Float64
  results equal bitwise to `knob_value` of the substituted tree and to an independent evaluation (NaN compared as NaN); BigFloat
  results equal to the independent evaluation; errors of the same type (11,886 cases). No mismatch. A swapped-operand control was
  seen. The suite's own whitelist test covers one operator at a time, one operand set, Float64 only.
- **Literal powers, unary minus, division, `atan(y,x)`, `log(b,x)`**: same tree and bitwise value in both syntaxes; literals
  Float64 cannot hold (2^53+1, 1//3, big 1/3, duals) refused by name.
- **Numeric conversion** (`Float64`, `Float32`, `Int`, `Bool`, `Real`, `float`, a `Float64[]` literal) refused with directions.
  `mod`, `div`, `floor`, `abs2`, `clamp`, `zero`, `iterate`, scalar broadcasting refuse loudly. `sum`, `prod`, `muladd` compose correctly.
- **Knob moves** (`p5_knobs.jl`): one task, contiguous windows, its knob a number, moved twice, then a program, an expression of
  TURN, a number, forgotten (refused), redeclared: px equals the hand sum to 1e-12 relative each time. No stale value through
  the public API. Cycle, unset, Float32 program, dual and whole multi-output knobs refused by name.
- **Tables, programs, functions** (`p4_sources.jl`): both ends of the range, `start_turn`, delay with nominal, a window that is
  one turn too long, negative and Bool turns, `typemax(Int)`, integer, rational, abstract, empty and non-finite tables, wrong
  nominal counts, a function changing length or type, returning NaN, `nothing` or a complex, or throwing. An input array mutated
  later has no effect; a mutated backing store is caught by its digest.
- **Evaluation count**: a two-output function read by four fields plus one delay is called once per turn per lag at buffer 0, 7
  and `:auto`, never at compile. Identity holds through `deepcopy` of a spec, line and lattice, a girder and `with_overrides` (4
  calls in 4 turns each).
- **Threads and world age** (`p7_threads.jl`): 9,000 lowerings beside 212,395 knob moves, no torn pair, no error; four concurrent
  tasks share one source correctly; knob, program and task in one function work.
- **Allocation**: 0 B per fill for every operator and each source type tried, and over 1,000 fills at turns 5000 to 5999.
- **Record and reports** (`p11_final.jl`): recorded `fields` equal the hand-evaluated expression bitwise; `knob_report(line)`
  and `knob_dependencies` list the right knobs and sources. The `knob_control.md` program-knob snippet runs as written.

## Unchecked, with the reason

- CUDA and MPI behavior, the reference chain and the digest vote in `turn_plan.jl` (other units' regions).
- The BigFloat working type inside the rounding reader: only the tape was swept, on source and literal operands.
- BigFloat trees with an intermediate beyond 2^5000 (1,068 skipped: MPFR trigonometry crashed the process there, my operands' fault).
- The Symbolics adapter on expressions with turn sources: READ only (it refuses the node type); Symbolics was not loaded.
- The field boundary was listed per kind (`p6_boundary.jl`) and compared by eye with D3, not exercised by building each kind.
- Generators, noise statistics and spectral synthesis beyond what the lowering calls.

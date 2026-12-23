# Adding or Changing an Element

Route here from the `AGENTS.md` task table. The metadata checklist itself
lives in the `@element_spec` docstring (`?@element_spec`, or
`src/knowledge/Knowledge.jl` at "Validation checklist"); this guide owns the
repository wiring around it and the design rules the checklist assumes.
Physics derivations belong in `../theory/`, design decisions in `../design/`.

## Two-layer design

Every element distinguishes a spec layer (physics meaning, metadata,
supported methods, contracts, analyses, examples) from a runtime layer
(compact data for efficient execution on a specific method and policy):

```text
ElementSpec{kind} -> TrackingMethod -> ExecutionPolicy -> compile_runtime -> Runtime object
```

Execution choices such as backend and parallelism belong to policies, not to
the spec. Numerical configuration intrinsic to a solver (strong-strong
longitudinal slicing, for example) belongs with that solver. Runtime
representations are implementation details and may change: do not assume the
current particle representation, backend, or kernel interface is permanent,
and record details likely to change in `../current_runtime.md`, not in the
docstrings of public objects.

## Steps

1. Put the element in `src/elements/` and add the file to the include list in
   `src/elements/Elements.jl`, in dependency order. (`src/Octopus.jl` includes
   subsystems; element files are included from `Elements.jl`.)
2. Use `ElementSpec{kind}` for the public spec and provide a friendly
   constructor such as `MyElementSpec(...)` that builds it. Register metadata
   with one `@element_spec begin ... end` block and follow the docstring's
   validation checklist. The query functions (`parameter_schema`,
   `example_spec`, `construction_help`, `physics_keywords`, `runtime_type`)
   derive from that one `ElementMeta`; do not scatter metadata across
   methods.
   - The canonical surface is the all-keyword form `MyElementSpec(; ...)`,
     and the kind's own builder behind it keeps its exclusivity, units,
     required parameters and inference (stage 1 of
     `../design/api_reference_and_task_interfaces.md`; no universal
     keyword-to-`Dict` constructor). A positional convenience
     `MyElementSpec(x; ...)` forwards to that builder as the keyword of
     `x`'s name and refuses the same keyword beside it
     (`_refuse_positional_duplicate`); an exclusivity of the keyword form
     holds on the positional route too; a typed form refuses an unequal
     `numeric_type` keyword (`_typed_spec_params`, `_stamp_numeric_type!`).
     The suite's "Element constructors: every friendly constructor's
     keyword, typed, positional and template spellings ..." testset derives
     the positional conveniences from the methods and pins their set by name,
     so a new one fails there until it is covered.
   - A second friendly constructor that builds an already-registered kind
     (`RBendSpec` builds `:sbend`) is not covered by the block. Call
     `register_friendly_alias!(T, :kind)` after it, or `element_help(T)`,
     `required_contracts(T)` and `supported_tracking_methods(T)` answer empty
     for a validated element.
   - Every physical field accepts a turn value, so the kind needs a typed
     turn realiser, `_turn_realiser(row, spec, base, reference_program,
     circumference)`. It returns a function that builds the element from the
     turn's numbers with the arithmetic of the numeric compile. Share that
     function between the two, as `rf_cavity.jl` does.
     The domain follows from the parameter types (`_turn_field_allowed`), and
     `element_help` prints it. The suite's "Turn realisers reproduce every
     registered physical field after task binding" fails on a kind without
     one and compares each field with a fresh compile. Read every stored
     spelling the numeric compile reads, static ones included. See D3 and D4
     of `../design/turn_values.md`.
3. Attach contracts through the block's `contracts = [...]` field only when a
   runnable `validate(...)` path exists; use an empty list otherwise.
   Declare `TwissDispersionAnalysis` on a kind that tracks with
   `Symplectic6DMap` and not `NonSymplectic6DMap` (`:line` is the one union;
   the suite's set tripwires derive the required set from the tracking
   methods); keep not-yet-implemented analyses behind
   `PlaceholderAnalysis`. Do not claim
   contracts, analyses, policies, or keywords before the implementation
   exists.
4. Decide which tracking methods the element supports; users and agents
   discover this through `supported_tracking_methods`. If the kind lists
   `Symplectic6DMap`, add a case to `_symplecticity_contract_cases()` in
   `src/contracts/Contracts.jl`: the suite asserts that no kind declares the
   contract without a case.
5. Define compact runtime data only when execution requires it, and connect
   specs to it through `runtime_type` and `compile_runtime`.
6. Keep element-specific tracking implementations beside the element. The
   current convention is
   `track_particle(TrackingMethod, runtime_element, coords...)`. Every branch
   reachable from a CUDA kernel must compile as device IR, throws included, so
   their messages stay static.
   - Numeric type, ONE rule for every kind (owner decision 2026-10-16): the
     compile constructor builds the runtime in `numeric_type(spec)`. The
     untyped friendly constructor stores its inputs as given, so that is the
     promotion of the stored parameters over a `Float64` floor -- a `Float32`
     input gives a `Float64` element, a dual or complex input widens it,
     nothing narrows. Every kind has a typed form: `abstract type MySpec{T}`,
     the untyped method `MySpec(; numeric_type=nothing, kwargs...)` routing
     `numeric_type=T` to `(::Type{MySpec{T}})(; kwargs...)`, which stores
     `_typed_spec_params(T; kwargs...)` (the floating-point inputs as `T` and
     `numeric_type = T`; the `@element_spec` docstring shows the pair); the
     untyped form stores no type -- one that builds through its typed form
     drops the stored type again (`_floor_form`), so a dual or BigFloat placed
     later by a knob or a placement override still widens the element. Splice
     `_PLACEMENT_PARAMS...` into the schema (or `numeric_type=
     _PLACEMENT_PARAMS.numeric_type`) and mention `numeric_type` in the
     `construction_help`; `validate_element_metadata` checks both. A kind
     with more to say about a placement key than the table's sentence
     declares it as `_placement_param(:key; meaning="...")`, never as its
     own `ParamMeta`: the validator holds every kind's placement entries to
     the table's unit, default and `alternatives` (13 kinds had copied them
     by hand and the copies had drifted; 2026-10-18 audit, F-171). It also
     compares EVERY declared `ParamMeta.default` -- the example's or not --
     with the map omitting the parameter compiles to, requires a discrete
     default to lie within its `alternatives`, and refuses empty
     descriptions, keywords, meanings and construction help. Every
     `ParamMeta` declares its value class, `type=` (R8d, batch B,
     2026-11-26; the vocabulary is in `?ParamMeta`): the validator refuses
     an undeclared parameter and holds the default, the alternatives and the
     example's stored value to the declaration, the snapshot codec coerces by
     it (a tuple class prints as a plain array, a `Symbol` class as a bare
     string, a value outside the class is refused by name on both sides), and
     `element_help` prints it; `Any` is for a deliberately polymorphic
     parameter only, since it keeps the codec's marker forms. The runtime
     struct carries `T<:Number` as its ONE numeric type parameter: that is
     what `_required_beam_eltype` (`src/track/Track.jl`) derives, so a task
     refuses a beam of another element type by name, with the remedy naming
     the kind's typed form from the registry (`_typed_form_names`); a kind
     whose typed form the keyword spelling would hide owns a
     `_beam_eltype_remedy` method (the crab cavity's `{N,T}`). The suite's
     "One precision rule" testset pins the derived set against the registry
     both ways and runs every kind's `Float32` form on both backends; a new
     kind that departs from the pattern fails there by name
     (`../current_runtime.md` "Current Backends" carries the measurement).
   - Cross-backend rounding (the rounding policy, `../design/rounding_policy.md`,
     as the rounding simplification batch landed it, 2026-12-12;
     `../design/rounding_simplification.md`, sections 1 to 4): a new kind
     DECLARES NO CLASS. Its class point (`_example_measurement_point`, read
     off the registry) and, where its point is frozen, its registry example
     join the rounding reader's instance set `_rounding_instances(T)` by
     themselves, in Float64 and Float32, and the suite's two rounding files
     (`test/suite/rounding_float64.jl`, `rounding_float32.jl`) judge every
     instance with `_rounding_read` (`src/contracts/rounding_reader.jl`), the
     constants in `src/track/Track.jl`: the CPU arm twice, bitwise (the
     determinism claim); G, CPU against CUDA within `_ROUNDING_G` x
     max(envT, 1) = 32 x max(envT, 1) ulps of each coordinate's scale, envT
     from eight perturbed CPU runs; X, each arm within `_rounding_C_A(P)` x
     max(envX, 1) of the instance's 256-bit result (C_A(P) = max(64,
     16 sqrt(P)) for P element specs times turns; envX the same eight
     members tracked in 256 bits; beyond `_ROUNDING_X_C` = 1024 a coordinate
     is category C, named and judged by its observables); and the untouched
     check, a coordinate the exact map returns bitwise must come back
     bitwise from each arm. Distances are in ulps of the element-boundary
     scale (the largest |c| of the reference at the input and every element
     exit up to the turn read). So the kernel needs a 256-bit route: its
     runtime struct generic in `T`, the instance built through
     `_cross_backend_in_precision(spec, BigFloat)` (every parameter rounded
     through the instance's precision, then widened exactly) and run in
     `BigFloat` on the CPU by `_cross_backend_exact_reference` inside
     `_with_exact_reference(T)`. A kind that cannot have one declares why:
     a `_no_exact_route` method on its spec type or runtime op returning the
     reason (none does today); the suite's route tripwire runs both ways (a
     build failing with no declared reason is red, a declared reason whose
     instance builds and tracks is red too).
     A `_declared_class(op)` method beside the kernel is for a B only: a
     cancellation X reads red (a formula losing digits on a well-conditioned
     problem) that is not rewritten yet. It returns a `DeclaredClass(regime,
     coordinates, cpu_cuda_bound, exact_bound, turns, todo_rows, why)`
     (`src/track/Track.jl` states the rule): on the coordinates it bounds, an
     exact bound and a CPU-against-CUDA bound per precision (`nothing` where X,
     resp. G, judges), each the measured worst at every turn count up to
     `turns` times four rounded up to a power of two, its guard reading the
     kernel's own quantity; `todo_rows` the titles of the OPEN `docs/todo.md`
     rows that carry the rewrite (a declaration cannot outlive its row). Its
     tripwires (the suite's rounding files): every `DeclaredClass("...")`
     regime literal under `src/` has a witness entry in
     `ROUNDING_DECLARATION_WITNESSES` (`test/suite/common.jl`), an inside
     instance of the set per precision that still reads beyond
     C_A(P) max(envX, 1) (a declaration no longer needed is red) and an
     outside instance the declaration does not cover; its rows are open. A
     line holding a declared member is not judged by X there, and not by G
     where the member bounds CPU against CUDA; both are named. Where a new
     kind's parameters reach a regime its class point does not (a branch, a
     parameter range within a factor 2 of a declared bound), add the instance
     to `_rounding_instances` (the note's section 2, the row rule).
7. Confirm `element_help(MyElementSpec)` and `element_help(:my_element)` give a
   useful summary, and run `validate_element_metadata()`.
8. Add a testset to the suite (`test/suite/`; element testsets sit in
   `legacy.jl` near "Thin elements, markers and RBEND" until an elements file
   is peeled off, `../design/testing_lanes.md` section 5). If the element adds
   differentiable parameters, raise the `metrics[:checked] >=` ratchet in the
   "Element parameter effectiveness" testset; it never fails on its own when
   parameters are added.
9. Regenerate `docs/registry_snapshot.md` with `write_registry_snapshot()`,
   and add or update examples, docs, and contracts if public behavior changes
   (`examples_and_validation.md`, `documentation.md`).

## Finish

`validate_element_metadata()`, both `element_help` forms, the registry
snapshot, a `TrackingTask` smoke run, and the full gate
(`development_workflow.md`). Element kernels, `compile_runtime`, and
coordinate conversions are a full-gate class: the physics contracts and the
backend-consistency checks are skipped by the fast lane.

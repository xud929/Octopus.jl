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
   - Cross-backend rounding class (fix I, 2026-10-17): declare
     `_cross_backend_rounding(::MyElement)` beside the struct, built with
     `_rounding_class(untouched=..., bitwise=..., ulp=..., ulp_bound=...,
     ulp_bound_float32=..., turns=..., regime=..., why=...)` (`CrossBackendRounding` in
     `src/track/Track.jl` states the rule). `turns` and `regime` are required:
     the measurement point, the number of turns and the instance conditions
     (a string literal, or a ternary of literals) the bound was measured at
     (plan step 6). A coordinate the kernel never writes is `:untouched`; one written
     by single IEEE operations or by arithmetic exact under any FMA fusion is
     `:bitwise`; anything else -- a fused `a b + c`, a transcendental -- is
     `:ulp`, with a bound in ulps of the coordinate's scale over the beam (the
     measurement at the stated point times four, rounded up to a power of
     two, at least 4) and a `why` naming the operations. Read the instance
     when the arithmetic depends on it (a drift against a quadrupole, zero
     coefficients, a damping-only radiation element), and give every regime
     the method can answer a measured instance: the registry example or a row
     of `_cross_backend_regime_instances()` (src/contracts/Contracts.jl); the
     suite reads every `regime` from the source and fails on one no row
     reaches. A regime that states a range ("up to") is guarded on the
     parameter the kernel itself uses against a `_ROUNDING_EDGE_*` constant
     beside the method, with table rows at the edge and just beyond it
     (tagged `edge = (name, :inside)` and `(name, :outside)`), and beyond the
     last measured range the method returns the class with `measured=false`,
     which every reader reports NOT JUDGED (plan step 6, unit FX1); only a
     row tagged `(name, :outside)` may be unmeasured
     (`_cross_backend_may_be_unmeasured`). The measurement point's beam is
     the first n particles of `_contract_default_initial_rep` for every n in
     `_cross_backend_measured_particles()` (the counts the default readers
     judge at, up to the point's 10000, `_CROSS_BACKEND_POINT_PARTICLES`;
     the bound is the worst over every count and turn), and the bound is that
     measurement times four rounded up to a power of two, which the class
     testset checks per regime. The point also fixes the RNG state (the
     element contract's default seed and method, `_cross_backend_point_rng()`)
     and the precision (plan step 7): every row is measured in Float64 and in
     Float32 (`_cross_backend_regime_instances(Float32)`, the element built in
     Float32 by `_cross_backend_in_precision`), and the declaration states a
     bound for each, `ulp_bound` and `ulp_bound_float32`, each its own
     precision's measurement times four (a declaration without a Float32 bound
     is NOT JUDGED for a Float32 beam, and the suite fails a measured row
     without one). There is no default: a
     type without a method fails the suite's "Cross-backend rounding classes"
     testset by name; that testset also tracks the registry example and every
     table row on both backends for its class's turns and fails a declaration
     the measurement contradicts, and
     `validation/tracking_backend_consistency.jl` checks its own instance the
     same way. Where the two disagree, the measurement wins and the
     declaration changes.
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

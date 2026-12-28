# Element constructors: stage 1 of the API migration
# (docs/design/api_reference_and_task_interfaces.md, "Stage 1 Normalize element
# constructors"). The canonical surface of every friendly spec is
# `F(; all physics keywords...)`; a positional convenience `F(x; ...)` means
# `F(; <name of x> = x, ...)`, a typed form `F{T}(...)` means
# `F(...; numeric_type = T)`, the crab cavity's `{N}` means `N = N`, and each
# reaches the kind's own builder. A second spelling of one value beside the
# first (a same-name keyword beside the positional argument, an unequal
# `numeric_type` beside `T`, an unequal `N` beside `{N}`, `harmon` beside the
# RF cavity's positional frequency) is refused by name. The crab cavity infers
# its harmonic count from the nonempty harmonic collections it is given and
# materializes it; the flexible form `ElementSpec{:thin_crab_cavity}` never
# infers and is held to its schema at compile. Every helper carries the `_ec_`
# prefix.

# Two stored parameter values are the same value of the same type: numbers by
# `===` (a Float32 where a Float64 was is a difference), tuples and arrays entry
# by entry, nested specs by kind and parameters, anything else (rule objects,
# tracking methods, types) by identity or `isequal`.
function _ec_same(a, b)
    a isa Number && b isa Number && return a === b
    a isa Tuple && b isa Tuple && return length(a) == length(b) && all(map(_ec_same, a, b))
    a isa AbstractArray && b isa AbstractArray &&
        return typeof(a) === typeof(b) && size(a) == size(b) && all(map(_ec_same, a, b))
    a isa ElementSpec && b isa ElementSpec &&
        return Octopus.kind(a) === Octopus.kind(b) && _ec_same_params(Octopus.params(a), Octopus.params(b))
    return a === b || isequal(a, b)
end
_ec_same_params(p::AbstractDict, q::AbstractDict) =
    keys(p) == keys(q) && all(k -> _ec_same(p[k], q[k]), keys(p))

# The stored parameters without the `name` label, for a derivation compared with
# its template.
_ec_unnamed(spec) = delete!(copy(Octopus.params(spec)), :name)

# A construction's outcome: the value, or the exception it threw, so a red run
# reports every part's own reason instead of stopping at the first.
function _ec_attempt(f)
    try
        return f()
    catch err
        return err
    end
end

# The refusal text of a construction: the ArgumentError as `showerror` prints it,
# "ACCEPTED" when it constructs, the type and message of any other exception.
function _ec_refusal(f)
    try
        f()
        return "ACCEPTED"
    catch err
        err isa ArgumentError && return sprint(showerror, err)
        return "NOT AN ArgumentError: " * sprint(showerror, err)
    end
end

# A refusal by name: "" when `m` is an ArgumentError whose message holds every
# needle, otherwise the refusal text itself, so a failing
# `@test _ec_misses(m, ...) == ""` prints what the construction did.
_ec_misses(m::AbstractString, needles::AbstractString...) =
    startswith(m, "ArgumentError") && all(n -> occursin(n, m), needles) ? "" : m

# The positional conveniences of a kind's friendly constructor, DERIVED from its
# methods: every method of the untyped and the typed forms (the crab cavity's
# `{N}` and `{N,T}`) with one positional argument whose name is a declared
# parameter of the kind. An analysis-object argument (`CanonicalDispersion`,
# `EdwardsTengTwiss`, `LinearOptics`) and the class form's template are not
# parameters, so they are not positional conveniences of one.
function _ec_positional_forms(meta)
    F = meta.friendly_constructor
    stored = Octopus.params(meta.example)
    forms = meta.kind === :thin_crab_cavity ? Any[F, F{stored[:N]}, F{stored[:N],Float32}] : Any[F, F{Float32}]
    out = Tuple{Any,Symbol}[]
    for G in forms, m in methods(G)
        parentmodule(m) === Octopus || continue
        argnames = Base.method_argnames(m)
        length(argnames) == 2 && argnames[2] in keys(meta.parameters) && push!(out, (G, argnames[2]))
    end
    return unique!(out)
end

# The object conveniences of a kind's friendly constructor, DERIVED from its
# methods the same way: every method of the untyped and the typed forms with a
# positional argument that is neither a declared parameter's name nor an element
# spec (the class form's template) -- an analysis object the convenience takes
# parameters from (stage-1 review lead S1-1). Returns (form, argument types).
function _ec_object_forms(meta)
    F = meta.friendly_constructor
    stored = Octopus.params(meta.example)
    forms = meta.kind === :thin_crab_cavity ? Any[F, F{stored[:N]}, F{stored[:N],Float32}] : Any[F, F{Float32}]
    out = Tuple{Any,Tuple}[]
    for G in forms, m in methods(G)
        parentmodule(m) === Octopus || continue
        argnames = Base.method_argnames(m)[2:end]
        # Each argument type as its wrapper (`CanonicalDispersion`, not the
        # signature's `CanonicalDispersion{T}`, whose unbounded `T` fails `<:`
        # against the bounded type); a `Union` stays as written.
        argtypes = Tuple((u = Base.unwrap_unionall(t); u isa DataType ? u.name.wrapper : t)
                         for t in Base.unwrap_unionall(m.sig).parameters[2:end])
        any(i -> !(argnames[i] in keys(meta.parameters)) && !(argtypes[i] <: Octopus.AbstractElementSpec),
            eachindex(argnames)) && push!(out, (G, argtypes))
    end
    return unique!(out)
end

# Two different instances of each analysis object an object convenience takes
# (`nothing` for a type with none: testset A then fails by name until one is
# added here), and the keywords a convenience needs beside its objects, held
# equal across both builds (a transfer between two points without phases needs
# its advance).
function _ec_object_fixtures(T)
    T <: CanonicalDispersion && return (CanonicalDispersion(; zeta=(0.1, 0.2, 0.3, 0.4), eta=(0.5, 0.6, 0.7, 0.8)),
                                        CanonicalDispersion(; zeta=(0.15, 0.25, 0.35, 0.45), eta=(0.55, 0.65, 0.75, 0.85)))
    T <: EdwardsTengTwiss && return (EdwardsTengTwiss(; beta=(1.0, 2.0, 3.0), R=(0.1, 0.2, 0.3, 0.4), form=1),
                                     EdwardsTengTwiss(; beta=(1.5, 2.5, 3.5), R=(0.15, 0.25, 0.35, 0.45), form=2))
    T <: LinearOptics && return (LinearOptics(; beta=(1.0, 2.0, 3.0), alpha=(0.1, -0.2, 0.0)),
                                 LinearOptics(; beta=(1.5, 2.5, 3.5), alpha=(-0.1, 0.2, 0.0)))
    return nothing
end
_ec_object_keywords(kind::Symbol) = kind === :linear6d ? (; dmu=(0.1, 0.2, 0.3)) : (;)

# One call of the compiled element on a fixed six-dimensional point.
_ec_point(spec) = compile_runtime(spec)(1.0e-3, -2.0e-4, 5.0e-4, 1.0e-4, 2.0e-3, 3.0e-4)

# Sixteen particles tracked one turn through `spec` alone on the CPU; the six
# coordinate arrays after the turn.
function _ec_track16(spec)
    spread(a, b) = collect(range(a, b; length=16))
    rep = Phase6DRep(spread(-1.0e-3, 1.0e-3), spread(2.0e-4, -2.0e-4), spread(-5.0e-4, 5.0e-4),
                     spread(1.0e-4, -1.0e-4), spread(-2.0e-3, 2.0e-3), spread(3.0e-4, -3.0e-4))
    execute!(TrackingTask((spec,); policy=CPUThreadsExecutionPolicy()), rep; turns=1)
    return map(copy, coordinate_arrays(rep))
end

# The process's stream-id registry as a value: the automatic counter and every
# explicit claim with its classes. A claim's `auto` is `nothing`, the class of
# the automatic assignment that preceded it, or `missing` once that assignment
# lies more than `_RNG_ID_CLASS_WINDOW` ids behind the counter (the documented
# domain of `_RngIdClaim.auto`, src/math/counter_rng.jl). A long suite process
# holds such a claim, and `==` over this value is then `missing`, not a Bool:
# the fast lane of API migration stages 1+2 errored ten times at the two pins
# that compare it, which passed extracted (record:
# docs/history/api_migration_stages1_2_2026_12_02.md). The pins use `isequal`,
# which equates `missing` with itself and still tells a changed claim apart.
_ec_rng_registry() = (Octopus._GLOBAL_RNG_ID_COUNTER[],
                      Dict(id => (c.auto, copy(c.classes)) for (id, c) in Octopus._RNG_ID_REGISTRY.explicit))

@testset "Element constructors: every friendly constructor's keyword, typed, positional and template spellings reach one normalization, derived from the registry" begin
    # G4, G5, G6 of the stage-1 plan (scope R1, owner-approved 2026-12-01). RED on
    # 005a7d9: the crab cavity's typed keyword spelling had no method; a typed form
    # given an unequal `numeric_type` kept its parameter on 33 kinds and took the
    # keyword on the thin RF cavity, silently both ways; every positional convenience
    # let a keyword of the same name win silently; `ThinRFCavitySpec(f; harmon = h)`
    # stored both and compiled.
    counter0 = Octopus._GLOBAL_RNG_ID_COUNTER[]
    # Every kind but the line and the stored kernels (`ElementMeta.stored_kernel_of`, whose builder is internal:
    # `:thin_strong_beam` since the API cleanup) has a public constructor type; derived, never listed.
    kernels = count(m -> m.stored_kernel_of !== nothing, values(Octopus.ELEMENT_META_BY_KIND))
    kinds = sort!([k for (k, m) in Octopus.ELEMENT_META_BY_KIND if k !== :line && m.stored_kernel_of === nothing])
    @test all(k -> Octopus.ELEMENT_META_BY_KIND[k].friendly_constructor isa Type, kinds)
    @test kernels >= 1 && length(kinds) == length(Octopus.ELEMENT_META_BY_KIND) - 1 - kernels && length(kinds) >= 33
    # The comparator separates a moved value and a moved type (anti-vacuity).
    q = Octopus.params(QuadrupoleSpec(; L=1.0, k1=0.1))
    @test _ec_same_params(q, Octopus.params(QuadrupoleSpec(; L=1.0, k1=0.1)))
    @test !_ec_same_params(q, Octopus.params(QuadrupoleSpec(; L=1.0, k1=0.1f0)))
    @test !_ec_same_params(q, Octopus.params(QuadrupoleSpec(; L=1.0 + eps(), k1=0.1)))
    positional = Tuple{Symbol,Any,Symbol}[]
    checked = Symbol[]
    let
        for k in kinds
            meta = Octopus.ELEMENT_META_BY_KIND[k]
            F = meta.friendly_constructor
            ex = meta.example
            p = Dict{Symbol,Any}(kk => v for (kk, v) in Octopus.params(ex) if kk !== :numeric_type)
            typed = k === :thin_crab_cavity ? F{p[:N],Float32} : F{Float32}
            @testset let kind = k
                # The canonical keyword form stores the example's parameters.
                @test _ec_same_params(Octopus.params(F(; p...)), Octopus.params(ex))
                # The typed spelling and the keyword `numeric_type` store one thing ...
                by_keyword = F(; p..., numeric_type=Float32)
                by_type = _ec_attempt(() -> typed(; p...))
                @test by_type isa ElementSpec
                by_type isa ElementSpec && @test _ec_same_params(Octopus.params(by_type), Octopus.params(by_keyword))
                # ... a typed spec's stored parameters, its `numeric_type` included,
                # splat back into its typed form ...
                again = _ec_attempt(() -> typed(; Octopus.params(by_keyword)...))
                @test again isa ElementSpec
                again isa ElementSpec && @test _ec_same_params(Octopus.params(again), Octopus.params(by_keyword))
                # ... and an unequal `numeric_type` beside the type parameter is refused by name (G6).
                @test _ec_misses(_ec_refusal(() -> typed(; p..., numeric_type=Float64)), "numeric_type = Float64", "Float32") == ""
                # The class form of the typed spec keeps its type.
                derived = F(by_keyword; name="ec_typed_derived")
                # (it also stores its label, the template's name where the template has one: plan step 9 part (c))
                tname = get(Octopus.params(by_keyword), :name, "")
                @test get(Octopus.params(derived), :template, nothing) == (isempty(tname) ? nothing : tname)
                @test _ec_same_params(delete!(_ec_unnamed(derived), :template), _ec_unnamed(by_keyword)) &&
                      numeric_type(derived) === Float32
                for (G, a) in _ec_positional_forms(meta)
                    push!(positional, (k, G, a))
                    rest = Dict{Symbol,Any}(kk => v for (kk, v) in p if kk !== a)
                    @testset let form = string(G), argument = a
                        keyword_spelling = _ec_attempt(() -> G(; p...))
                        positional_spelling = _ec_attempt(() -> G(p[a]; rest...))
                        @test keyword_spelling isa ElementSpec
                        @test positional_spelling isa ElementSpec
                        keyword_spelling isa ElementSpec && positional_spelling isa ElementSpec &&
                            @test _ec_same_params(Octopus.params(positional_spelling), Octopus.params(keyword_spelling))
                        # G4: the same value positionally and by keyword is refused by name.
                        @test _ec_misses(_ec_refusal(() -> G(p[a]; p...)), string(a), "positionally and as a keyword") == ""
                        # G6 on the typed positional form too (the stage-1 review's Q4
                        # spelling, sound but unexecuted until this line).
                        G === typed && @test _ec_misses(_ec_refusal(() -> G(p[a]; rest..., numeric_type=Float64)),
                                                        "numeric_type = Float64", "Float32") == ""
                    end
                end
            end
            push!(checked, k)
        end
    end
    @test length(checked) == length(kinds)
    # The positional conveniences, derived above, pinned by name: a new one fails
    # here until this testset covers it (the untyped and the typed form of four
    # kinds; the untyped, `{N}` and `{N,T}` forms of the crab cavity).
    @test sort!(unique!([(k, a) for (k, _, a) in positional])) ==
          [(:lorentz_boost, :angle), (:rev_lorentz_boost, :angle), (:thin_accelerating_cavity, :frequency),
           (:thin_crab_cavity, :frequency), (:thin_rf_cavity, :frequency)]
    @test length(positional) == 11
    # G5: the RF cavity's positional frequency beside `harmon` is refused with the
    # keyword form's own sentence, on the untyped and the typed form.
    rf = Octopus.params(Octopus.ELEMENT_META_BY_KIND[:thin_rf_cavity].example)
    rf_rest = Dict{Symbol,Any}(kk => v for (kk, v) in rf if kk !== :frequency)
    @test _ec_misses(_ec_refusal(() -> ThinRFCavitySpec(; frequency=rf[:frequency], harmon=100, rf_rest...)), "harmon", "not both") == ""
    for G in (ThinRFCavitySpec, ThinRFCavitySpec{Float32})
        @testset let form = string(G)
            @test _ec_misses(_ec_refusal(() -> G(rf[:frequency]; harmon=100, rf_rest...)), "harmon", "not both") == ""
        end
    end
    # G6 on every registered friendly alias (`register_friendly_alias!`), derived
    # and pinned so a new alias fails here until covered: today `RBendSpec` of the
    # sector bend, the stage-1 review's Q3 spelling.
    aliases = sort!([nameof(T) for (T, m) in Octopus.ELEMENT_META_BY_FRIENDLY_TYPE if T !== m.friendly_constructor])
    @test aliases == [:RBendSpec]
    @test _ec_misses(_ec_refusal(() -> RBendSpec{Float32}(; L=1.0, angle=0.1, numeric_type=Float64)),
                     "numeric_type = Float64", "Float32") == ""
    @test numeric_type(RBendSpec{Float32}(; L=1.0, angle=0.1, numeric_type=Float32)) === Float32
    # The object conveniences (stage-1 review lead S1-1), derived like the
    # positional ones. Each takes some parameters from its object(s): found by
    # building from two different objects (the stored values that differ), and
    # each is refused by name beside the object, given the other object's value
    # or the object's own (one value, one spelling, as G4 rules for positional
    # values); a keyword the object does not determine passes. RED on 9016ea1
    # (the review's Q1a-Q1d): the six single-object methods let the keyword
    # replace the object's value silently; Linear6DSpec(o1, o2) refused already.
    objects = Tuple{Symbol,Tuple,Vector{Symbol}}[]
    for k in kinds
        meta = Octopus.ELEMENT_META_BY_KIND[k]
        for (G, argtypes) in _ec_object_forms(meta)
            fixtures = map(_ec_object_fixtures, argtypes)
            @testset let form = string(G), arguments = argtypes
                @test all(!isnothing, fixtures)
                if all(!isnothing, fixtures)
                    # Two builds: the objects in order, then swapped within each fixture pair.
                    objs_a = ntuple(i -> fixtures[i][isodd(i) ? 1 : 2], length(fixtures))
                    objs_b = ntuple(i -> fixtures[i][isodd(i) ? 2 : 1], length(fixtures))
                    extra = _ec_object_keywords(k)
                    base_a = Octopus.params(G(objs_a...; extra...))
                    base_b = Octopus.params(G(objs_b...; extra...))
                    determined = sort!([kk for kk in keys(base_a) if !isequal(base_a[kk], get(base_b, kk, missing))]; by=string)
                    @test !isempty(determined)
                    for key in determined, value in (base_b[key], base_a[key])
                        given = NamedTuple{(key,)}((value,))
                        @test _ec_misses(_ec_refusal(() -> G(objs_a...; extra..., given...)), string(key), "beside") == ""
                    end
                    @test _ec_attempt(() -> G(objs_a...; extra..., tracking_method=Symplectic6DMap())) isa ElementSpec
                    push!(objects, (k, Tuple(Base.unwrap_unionall(T).name.name for T in argtypes), determined))
                end
            end
        end
    end
    # The object conveniences, derived above, pinned by name with what each takes
    # from its objects (the untyped and the typed form of four kinds).
    @test length(objects) == 8
    @test sort!(unique!([(k, a, d) for (k, a, d) in objects])) ==
          [(:crab_dispersion, (:CanonicalDispersion,), [:zeta1, :zeta2, :zeta3, :zeta4]),
           (:linear6d, (:LinearOptics, :LinearOptics), [:alpha1, :alpha2, :beta1, :beta2]),
           (:momentum_dispersion, (:CanonicalDispersion,), [:eta1, :eta2, :eta3, :eta4]),
           (:xy_coupling, (:EdwardsTengTwiss,), [:mode, :r1, :r2, :r3, :r4])]
    # No spelling above drew a fresh stream id (the two stream-consuming kinds,
    # linear6d and lumped_radiation, rebuilt their stored ids: compared above).
    @test Octopus._GLOBAL_RNG_ID_COUNTER[] == counter0
end

@testset "Element constructors: the crab cavity infers N from every supplied harmonic collection, agrees with an explicit N and materializes it" begin
    # G1 of the stage-1 plan, the design's crab harmonics. RED on 005a7d9: the
    # canonical form without N threw UndefKeywordError, the untyped positional and
    # the keyword-frequency parametric spellings had no method, and a count type
    # parameter that is not an Int (`{Int32(2)}`) was stored as given and failed
    # at compile ("cannot convert a value to Union{} for assignment").
    f, s = 3.94e8, (2.0e-3, 1.0e-3)
    explicit = ThinCrabCavitySpec(; frequency=f, N=2, strengthX=s)
    @test Octopus.params(explicit)[:N] === 2
    spellings = [
        "canonical, N inferred" => () -> ThinCrabCavitySpec(; frequency=f, strengthX=s),
        "untyped positional" => () -> ThinCrabCavitySpec(f; strengthX=s),
        "{2}, keyword frequency" => () -> ThinCrabCavitySpec{2}(; frequency=f, strengthX=s),
        "{2}, positional" => () -> ThinCrabCavitySpec{2}(f; strengthX=s),
        "{2}, an equal N keyword" => () -> ThinCrabCavitySpec{2}(f; N=2, strengthX=s),
        "{Int32(2)}" => () -> ThinCrabCavitySpec{Int32(2)}(f; strengthX=s),
        "canonical, N = UInt8(2)" => () -> ThinCrabCavitySpec(; frequency=f, N=UInt8(2), strengthX=s),
        "canonical, N = big(2)" => () -> ThinCrabCavitySpec(; frequency=f, N=big(2), strengthX=s),
        "canonical, a vector" => () -> ThinCrabCavitySpec(; frequency=f, strengthX=collect(s)),
        "canonical, empty collections beside" => () -> ThinCrabCavitySpec(; frequency=f, strengthX=s, strengthY=(),
                                                                          phase=Float64[]),
    ]
    for (label, build) in spellings
        @testset let spelling = label
            x = _ec_attempt(build)
            @test x isa ElementSpec
            if x isa ElementSpec
                @test Octopus.params(x)[:N] === 2
                @test _ec_same_params(Octopus.params(x), Octopus.params(explicit))
                @test _ec_attempt(() -> _ec_point(x)) === _ec_point(explicit)
                @test isequal(_ec_attempt(() -> _ec_track16(x)), _ec_track16(explicit))
            end
        end
    end
    # Each collection alone determines the length, including deferred inputs.
    w = WhiteNoise(1.0e-3; rng_id=9120061)
    alone = [(:strengthX, (1.0e-3, 2.0e-3, 3.0e-3), 3), (:strengthY, [1.0e-3, 2.0e-3], 2),
             (:phase, 0.1:0.1:0.3, 3), (:phase, (w,0.0), 2)]
    for (key, value, n) in alone
        @testset let key = key
            x = _ec_attempt(() -> ThinCrabCavitySpec(; frequency=f, NamedTuple{(key,)}((value,))...))
            @test x isa ElementSpec
            if x isa ElementSpec
                @test Octopus.params(x)[:N] === n
                for other in (:strengthX, :strengthY, :phase)
                    other === key || @test Octopus.params(x)[other] === ntuple(_ -> 0.0, n)
                end
            end
        end
    end
    mixed = _ec_attempt(() -> ThinCrabCavitySpec(; frequency=f, strengthX=s, phase=(0.1,w)))
    @test mixed isa ElementSpec
    mixed isa ElementSpec && @test Octopus.params(mixed)[:N] === 2 && Octopus.params(mixed)[:phase][2] === w
    # An explicit N = 0 with nothing else is the identity cavity, exactly.
    coords = (1.0e-3, -2.0e-4, 5.0e-4, 1.0e-4, 2.0e-3, 3.0e-4)
    identity = ThinCrabCavitySpec(; frequency=f, N=0)
    @test Octopus.params(identity)[:N] === 0 && Octopus.params(identity)[:strengthX] === ()
    @test _ec_point(identity) === coords
    @test _ec_point(ThinCrabCavitySpec(; frequency=f, N=0, strengthX=(), phase=())) === coords
    # The class form derives from an inferred spec and replaces keys: the template's
    # N stays, so a collection of another length is refused; a new count is given
    # with N and every stored collection.
    inferred = _ec_attempt(() -> ThinCrabCavitySpec(; frequency=f, strengthX=s))
    derived = _ec_attempt(() -> ThinCrabCavitySpec(inferred; name="ec_derived"))
    @test derived isa ElementSpec
    derived isa ElementSpec && @test _ec_same_params(_ec_unnamed(derived), Octopus.params(explicit))
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec(explicit; name="ec_d3", strengthX=(1.0, 2.0, 3.0))),
                     "N = 2", "strengthX has 3") == ""
    three = (0.0, 0.0, 0.0)
    d3 = ThinCrabCavitySpec(explicit; name="ec_d3", N=3, strengthX=(1.0, 2.0, 3.0), strengthY=three, phase=three)
    @test Octopus.params(d3)[:N] === 3
    # The snapshot carries the materialized N: an inferred spec writes the same
    # text as the explicit one and reads back equal to it (the reader rebuilds the
    # stored parameters through the flexible form and never infers).
    mktempdir() do dir
        pa, pb = joinpath(dir, "inferred.toml"), joinpath(dir, "explicit.toml")
        lb = Lattice(BeamLine("EC_CRAB", explicit); eltype=Float64)
        write_machine(pb, lb)
        inferred isa ElementSpec && write_machine(pa, Lattice(BeamLine("EC_CRAB", inferred); eltype=Float64))
        @test isfile(pa)
        if isfile(pa)
            @test read(pa, String) == read(pb, String)
            @test read_lattice(pa) == lb
        end
    end
    # The machine-description block reaches the same normalization: a positional or
    # a keyword frequency, the count inferred, the block's type and name applied.
    sandbox = Module()
    Core.eval(sandbox, :(using Main.Octopus))
    typed64 = ThinCrabCavitySpec(; frequency=f, N=2, strengthX=s, numeric_type=Float64, name="X")
    for stmt in (:(X = thin_crab_cavity($f; strengthX=$s)), :(X = thin_crab_cavity(frequency=$f, strengthX=$s)))
        @testset let statement = string(stmt)
            x = _ec_attempt(() -> Core.eval(sandbox, Octopus._elements_rewrite_statement(stmt, :Float64)))
            @test x isa ElementSpec
            x isa ElementSpec && @test _ec_same_params(Octopus.params(x), Octopus.params(typed64))
        end
    end
end

@testset "Element constructors: invalid harmonic counts, disagreeing lengths and duplicate spellings are refused by name on every route" begin
    # G2, G3 and the crab cavity's G4 (approved R2: an integral float count is
    # refused). RED on 005a7d9: N = true built a one-harmonic cavity and N = false
    # the identity; N = 2.0 and N = 2 + 0im were accepted; N = 2.5 escaped as an
    # InexactError and N = -1 as ntuple's "tuple length should be >= 0"; the
    # parametric form stored any type parameter and failed only at compile or in
    # ntuple; `ThinCrabCavitySpec{2}(f; N = 3)` stored N = 3 beside two-entry
    # tuples; a keyword frequency beside the positional one won silently, unvalidated.
    f, s = 3.94e8, (2.0e-3, 1.0e-3)
    # Collections that disagree, named with their lengths.
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec(; frequency=f, strengthX=s, phase=(0.0, 0.1, 0.2))),
                     "strengthX has 2", "phase has 3") == ""
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec(; frequency=f, strengthY=[1.0e-3], phase=(0.,0.))),
                     "strengthY has 1", "phase has 2") == ""
    # An explicit count against the collections, by keyword and by type parameter.
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec(; frequency=f, N=3, strengthX=s)), "N = 3", "strengthX has 2") == ""
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec{1}(f; phase=(0.,0.))), "N = 1", "phase has 2") == ""
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec(; frequency=f, N=0, strengthX=s)), "N = 0", "strengthX has 2") == ""
    # The type parameter against an N keyword (G3).
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec{2}(f; N=3)), "N = 3", "N = 2") == ""
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec{2,Float32}(; frequency=f, N=3)), "N = 3", "N = 2") == ""
    # Nothing determines the count and N is omitted: a scalar frequency, empty
    # collections, a scalar strength, a numeric type alone.
    undetermined = [() -> ThinCrabCavitySpec(; frequency=f), () -> ThinCrabCavitySpec(f),
                    () -> ThinCrabCavitySpec(; frequency=f, strengthX=(), phase=Float64[]),
                    () -> ThinCrabCavitySpec(; frequency=f, strengthX=1.0e-3),
                    () -> ThinCrabCavitySpec(; frequency=f, numeric_type=Float32)]
    for (i, build) in enumerate(undetermined)
        @testset let case = i
            @test _ec_misses(_ec_refusal(build), "cannot be inferred", "N = 0") == ""
        end
    end
    # A scalar strength with an explicit N = 1 keeps its existing meaning.
    @test Octopus.params(ThinCrabCavitySpec(; frequency=f, N=1, strengthX=1.0e-3))[:strengthX] === (1.0e-3,)
    # The count's class, on the keyword and on the type parameter.
    for bad in (true, false, 2.0, 2.5, -1, big(2)^70, 2 + 0im, Float32, :two)
        @testset let N = bad
            @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec(; frequency=f, N=bad)), "harmonic count N", repr(bad)) == ""
        end
    end
    for bad in (true, 2.0, -1, Float32, :two)
        @testset let parameter = bad
            @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec{bad}(f)), "harmonic count N", repr(bad)) == ""
            @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec{bad,Float64}(f)), "harmonic count N", repr(bad)) == ""
        end
    end
    # The `{T}` reading of the first parameter names the two right spellings.
    @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec{Float32}(f; strengthX=s)), "{N,Float32}", "numeric_type = Float32") == ""
    # An exact integer of another type is the count, stored as an Int.
    for good in (Int32(2), UInt8(2), Int16(2))
        @testset let parameter = good
            @test Octopus.params(ThinCrabCavitySpec(; frequency=f, N=good, strengthX=s))[:N] === 2
            x = _ec_attempt(() -> ThinCrabCavitySpec{good}(f; strengthX=s))
            @test x isa ElementSpec && Octopus.params(x)[:N] === 2
            y = _ec_attempt(() -> ThinCrabCavitySpec{good,Float32}(f; strengthX=s))
            @test y isa ElementSpec && Octopus.params(y)[:N] === 2
            y isa ElementSpec && @test _ec_attempt(() -> compile_runtime(y)) isa Octopus.ThinCrabCavity{2,Symplectic6DMap,Float32}
        end
    end
    # Even an explicitly inactive retired keyword names its replacement.
    for key in (:phase_noise, :strength_noise)
        bare = NamedTuple{(key,)}((nothing,))
        routes = ["explicit N" => () -> ThinCrabCavitySpec(; frequency=f, N=2, bare...),
                  "N inferred" => () -> ThinCrabCavitySpec(; frequency=f, strengthX=s, bare...),
                  "nothing else" => () -> ThinCrabCavitySpec(; frequency=f, bare...),
                  "{2}" => () -> ThinCrabCavitySpec{2}(f; bare...),
                  "raw, at compile" => () -> compile_runtime(ElementSpec{:thin_crab_cavity}(; N=2, frequency=f, strengthX=s,
                                                                                         strengthY=(0.0, 0.0), phase=(0.0, 0.0), bare...))]
        for (label, build) in routes
            @testset let key = key, route = label
                @test _ec_misses(_ec_refusal(build), string(key), "lane=", "removed") == ""
            end
        end
    end
    # A frequency given positionally and by keyword, on every crab positional form;
    # the second spelling no longer bypasses the frequency check.
    for G in (ThinCrabCavitySpec, ThinCrabCavitySpec{1}, ThinCrabCavitySpec{1,Float32})
        @testset let form = string(G)
            @test _ec_misses(_ec_refusal(() -> G(4.0e8; frequency=5.0e8, strengthX=(1.0e-3,))), "frequency", "positionally and as a keyword") == ""
            @test _ec_misses(_ec_refusal(() -> G(4.0e8; frequency=-1.0, strengthX=(1.0e-3,))), "frequency", "positionally and as a keyword") == ""
        end
    end
    pink = PinkNoise(1.0e-3; rng_id=9120062)
    big33 = _ec_attempt(() -> ThinCrabCavitySpec(; frequency=f, phase=(pink, ntuple(_ -> 0., 32)...)))
    @test big33 isa ElementSpec
    if big33 isa ElementSpec
        @test Octopus.params(big33)[:N] === 33
        @test compile_runtime(big33) isa TurnModulated
    end
end

@testset "Element constructors: the crab cavity's new spellings keep the Float64 floor, typed narrowing, complex and dual propagation and knob resolution" begin
    # Section 4 of the stage-1 plan: the new spellings end in the existing `{N}`
    # and `{N,T}` bodies, so the one precision rule holds on them unchanged. The
    # pins of the existing spellings live in "Precision policy of the modulated
    # cavities ..." (turn_modulation.jl) and "One precision rule ..."
    # (elements_tracking.jl); these compare each new
    # spelling with the old one, value and type. RED on 005a7d9 only where a
    # spelling had no method.
    s = (1.0, 0.5)
    old = ThinCrabCavitySpec{2}(1.0f8; strengthX=s)            # the spelling the precision testset pins
    floor_spellings = ["canonical, N inferred" => () -> ThinCrabCavitySpec(; frequency=1.0f8, strengthX=s),
                       "untyped positional" => () -> ThinCrabCavitySpec(1.0f8; strengthX=s),
                       "{2}, keyword frequency" => () -> ThinCrabCavitySpec{2}(; frequency=1.0f8, strengthX=s)]
    for (label, build) in floor_spellings
        @testset let spelling = label
            x = _ec_attempt(build)
            @test x isa ElementSpec
            if x isa ElementSpec
                # A Float32 frequency beside Float64 strengths: the Float64 floor, no stored type.
                @test !haskey(Octopus.params(x), :numeric_type) && numeric_type(x) === Float64
                @test Octopus.params(x)[:frequency] === 1.0e8 && Octopus.params(x)[:strengthX] === s
                @test compile_runtime(x) isa Octopus.ThinCrabCavity{2,Symplectic6DMap,Float64}
                @test _ec_same_params(Octopus.params(x), Octopus.params(old))
            end
        end
    end
    # A complex strength widens the cavity on every new spelling.
    zc = 1.0 + 1.0e-8im
    for build in (() -> ThinCrabCavitySpec(; frequency=1.0e8, strengthX=(zc,)), () -> ThinCrabCavitySpec(1.0e8; strengthX=(zc,)),
                  () -> ThinCrabCavitySpec{1}(; frequency=1.0e8, strengthX=(zc,)))
        x = _ec_attempt(build)
        @test x isa ElementSpec
        x isa ElementSpec && @test compile_runtime(x) isa Octopus.ThinCrabCavity{1,Symplectic6DMap,ComplexF64}
    end
    # A dual strength propagates: the derivative of px leaving the cavity is the old
    # spelling's bitwise, and the closed form -sin(kcc z)/kcc (rtol 1e-12; the kernel
    # forms the same IEEE operations, so the tolerance only absorbs a reordering).
    fz, z = 3.94e8, 2.0e-3
    d = ForwardDiff.Dual(1.0e-3, 1.0)
    px_old = compile_runtime(ThinCrabCavitySpec{2}(fz; strengthX=(d, 5.0e-4)))(0.0, 0.0, 0.0, 0.0, z, 0.0)[2]
    kcc = 2.0 * Float64(pi) * fz / Float64(CLIGHT)
    @test isapprox(ForwardDiff.partials(px_old)[1], -sin(kcc * z) / kcc; rtol=1.0e-12)
    for build in (() -> ThinCrabCavitySpec(; frequency=fz, strengthX=(d, 5.0e-4)), () -> ThinCrabCavitySpec(fz; strengthX=(d, 5.0e-4)))
        x = _ec_attempt(build)
        @test x isa ElementSpec
        if x isa ElementSpec
            @test numeric_type(x) === typeof(d)
            @test compile_runtime(x) isa Octopus.ThinCrabCavity{2,Symplectic6DMap,typeof(d)}
            @test compile_runtime(x)(0.0, 0.0, 0.0, 0.0, z, 0.0)[2] === px_old
        end
    end
    # Deliberate typed narrowing: the typed keyword spelling and the keyword
    # numeric_type store Float32 values and compile the Float32 cavity, as the
    # positional typed spelling does.
    t_old = ThinCrabCavitySpec{2,Float32}(1.0e8; strengthX=s)
    for build in (() -> ThinCrabCavitySpec{2,Float32}(; frequency=1.0e8, strengthX=s),
                  () -> ThinCrabCavitySpec(; frequency=1.0e8, strengthX=s, numeric_type=Float32),
                  () -> ThinCrabCavitySpec(1.0e8; strengthX=s, numeric_type=Float32))
        x = _ec_attempt(build)
        @test x isa ElementSpec
        if x isa ElementSpec
            @test Octopus.params(x)[:strengthX] === (1.0f0, 0.5f0) && Octopus.params(x)[:numeric_type] === Float32
            @test _ec_same_params(Octopus.params(x), Octopus.params(t_old))
            @test compile_runtime(x) isa Octopus.ThinCrabCavity{2,Symplectic6DMap,Float32}
        end
    end
    # Knob expressions: a tuple holding an expression determines N by its length; a
    # scalar expression determines nothing; the trees resolve at compile to the
    # numbers' runtime, and the frequency check runs there on the resolved value.
    @knob ec_s1.f = 3.94e8
    @knob ec_s1.v = 2.0e-3
    try
        numbers = ThinCrabCavitySpec{2}(3.94e8; strengthX=(2.0e-3, 1.0e-3))
        trees = _ec_attempt(() -> ThinCrabCavitySpec(; frequency=@knob_expr(ec_s1.f), strengthX=(@knob_expr(ec_s1.v), 1.0e-3)))
        positional_trees = _ec_attempt(() -> ThinCrabCavitySpec(@knob_expr(ec_s1.f); strengthX=(@knob_expr(ec_s1.v), 1.0e-3)))
        @test trees isa ElementSpec
        @test positional_trees isa ElementSpec
        if trees isa ElementSpec && positional_trees isa ElementSpec
            @test Octopus.params(trees)[:N] === 2
            @test _ec_point(trees) === _ec_point(numbers)
            @test _ec_point(positional_trees) === _ec_point(numbers)
        end
        @test _ec_misses(_ec_refusal(() -> ThinCrabCavitySpec(; frequency=@knob_expr(ec_s1.f), strengthX=@knob_expr(ec_s1.v))),
                         "cannot be inferred") == ""
        set_knob!("ec_s1.f", 0.0)
        trees isa ElementSpec && @test _ec_misses(_ec_refusal(() -> _ec_point(trees)), "frequency must be finite and nonzero") == ""
    finally
        Octopus._forget_knob!("ec_s1.f")
        Octopus._forget_knob!("ec_s1.v")
    end
end

@testset "Element constructors: no construction route reassigns a stochastic stream id" begin
    # Every constructor keeps the selected source identities and stream ids.
    f, s = 3.94e8, (2.0e-3, 1.0e-3)
    w = WhiteNoise(1.0e-4; rng_id=9_120_003)
    pk = PinkNoise(2.0e-4; rng_id=9_120_001,lane=2)
    tt = TurnValue([0.1, 0.2, 0.3, 0.4, 0.5, 0.6]; name="ec_table")
    sp = SpectralNoise(1.0e-4, (1 / 64, 0.5), :flat; rng_id=9_120_002, lane=4, turns=64)
    rules = (phase=(w, pk), strengthX=(s[1]*(1+tt), s[2]*(1+sp)))
    before = _ec_rng_registry()
    sandbox = Module()
    Core.eval(sandbox, :(using Main.Octopus))
    routes = ["canonical, explicit N" => () -> ThinCrabCavitySpec(; frequency=f, N=2, rules...),
              "canonical, N inferred" => () -> ThinCrabCavitySpec(; frequency=f, rules...),
              "untyped positional" => () -> ThinCrabCavitySpec(f; rules...),
              "{2}, positional" => () -> ThinCrabCavitySpec{2}(f; rules...),
              "{2}, keyword frequency" => () -> ThinCrabCavitySpec{2}(; frequency=f, rules...),
              "{2,Float64}, positional" => () -> ThinCrabCavitySpec{2,Float64}(f; rules...),
              "{2,Float64}, keyword frequency" => () -> ThinCrabCavitySpec{2,Float64}(; frequency=f, rules...),
              "class form" => () -> ThinCrabCavitySpec(ThinCrabCavitySpec{2}(f; rules...); name="ec_e_derived"),
              "@elements" => () -> Core.eval(sandbox, Octopus._elements_rewrite_statement(
                  :(X = thin_crab_cavity($f; phase=$(rules.phase), strengthX=$(rules.strengthX))),
                  :Float64))]
    built = Any[]
    for (label, build) in routes
        @testset let route = label
            x = _ec_attempt(build)
            push!(built, x)
            @test x isa ElementSpec
            if x isa ElementSpec
                stored = Octopus.params(x)
                @test stored[:phase][1] === w && stored[:phase][2] === pk
                @test only(knob_dependencies(stored[:strengthX][1];turn_sources=true).sources) === tt
                @test only(knob_dependencies(stored[:strengthX][2];turn_sources=true).sources) === sp
            end
            @test isequal(_ec_rng_registry(), before)
        end
    end
    ids_of(x) = sort!([v.source.rng_id for key in (:phase,:strengthX) for expr in params(x)[key]
                       if expr isa Octopus.AbstractKnobExpression for v in knob_dependencies(expr;turn_sources=true).sources
                       if hasproperty(v.source,:rng_id)])
    ids = ids_of(built[1])
    @test ids == sort([w.source.rng_id,pk.source.rng_id,sp.source.rng_id])
    for (i, x) in enumerate(built)
        @testset let route = first(routes[i])
            x isa ElementSpec && @test ids_of(x) == ids
        end
    end
    # One draw sequence: every route's compiled cavity, realised at one turn and seed.
    realised = map(built) do x
        x isa ElementSpec || return nothing
        set_global_rng!(seed=0x5eed, method=:philox)
        t = TrackingTask((x,))
        Octopus._runtime_entries(t)
        plan = Octopus._turn_plan(t)
        Octopus._refresh_plan!(plan,nothing,5)
        cavity = only(plan.bindings).cell.value
        return (cavity.strengthX, cavity.strengthY, cavity.phase)
    end
    @test realised[1] !== nothing && realised[1][1] != s          # the strength rules acted (anti-vacuity)
    for (i, r) in enumerate(realised)
        @testset let route = first(routes[i])
            @test r !== nothing && r === realised[1]
        end
    end
    @test isequal(_ec_rng_registry(), before)
    # The snapshot route (a SpectralNoise holds its spectral shape function and is
    # refused by the writer, an existing rule, so this cavity carries the other
    # three): the reader rebuilds the written rules with the same ids, the inferred
    # and the explicit spelling write one text, and no fresh id is issued.
    mktempdir() do dir
        snap_rules = (phase=(w, pk), strengthX=(s[1]*(1+tt),s[2]))
        explicit = ThinCrabCavitySpec(; frequency=f, N=2, snap_rules...)
        inferred = _ec_attempt(() -> ThinCrabCavitySpec(; frequency=f, snap_rules...))
        pe, pi_ = joinpath(dir, "explicit.toml"), joinpath(dir, "inferred.toml")
        lattice = Lattice(BeamLine("EC_RULES", explicit); eltype=Float64)
        write_machine(pe, lattice)
        inferred isa ElementSpec && write_machine(pi_, Lattice(BeamLine("EC_RULES", inferred); eltype=Float64))
        @test isfile(pi_)
        isfile(pi_) && @test read(pi_, String) == read(pe, String)
        back = read_lattice(pe)
        @test back == lattice
        spec_back = getfield(first(Octopus.line_entries(getfield(back, :line))), :spec)
        @test ids_of(spec_back) == ids_of(explicit)
        @test Octopus._GLOBAL_RNG_ID_COUNTER[] == before[1]
    end
end

@testset "Element constructors: the raw crab spec is held to its schema at compile" begin
    # R3 (owner-approved, F-93's rule) and the raw half of the count rule. The
    # flexible form never infers: a raw spec without N is refused by name, through
    # the schema (`_declared_param`); an invalid count is refused by the friendly
    # forms' own predicate; an exact integer of another type is the count; an
    # omitted harmonic tuple takes its declared default () and the zero fill, as the
    # noise keys already did (the widened acceptance of the flexible form). RED on
    # 005a7d9: `KeyError: key :N not found`, unnamed errors for true, 2.0 and -1, a
    # failed compile for Int32(2) and UInt8(2), `KeyError` for an omitted tuple, and
    # the turn-rule walk and the spec's indexing reading `true` as one harmonic.
    f = 3.94e8
    full = (frequency=f, strengthX=(2.0e-3, 1.0e-3), strengthY=(0.0, 0.0), phase=(0.0, 0.0))
    friendly = ThinCrabCavitySpec(; N=2, full...)
    @test _ec_misses(_ec_refusal(() -> compile_runtime(ElementSpec{:thin_crab_cavity}(; full...))), "missing the parameter N") == ""
    @test _ec_misses(_ec_refusal(() -> compile_runtime(ElementSpec{:thin_crab_cavity}(; N=2, strengthX=(1.0e-3, 0.0)))),
                     "missing the parameter frequency") == ""
    for bad in (true, 2.0, -1, :two)
        @testset let N = bad
            raw = ElementSpec{:thin_crab_cavity}(; N=bad, full...)
            @test _ec_misses(_ec_refusal(() -> compile_runtime(raw)), "harmonic count N", repr(bad)) == ""
            @test _ec_misses(_ec_refusal(() -> Octopus._runtime_entries(TrackingTask((raw,)))), "harmonic count N") == ""
            @test _ec_misses(_ec_refusal(() -> raw[1, 1]), "harmonic count N") == ""
        end
    end
    for good in (Int32(2), UInt8(2))
        @testset let N = good
            raw = ElementSpec{:thin_crab_cavity}(; N=good, full...)
            @test _ec_attempt(() -> compile_runtime(raw)) isa Octopus.ThinCrabCavity{2,Symplectic6DMap,Float64}
            @test _ec_attempt(() -> _ec_point(raw)) === _ec_point(friendly)
        end
    end
    # A raw BigInt count is the count 2 too, and the one precision rule promotes
    # over every stored number, the count included, so the raw spec compiles a
    # BigFloat cavity (the friendly forms store the count as an Int and never reach
    # this; a Float64 beam is refused by name at task compile, the rule's loud end).
    raw_big = ElementSpec{:thin_crab_cavity}(; N=big(2), full...)
    @test _ec_attempt(() -> compile_runtime(raw_big)) isa Octopus.ThinCrabCavity{2,Symplectic6DMap,BigFloat}
    for omit in (:strengthX, :strengthY, :phase)
        @testset let omitted = omit
            kept = Dict{Symbol,Any}(k => v for (k, v) in pairs(full) if k !== omit)
            raw = ElementSpec{:thin_crab_cavity}(; N=2, kept...)
            @test _ec_attempt(() -> _ec_point(raw)) === _ec_point(ThinCrabCavitySpec(; N=2, kept...))
            # The spec's indexer reads what the compile reads: the omitted tuple's
            # zero fill, the kept tuples' values (stage-1 review lead S3-1; RED on
            # 9016ea1, the review's Q2b: `KeyError(:strengthX)`).
            rows = (:strengthX, :strengthY, :phase)
            row = findfirst(==(omit), rows)
            @test _ec_attempt(() -> raw[row, 1]) === 0.0 && _ec_attempt(() -> raw[row, 2]) === 0.0
            @test all(r -> r == row || _ec_attempt(() -> raw[r, 2]) === full[rows[r]][2], 1:3)
        end
    end
    coords = (1.0e-3, -2.0e-4, 5.0e-4, 1.0e-4, 2.0e-3, 3.0e-4)
    @test _ec_attempt(() -> _ec_point(ElementSpec{:thin_crab_cavity}(; N=2, frequency=f))) === coords
    # A hand-written snapshot table without N reads (the reader checks keys and
    # types, not presence) and is refused by name when the lattice compiles.
    mktempdir() do dir
        path = joinpath(dir, "raw.toml")
        write_machine(path, Lattice(BeamLine("EC_RAW", friendly); eltype=Float64))
        text = read(path, String)
        @test occursin(r"\nN = 2\n", text)
        write(path, replace(text, r"\nN = 2\n" => "\n"))
        back = _ec_attempt(() -> read_lattice(path))
        @test back isa Lattice
        back isa Lattice && @test _ec_misses(_ec_refusal(() -> compile_runtime(getfield(back, :line))), "missing the parameter N") == ""
    end
end

_ec_refresh_bytes(f, b) = least_allocated(() -> (f(b,nothing); nothing))

@testset "A Linear6D turn realiser reproduces construction from optics or a matrix" begin
    O = Octopus
    for T in (Float32, Float64)
        v = O.TurnValue([0.010987, 0.016701]; nominal=0.015, name="advance")
        optics = LinearOptics(; beta=(1.4, 1.8, 0.94))
        builders = (x -> Linear6DSpec{T}(optics, optics; dmu=(x, 0.6, 0.3)),
                    x -> Linear6DSpec{T}(; beta1=(1.6, 1.5, 1.9), alpha1=(0.2, 0.1, 0.1),
                                         dmu=(0.6, x, 0.3), R1=(0.2, x, 0.0, 0.01),
                                         zeta1=(x, 0.1, 0.08, 0.), eta1=(0.02, 0.11, x, 0.0)),
                    x -> Linear6DSpec{T}(; matrix=ntuple(i -> i == 2 ? x : (i % 7 == 1 ? 1.0 : 0.0), 36)))
        for build in builders
            spec = build(v)
            row = O._TurnRow()
            base = compile_runtime(build(0.015))
            refresh = O._turn_realiser(row, spec, base, nothing, nothing)
            for n in 0:1
                O._fill_turn_row!(row, n)
                @test refresh(base, nothing) === compile_runtime(build(O.turn_value(v, n)))
                @test _ec_refresh_bytes(refresh, base) == 0
            end
        end
    end
end

@testset "An invalid dynamic Linear6D matrix fails its canonical check on the offending turn" begin
    O = Octopus
    for T in (Float32, Float64)
        v = O.TurnValue([1.0, 2.0]; nominal=1.0, name="m11")
        spec = Linear6DSpec{T}(; matrix=ntuple(i -> i == 1 ? v : (i % 7 == 1 ? 1.0 : 0.0), 36))
        row = O._TurnRow()
        base = compile_runtime(O._turn_nominal(spec))
        refresh = O._turn_realiser(row, spec, base, nothing, nothing)
        O._fill_turn_row!(row, 0)
        @test refresh(base, nothing) === base
        O._fill_turn_row!(row, 1)
        @test_throws "symplectic" refresh(base, nothing)
    end
end

@testset "Turn values in linear optics, boosts and patch timing reproduce numeric tracking" begin
    O = Octopus
    policy = CPUThreadsExecutionPolicy(threads=1)
    scale = @knob ec_turn.scale = 0.9
    v = TurnValue([0.017, -0.021]; nominal=0.014, name="map drive")
    for T in (Float32, Float64)
        # Alternate numbers, an independent knob and live slots. Raw specs
        # exercise omitted defaults and the explicit second coupling form.
        maps(q, s) = (
            ElementSpec{:crab_dispersion}(; numeric_type=T, zeta2=q),
            MomentumDispersionSpec{T}(; eta1=-q, eta3=s),
            XYCouplingSpec{T}(; r1=0.2, r2=q, r3=-0.02, mode=XY_MODEB),
            ElementSpec{:chromaticity_kick}(; numeric_type=T, xi=(s, q), beta=(1.5, 2+q, 9),
                alpha=(q, 0.3), zeta=(0, q, 0, 0), eta=(0, 0, 0, -q), R=(0.1, 0, q, 0.2), form=2),
            LorentzBoostSpec{T}(q),
            PatchSpec{T}(; dx=2e-5, angle_s=0.002, t_offset=0.001q, convention=:madx),
            RevLorentzBoostSpec{T}(; angle=q))
        set_knob!("ec_turn.scale", 0.9)
        specs = maps(v, scale)
        for (spec, nominal, actual) in zip(specs, maps(0.014, 0.9), maps(-0.021, 0.9))
            w = compile_runtime(spec)
            @test w.inner === w.base === compile_runtime(nominal)
            row = O._TurnRow()
            f = O._turn_realiser(row, spec, w.base, nothing, nothing)
            O._fill_turn_row!(row, 1)
            realized = f(w.base, nothing)
            @test realized === compile_runtime(actual)
            @test realized !== w.base
            @test _ec_refresh_bytes(f, w.base) == 0
        end
        rep() = Phase6DRep(ntuple(i -> T[1e-5*i, -2e-5*i], 6)...)
        line(xs) = (BeamLine("moving", xs...; tilt=0.003),)
        a, b = rep(), rep()
        task = TrackingTask(line(specs); policy, loss_report=false)
        for (n, s) in enumerate((0.9, 1.1))
            set_knob!("ec_turn.scale", s)
            execute!(task, a; turns=1)
            fixed = TrackingTask(line(maps(turn_value(v, n-1), s)); policy, loss_report=false)
            execute!(fixed, b; start_turn=n-1)
            @test coordinate_arrays(a) == coordinate_arrays(b)
        end
    end
end

@testset "Turn optics validate coupling and derived coefficients before tracking" begin
    for T in (Float32, Float64)
        huge = T === Float32 ? 1e30 : 1e200
        beta = TurnValue([1.0, 0.0]; name="beta", nominal=1.0)
        bad = TurnValue([0.0, huge]; name="r2")
        for (spec, key) in (
            (ChromaticityKickSpec{T}(xi=(1, 2), beta=(beta, 1)), "beta"),
            (XYCouplingSpec{T}(r2=bad, r3=huge), "r2"),
            (ChromaticityKickSpec{T}(xi=(1, 2), beta=(1, 1), R=(0.0, 1-beta, 1.0, 0.0)), "XYCoupling"))
            w = compile_runtime(spec)
            row = Octopus._TurnRow()
            f = Octopus._turn_realiser(row, spec, w.base, nothing, nothing)
            Octopus._fill_turn_row!(row, 0)
            @test f(w.base, nothing) === w.base
            Octopus._fill_turn_row!(row, 1)
            @test _ec_misses(_ec_refusal(() -> f(w.base, nothing)), key) == ""
        end
        @test_throws "beta" compile_runtime(ChromaticityKickSpec{T}(xi=(1, 2), beta=(TURN, 1)))
        for (key, extra) in ((:xi, (1, 2, TURN)), (:beta, (1, 2, 3, TURN)), (:alpha, (1, 2, 3, TURN)))
            raw = ElementSpec{:chromaticity_kick}(; numeric_type=T, xi=(1, 2), beta=(1, 2),
                                                  (key => extra,)...)
            @test_throws string(key) compile_runtime(raw)
        end
    end
end

@testset "Static maps check the same shapes and derived coefficients as turn values" begin
    for T in (Float32, Float64)
        huge = T === Float32 ? 1e30 : 1e200
        kick(; kw...) = ChromaticityKickSpec{T}(; xi=(1,2), beta=(1,2), kw...)
        rad(; kw...) = LumpedRadSpec{T}(; damping_turns=(1,2,Inf), rng_id=61903, kw...)
        for (spec, key) in (
            (kick(beta=(0,1)), "beta"), (kick(beta=(1,0)), "beta"),
            (kick(alpha=(1,huge)), "alpha"), (kick(xi=(Inf,1)), "xi"),
            (XYCouplingSpec{T}(r2=huge, r3=huge), "r2"),
            (XYCouplingSpec{T}(r1=huge, r4=huge), "r1"),
            (kick(R=(0,huge,huge,0)), "XYCoupling"),
            (rad(R=(huge,0,0,huge)), "XYCoupling"),
            (rad(beta=(huge,1,1), emit=(huge,1,1)), "excitation"))
            @test _ec_misses(_ec_refusal(() -> compile_runtime(spec)), key) == ""
        end
        for (key, extra) in ((:xi,(1,2,3)), (:beta,(1,2,3,4)), (:alpha,(1,2,3,4)))
            for bad in (extra, (1,))
                raw = ElementSpec{:chromaticity_kick}(; numeric_type=T, xi=(1,2), beta=(1,2),
                                                      (key => bad,)...)
                @test _ec_misses(_ec_refusal(() -> compile_runtime(raw)), string(key)) == ""
            end
        end
        @test compile_runtime(kick(beta=(1,2,0), alpha=(0,0,7))) === compile_runtime(kick())
        R = (T(huge),zero(T),zero(T),T(huge))
        @test_throws "det R" LinearOptics{T}(beta=(1,1,1), R=R)
        @test_throws "R1" Linear6DSpec{T}(beta1=(1,1,1), dmu=(.1,.2,.3), R1=R)
        @test_throws "R2" Linear6DSpec{T}(beta1=(1,1,1), dmu=(.1,.2,.3), R2=reverse(R))
        r = compile_runtime(rad(emit=(0,1,0)))
        @test r.damping[3] === one(T) && all(isfinite, r.excitation)
    end
end

# Widen just one registry parameter per construction. This probe must not
# depend on the production precision check to decide which inputs to try.
_ec_wide(x::AbstractFloat) = BigFloat(x)
_ec_wide(x::Union{Tuple,AbstractArray}) = map(_ec_wide, x)
_ec_wide(x) = x

@testset "Typed constructors name every wider registry input before conversion" begin
    count = 0
    for (kind, meta) in Octopus.ELEMENT_META_BY_KIND
        kind === :line && continue
        build = meta.friendly_constructor
        p = delete!(copy(Octopus.params(meta.example)), :numeric_type)
        @test build(; numeric_type=Float32, p...) isa ElementSpec
        for (key, value) in p
            wide = _ec_wide(value)
            typeof(wide) === typeof(value) && continue
            count += 1
            q = merge(p, Dict(key => wide))
            @testset let kind=kind, key=key
                m = _ec_refusal(() -> build(; numeric_type=Float32, q...))
                @test _ec_misses(m, "BigFloat", "Float32", "`$key`") == ""
            end
        end
    end
    @test count >= 88
    a = @knob ec_wide.a = 1.25
    for T in (Float32, Float64)
        for (key, build) in (
            (:strengthX, () -> ThinCrabCavitySpec{2,T}(1e8; strengthX=(a, big"0.1"))),
            (:matrix, () -> Linear6DSpec{T}(matrix=Matrix{BigFloat}(I,6,6))),
            (:beta1, () -> Linear6DSpec{T}(beta1=(1,1,big"1.1"), dmu=(0,0,0))),
            (:emit, () -> LumpedRadSpec{T}(damping_turns=(1,2,Inf), emit=(0,0,big"0.1"))),
            (:sigma, () -> GaussianStrongBeamSpec{T}(ns=1,kbb=1.,sigz=0.1,beta=(1,1),sigma=(big"0.1",0.1))),
            (:covariance, () -> GaussianStrongBeamSpec{T}(ns=1,kbb=1.,covariance=Matrix{BigFloat}(I,6,6))))
            @test _ec_misses(_ec_refusal(build), "BigFloat", string(T), "`$key`") == ""
        end
        spec = ThinCrabCavitySpec{2,T}(1e8; strengthX=(a, 0.1))
        @test spec.strengthX === (a, T(0.1))
        @test compile_runtime(spec).strengthX === (T(1.25), T(0.1))
    end
    @test ThinCrabCavitySpec{1,BigFloat}(1e8; strengthX=(big"0.1",)).strengthX == (big"0.1",)
end


@testset "Typed constructors inspect actual values before folding nested inputs" begin
    @test ThinCrabCavitySpec{1,Float32}(1e8; strengthX=AbstractFloat[.1]).strengthX === (0.1f0,)
    @test ThinCrabCavitySpec{2,Float32}(1e8; strengthX=BigFloat[]).strengthX === (0f0,0f0)
    @test_throws "strengthX" ThinCrabCavitySpec{1,Float32}(1e8; strengthX=AbstractFloat[big"0.1"])
    v = BigFloat("0.1000000000000000000000000001"; precision=256)
    setprecision(BigFloat,32) do
        @test_throws "strengthX" ThinCrabCavitySpec{1,Float32}(1e8; strengthX=(v,))
    end
    live = @knob ec_precision.v::Real = 0.1
    spec = ThinCrabCavitySpec{1,Float32}(1e8; strengthX=(live,))
    @test compile_runtime(spec).strengthX === (0.1f0,)
    @knob ec_precision.v::BigFloat
    @test knob_value(live) isa BigFloat
    @test_throws "strengthX" compile_runtime(spec)
    a = (ns=1, kbb=1., sigz=.1, sigma=(.2,.3))
    o = LinearOptics{BigFloat}(beta=(1,1,1), eta=(v,0,0,0))
    @test_throws "optics" GaussianStrongBeamSpec{Float32}(; a..., optics=o, sigma_delta=.1)
    c = XYCouplingSpec(r1=v)
    for coupling in (c, compile_runtime(c))
        @test_throws "coupling" GaussianStrongBeamSpec{Float32}(; a..., beta=(1,1), coupling)
    end
    kernel = Octopus._thin_strong_beam_spec(BigFloat; kbb=v, beta=(1,1), sigma=a.sigma)
    @test_throws "thin" GaussianStrongBeamSpec{Float32}(; thin=kernel, ns=1, sigz=.1)
    promoted = GaussianStrongBeamSpec(; a..., beta=(1,1), kbb=v)
    scale = compile_runtime(promoted).thin.kbb
    @test scale isa BigFloat && scale == v
    for F in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
        @test F{Float32}(1e8; strength=.001, gamma0=2., mc2=v, charge=1).mc2 == v
    end
end

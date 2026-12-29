# The strong beam's two scales (design docs/design/strong_beam_element.md, S8,
# 2026-11-27): the physics form (`charge`, `npart` of the strong bunch) derived
# at compile from the Beam the task tracks, the explicit form (`kbb`, `klum`)
# given directly, the compile key, the `:strong_beam_scale` receipt and the
# refusals. Every helper carries the `_sbs_` prefix.

const _SBS_REF = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
const _SBS_IP = LinearOptics(; beta=(0.8, 0.072, 6.0e-2 / 6.6e-4))
const _SBS_EMIT = ((95.0e-6)^2 / 0.8, (8.5e-6)^2 / 0.072, 6.0e-2 * 6.6e-4)
const _SBS_NW = 0.6881e11      # the weak bunch's population
const _SBS_NS = 1.7203e11      # the strong bunch's population
const _SBS_N = 2_000           # macroparticles

_sbs_policy() = CPUThreadsExecutionPolicy()

"A weak beam on the reference (or flat species keywords through `kw`), seeded."
function _sbs_beam(policy=_sbs_policy(); n=_SBS_N, npart=_SBS_NW, seed=20261127, reference=_SBS_REF, kw...)
    set_global_rng!(seed=seed, method=:philox)
    species = reference === nothing ? (;) : (; reference)
    pop = npart === nothing ? (;) : (; npart)
    return Beam(n, policy, Float64; optics=_SBS_IP, emit=_SBS_EMIT, cutoff=5.0, rng_id=1, species..., pop..., kw...)
end

_sbs_physics(; kw...) = GaussianStrongBeamSpec{Float64}(; charge=-1.0, npart=_SBS_NS, beta=(0.55, 0.056),
                                                        sigma=(95.0e-6, 8.5e-6), ns=7, sigz=0.007,
                                                        slice_method=:equal_area, kw...)
"The weak-strong examples' association of the kick coefficient, the one S8 derives with."
_sbs_kbb(; ref=_SBS_REF, charge=-1.0, ns=_SBS_NS) = ref.charge * charge * ns * ref.r0 * ref.mc2 / ref.E0
_sbs_klum(; ns=_SBS_NS, nw=_SBS_NW, n=_SBS_N) = ns * nw / n
_sbs_explicit(; kbb=_sbs_kbb(), klum=_sbs_klum(), kw...) =
    GaussianStrongBeamSpec{Float64}(; kbb, klum, beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6), ns=7, sigz=0.007,
                                    slice_method=:equal_area, kw...)

_sbs_task(x; policy=_sbs_policy(), artifact=nothing) =
    x isa AbstractElementSpec ? TrackingTask((x,); policy, artifact) : TrackingTask(x; policy, artifact)
"The compiled strong beam of a task's line (the first physics element) and its scales."
_sbs_runtime(task) = Octopus._physics_line(task.runtime_entries_cache[][1])[1]
_sbs_scales(rt) = rt isa Octopus.ThinStrongBeam ? (rt.kbb, rt.klum) : (rt.thin.kbb, rt.thin.klum)
_sbs_scales(task::TrackingTask) = _sbs_scales(_sbs_runtime(task))
_sbs_receipts(audit) = filter(r -> r.consumer === :strong_beam_scale, execution_receipts(audit))

"Run `x` (a spec, a tuple or a lattice) on `beam` with an artifact; the scales, the luminosity series and the receipts."
function _sbs_run(x, beam; policy=_sbs_policy(), turns=2)
    path = joinpath(mktempdir(), "sbs.h5")
    task = _sbs_task(x; policy, artifact=RunArtifact(path))
    audit = with_execution_audit() do
        execute!(task, beam; turns=turns)
    end
    # The one channel under the label the run applied (plan step 9, owner
    # decision 17 (iv)): the element's own name for a lattice's named strong
    # beam (`GSB`, `GSE`), `strong_beam_1` for an unnamed one.
    label = only(only(filter(r -> r.consumer === :tracking_output, execution_receipts(audit))).values.channels)
    lum = read(TaskOutput(path), :luminosity; name=label)
    return (task=task, scales=_sbs_scales(task), lum=lum.value, receipts=_sbs_receipts(audit), label=label)
end

"The ArgumentError message `f()` throws, or `nothing` when it does not throw."
function _sbs_refusal(f)
    try
        f()
        return nothing
    catch err
        err isa ArgumentError || rethrow()
        return sprint(showerror, err)
    end
end

# The beam carries `_SBS_REF`; the lattice carried it too until API migration stage 4C (nothing read it).
_sbs_lattice(spec; name="GSB") =
    Lattice(BeamLine("L", [GaussianStrongBeamSpec(spec; name=name)]))

@testset "A flat weak beam without npart derives the strong beam's scales with its macroparticle count and warns once" begin
    # First in the file: the warning prints once per process (`maxlog=1`), so
    # the testset that asserts it runs before any other flat-beam derivation.
    flat = _sbs_beam(; reference=nothing, npart=nothing, charge=1.0, mc2=PMASS_EV, E0=275.0e9)
    @test !flat.npart_given && flat.npart == _SBS_N && flat.reference_spelling === :flat
    task = _sbs_task(_sbs_physics())
    @test_logs (:warn, r"npart.*defaults to its macro-particle count") match_mode=:any execute!(task, flat; turns=1)
    kbb, klum = _sbs_scales(task)
    @test kbb == _sbs_kbb() && klum == _SBS_NS * _SBS_N / _SBS_N
end

@testset "Extraction loads both scale methods once even when a block is requested twice" begin
    # Exercise the real runner in a fresh Main. The first scale test calls
    # the TrackingTask method, which in turn needs the runtime method.
    file = "strong_beam_scales.jl"
    units = suite_units(read(joinpath(_suite_dir(), file), String); filename=file)
    title = first(u.name for u in units if u.kind === :testset && Symbol("_sbs_scales") in unit_symbols(u))
    runner = joinpath(_suite_dir(), "..", "run_extracted_testsets.jl")
    cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(dirname(Base.active_project())) --threads=4 --warn-overwrite=yes $runner $title $title`
    buf = IOBuffer()
    proc = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
    result = wait_or_kill(proc, 600; label="repeated extraction", out=buf)
    log = String(take!(buf))
    result.ok || println(log)
    @test result.ok
    @test count("=== extracted: $title ($file) ===", log) == 2
    @test occursin("failed blocks: 0", log)
    @test !occursin(r"Method definition .* overwritten", log)
end

@testset "The strong beam's physics form stores the bunch on the element and no scale on its kernel; the explicit form is stored as before" begin
    g = _sbs_physics()
    @test getparam(g, :charge) == -1.0 && getparam(g, :npart) == _SBS_NS
    kernel = getparam(g, :thin)
    @test kernel isa ElementSpec{:thin_strong_beam}
    @test all(k -> getparam(kernel, k, nothing) === nothing, (:kbb, :klum, :charge, :npart))
    @test Octopus._strong_beam_scale_form(g) === :physics && Octopus._strong_beam_scale_form(kernel) === :none
    e = _sbs_explicit()
    @test getparam(e, :charge, nothing) === nothing && getparam(e, :npart, nothing) === nothing
    @test getparam(getparam(e, :thin), :kbb) == _sbs_kbb() && getparam(getparam(e, :thin), :klum) == _sbs_klum()
    @test Octopus._strong_beam_scale_form(e) === :none && Octopus._strong_beam_scale_form(getparam(e, :thin)) === :explicit
    # klum defaults to one in the explicit form, as it always did.
    @test getparam(getparam(_sbs_explicit(; klum=nothing), :thin), :klum) == 1.0
    # The class form keeps the physics form (it hands thin, charge and npart back to the constructor).
    named = GaussianStrongBeamSpec(g; name="GSB")
    @test getparam(named, :npart) == _SBS_NS && getparam(named, :name) == "GSB" &&
          Octopus._strong_beam_scale_form(getparam(named, :thin)) === :none
    # The TOML snapshot carries the bunch and no scale, and round-trips.
    lat = _sbs_lattice(g)
    txt = machine_toml(Machine(lat))
    @test parse_machine(txt) == Machine(lat)
    gsb_table = split(txt, "[lattices.L.elements.GSB]")[2]
    @test occursin("npart = 1.7203e11", gsb_table) && occursin("charge = -1.0", gsb_table) &&
          !occursin(r"\bkbb\b", gsb_table) && !occursin(r"\bklum\b", gsb_table)
    # Both kinds declare the two forms; the explicit numbers are no longer required inputs.
    for K in (:gaussian_strong_beam, :thin_strong_beam)
        schema = Octopus.parameter_schema(ElementSpec{K})
        @test haskey(schema, :charge) && haskey(schema, :npart) && !schema[:charge].required
    end
    @test haskey(Octopus.parameter_schema(ElementSpec{:thin_strong_beam}), :kbb) &&
          !Octopus.parameter_schema(ElementSpec{:thin_strong_beam})[:kbb].required
end

@testset "A strong beam in the physics form compiles to the explicit numbers bit for bit and tracks the same luminosity" begin
    a = _sbs_run(_sbs_physics(), _sbs_beam())
    b = _sbs_run(_sbs_explicit(), _sbs_beam())
    @test a.scales == b.scales == (_sbs_kbb(), _sbs_klum())
    @test length(a.lum) == 2 && all(>(0.0), a.lum) && a.lum == b.lum
    # The thin kind, the Gaussian's stored kernel, takes both forms too (built through
    # its internal builder; since the API cleanup a standalone kernel is no line
    # element, so each tracks as the kernel of an ns = 1 Gaussian given it as thin=,
    # where the kernel's own form decides the scale).
    tp = Octopus._thin_strong_beam_spec(Float64; charge=-1.0, npart=_SBS_NS, beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6))
    te = Octopus._thin_strong_beam_spec(Float64; kbb=_sbs_kbb(), klum=_sbs_klum(), beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6))
    @test Octopus._strong_beam_scale_form(tp) === :physics && Octopus._strong_beam_scale_form(te) === :explicit
    c = _sbs_run(GaussianStrongBeamSpec{Float64}(; thin=tp, ns=1), _sbs_beam())
    d = _sbs_run(GaussianStrongBeamSpec{Float64}(; thin=te, ns=1), _sbs_beam())
    @test c.scales == d.scales == (_sbs_kbb(), _sbs_klum()) && c.lum == d.lum
    if CUDA_TESTS_ACTIVE
        pc = CUDAExecutionPolicy()
        ac = _sbs_run(_sbs_physics(), _sbs_beam(pc); policy=pc)
        bc = _sbs_run(_sbs_explicit(), _sbs_beam(pc); policy=pc)
        @test ac.scales == bc.scales == (_sbs_kbb(), _sbs_klum()) && ac.lum == bc.lum
        @test ac.receipts[1].backend === CUDABackend
    else
        @info "CUDA inactive: the physics form's CUDA arm was NOT exercised"
    end
end

@testset "The derived scale is keyed on the tracked beam: another population recompiles and rescales, the same beam does not, a scale-independent line ignores the beam" begin
    t = _sbs_task(_sbs_physics())
    execute!(t, _sbs_beam(); turns=1)
    c1 = t.runtime_entries_cache[][1]; s1 = _sbs_scales(t)
    execute!(t, _sbs_beam(; npart=2 * _SBS_NW); turns=1)
    c2 = t.runtime_entries_cache[][1]; s2 = _sbs_scales(t)
    @test !(c2 === c1) && s2[1] == s1[1] && s2[2] == 2 * s1[2]
    execute!(t, _sbs_beam(; npart=2 * _SBS_NW); turns=1)
    @test t.runtime_entries_cache[][1] === c2
    # An explicit strong beam compiles once for both beams.
    te = _sbs_task(_sbs_explicit())
    execute!(te, _sbs_beam(); turns=1)
    e1 = te.runtime_entries_cache[][1]
    execute!(te, _sbs_beam(; npart=2 * _SBS_NW); turns=1)
    @test te.runtime_entries_cache[][1] === e1 && _sbs_scales(te) == (_sbs_kbb(), _sbs_klum())
    @test Octopus._has_derived_strong_beam(t.elements) && !Octopus._has_derived_strong_beam(te.elements)
end

@testset "The :strong_beam_scale receipt records the resolved scales, the form and the beam's factors on every execute!" begin
    task = _sbs_task(_sbs_lattice(_sbs_physics()))
    audit = with_execution_audit() do
        execute!(task, _sbs_beam(); turns=1)
        execute!(task, _sbs_beam(); turns=1)
    end
    rs = _sbs_receipts(audit)
    @test length(rs) == 2
    v = rs[end].values
    @test length(v.elements) == 1
    el = v.elements[1]
    @test el.element == "GSB" && el.kind === :gaussian_strong_beam && el.form === :physics
    @test el.kbb == _sbs_kbb() && el.klum == _sbs_klum() && el.charge == -1.0 && el.npart == _SBS_NS
    @test v.weak.npart == _SBS_NW && v.weak.npart_given && v.weak.charge == 1.0 && v.weak.E0 == 275.0e9 &&
          v.weak.r0 == _SBS_REF.r0 && v.n_macro == _SBS_N
    # The explicit form is recorded as such, its bunch unknown.
    ex = _sbs_run(_sbs_lattice(_sbs_explicit(); name="GSE"), _sbs_beam())
    e = ex.receipts[1].values.elements[1]
    @test e.element == "GSE" && e.form === :explicit && e.kbb == _sbs_kbb() && e.charge === nothing && e.npart === nothing
    # Its luminosity channel carries the element's name (plan step 9, owner
    # decision 17 (iv)); an unnamed strong beam's keeps the positional label.
    @test ex.label == "GSE" && _sbs_run(_sbs_explicit(), _sbs_beam()).label == "strong_beam_1"
    # A line without a strong beam records no such receipt.
    plain = with_execution_audit() do
        execute!(TrackingTask((DriftSpec(L=0.1),); policy=_sbs_policy()), _sbs_beam(); turns=1)
    end
    @test isempty(_sbs_receipts(plain))
end

@testset "with_overrides reaches npart and charge on the physics form, and the derived scales follow" begin
    lat = _sbs_lattice(_sbs_physics())
    var = with_overrides(lat, "L/GSB" => (npart = 3 * _SBS_NS,))
    base = _sbs_run(lat, _sbs_beam()); moved = _sbs_run(var, _sbs_beam())
    @test moved.scales == (3 * base.scales[1], 3 * base.scales[2]) && moved.lum != base.lum
    @test moved.receipts[1].values.elements[1].npart == 3 * _SBS_NS
    flipped = _sbs_run(with_overrides(lat, "L/GSB" => (charge = 1.0,)), _sbs_beam())
    @test flipped.scales[1] == -base.scales[1] && flipped.scales[2] == base.scales[2]
end

@testset "The strong beam's scale is refused by name: two forms, half a form, no form, no beam in scope, a zero factor, a beam without npart, two levels" begin
    build(; kw...) = GaussianStrongBeamSpec{Float64}(; beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6), ns=1, kw...)
    both = _sbs_refusal(() -> build(; kbb=1.0e-9, charge=-1.0, npart=_SBS_NS))
    @test both !== nothing && occursin("two spellings", both) && occursin("charge and npart", both)
    half = _sbs_refusal(() -> build(; charge=-1.0))
    @test half !== nothing && occursin("both charge and npart", half) && occursin("charge without npart", half)
    alone = _sbs_refusal(() -> build(; klum=2.0))
    @test alone !== nothing && occursin("klum was given without kbb", alone)
    none = _sbs_refusal(() -> build())
    @test none !== nothing && occursin("requires the strong beam's scale", none) && occursin("charge and npart", none)
    standalone = _sbs_refusal(() -> compile_runtime(_sbs_physics()))
    @test standalone !== nothing && occursin("no beam is in scope", standalone) && occursin("execute!(task, beam)", standalone)
    bare = _sbs_refusal(() -> execute!(_sbs_task(_sbs_physics()), _sbs_beam().rep; turns=1))
    @test bare !== nothing && occursin("no beam is in scope", bare)
    nonpart = _sbs_refusal(() -> execute!(_sbs_task(_sbs_physics()), _sbs_beam(; npart=nothing); turns=1))
    @test nonpart !== nothing && occursin("without `npart`", nonpart) && occursin("npart = <bunch population>", nonpart)
    nocharge = _sbs_refusal(() -> execute!(_sbs_task(_sbs_physics()),
                                           _sbs_beam(; reference=nothing, npart=_SBS_NW); turns=1))
    @test nocharge !== nothing && occursin("`charge` is 0.0", nocharge) && occursin("ReferenceParticle", nocharge)
    zero_bunch = ElementSpec{:gaussian_strong_beam}(merge(params(_sbs_physics()), Dict{Symbol,Any}(:npart => 0.0)))
    zb = _sbs_refusal(() -> execute!(_sbs_task(zero_bunch), _sbs_beam(); turns=1))
    @test zb !== nothing && occursin("strong bunch's npart is 0.0", zb) && occursin("kbb = 0", zb)
    # Two levels: an override of npart on an explicit placement, and charge/npart beside a scaled kernel.
    twice = _sbs_refusal(() -> execute!(_sbs_task(with_overrides(_sbs_lattice(_sbs_explicit(); name="GSE"),
                                                                  "L/GSE" => (npart = _SBS_NS,))),
                                        _sbs_beam(); turns=1))
    @test twice !== nothing && occursin("stored twice", twice) && occursin("GSE", twice)
    beside = _sbs_refusal(() -> GaussianStrongBeamSpec{Float64}(; thin=getparam(_sbs_explicit(), :thin), ns=7, sigz=0.007,
                                                                 charge=-1.0, npart=_SBS_NS))
    @test beside !== nothing && occursin("scale twice", beside)
    kbb_beside = _sbs_refusal(() -> GaussianStrongBeamSpec{Float64}(; thin=getparam(_sbs_explicit(), :thin), ns=7, sigz=0.007, kbb=1.0e-9))
    @test kbb_beside !== nothing && occursin("cannot be given beside thin", kbb_beside)
    # The physics form beside an unscaled kernel is the stored representation and is accepted.
    rebuilt = GaussianStrongBeamSpec{Float64}(; thin=getparam(_sbs_physics(), :thin), ns=7, sigz=0.007,
                                               slice_method=:equal_area, charge=-1.0, npart=_SBS_NS)
    @test machine_toml(Machine(_sbs_lattice(rebuilt))) == machine_toml(Machine(_sbs_lattice(_sbs_physics())))
end

@testset "A sharded beam keeps the whole beam's macroparticle count for the derived luminosity scale" begin
    whole = _sbs_beam(; n=4_000)
    @test whole.n_global == 4_000 == length(coordinate_arrays(whole.rep)[1])
    shard = Octopus._shard_initialized_beam(whole, 1:1_000)
    @test shard.n_global == 4_000 && length(coordinate_arrays(shard.rep)[1]) == 1_000
    f = Octopus._strong_beam_factors(shard)
    @test f.n_macro == 4_000 && f.npart == _SBS_NW && f.npart_given && f.reference_spelling === :reference && f.backend === CPUThreadsBackend
    # A beam adopted from a representation is one this process holds whole: its
    # count is the representation's length (the positional forms' rule before
    # API migration stage 4).
    pos = Beam(whole.rep, CPUThreadsBackend; reference=whole.reference, npart=_SBS_NW)
    @test pos.n_global == 4_000
end

@testset "The weak-strong examples and the machine snapshot spell the strong beam in its physics form" begin
    root = pkgdir(Octopus)
    for f in ("examples/weak_strong_tracking.jl", "examples/crab_cavity_noise.jl", "test/examples/weak_strong_tracking.jl")
        txt = read(joinpath(root, f), String)
        @test occursin("npart = strong.n_particle", txt) && occursin("charge = strong.charge", txt)
        @test !occursin(r"^\s*klum\s*=", txt) && !occursin(r"^\s*kbb\s*=\s*wb\.charge", txt)
    end
    toml = read(joinpath(root, "examples", "weak_strong_machine_description.toml"), String)
    @test occursin("npart = 1.7203e11", toml) && !occursin(r"\bklum\b", toml) && !occursin(r"\bkbb\b", toml)
    md = read(joinpath(root, "examples", "weak_strong_machine_description.jl"), String)
    @test occursin(":strong_beam_scale", md) && !occursin("klum_file", md)
end

_sbs_refresh_bytes(f, b, ref) = least_allocated(() -> (f(b,ref); nothing))

@testset "A Gaussian kick reads the current beam energy at compile and at each turn" begin
    O = Octopus
    for T in (Float32, Float64)
        factors = merge(O._strong_beam_factors(_sbs_beam()), (; E0_current=260e9))
        spec = GaussianStrongBeamSpec{T}(; charge=-1, npart=_SBS_NS, beta=(0.55, 0.056),
                                          sigma=(95.0e-6, 8.5e-6), ns=7, sigz=0.007)
        kick(E) = O._strong_beam_kick_scale(T(factors.charge), -one(T), T(_SBS_NS),
                                             T(factors.r0), T(factors.mc2), T(E))
        Base.ScopedValues.with(O._STRONG_BEAM_FACTORS => factors) do
            base = compile_runtime(spec)
            @test base.thin.kbb === kick(factors.E0_current)
            next = ReferenceParticle(:proton; E0=265000000013.0)
            row = O._TurnRow()
            refresh = O._turn_realiser(row, spec, base, next, nothing)
            @test refresh(base, next) === base
            @test _sbs_refresh_bytes(refresh, base, next) == 0
            @test base.thin.kbb === kick(next.E0)
            @test base.thin.klum === T(_SBS_NS) * T(factors.npart) / T(factors.n_macro)
            O._restore_turn!(refresh, base)
            @test base.thin.kbb === kick(factors.E0_current)
        end
    end
end

@testset "Gaussian turn fields, slices and moments replay exactly and restore in place" begin
    O = Octopus
    for T in (Float32,Float64)
        v = O.TurnValue([0.006787, 0.016701]; nominal=0.015, name="size")
        for method in O.SLICE_METHODS
            make(x) = GaussianStrongBeamSpec{T}(; kbb=x, beta=(x, 2.0), alpha=(0., x),
                         sigma=(x, 0.012), sigz=x, ns=7, slice_method=method, slice_width=method === :equal_width ? x : nothing,
                         center=(0.0, x, 0.0), angle=(x, 0., 0.))
            spec = make(v)
            row = O._TurnRow()
            base = O._turn_base(spec, compile_runtime(make(0.015)))
            refresh = O._turn_realiser(row, spec, base, nothing, nothing)
            vectors = (base.slice_center, base.slice_weight)
            for n in 0:1
                O._fill_turn_row!(row, n)
                @test refresh(base,nothing) === base
                @test _sbs_refresh_bytes(refresh, base, nothing) == 0
                numeric = compile_runtime(make(O.turn_value(v,n)))
                @test base.thin.moments === numeric.thin.moments
                @test base.thin.kbb === numeric.thin.kbb
                @test base.thin.pxo === numeric.thin.pxo
                @test base.thin.yo === numeric.thin.yo
                @test isequal(base.slice_center, numeric.slice_center)
                @test isequal(base.slice_weight, numeric.slice_weight)
            end
            O._restore_turn!(refresh,base)
            @test vectors === (base.slice_center, base.slice_weight)
            @test base.thin.moments === compile_runtime(make(0.015)).thin.moments
            @test isequal(base.slice_center, compile_runtime(make(0.015)).slice_center)
        end
    end
end

@testset "Moving a static beam reference invalidates the derived scale and records the new energy" begin
    t, b = _sbs_task(_sbs_physics()), _sbs_beam()
    execute!(t, b; turns=1)
    first_entries = t.runtime_entries_cache[][1]
    moved = ReferenceParticle(:proton; E0=280e9)
    Octopus._transition_reference!(b, moved)
    audit = with_execution_audit() do
        execute!(t, b; turns=1)
    end
    @test t.runtime_entries_cache[][1] !== first_entries
    @test _sbs_scales(_sbs_runtime(t)) == (_sbs_kbb(; ref=moved), _sbs_klum())
    receipt = only(_sbs_receipts(audit)).values
    @test receipt.weak.E0 == _SBS_REF.E0
    @test receipt.weak.E0_current == moved.E0
    @test only(receipt.elements).kbb == _sbs_kbb(; ref=moved)
end

@testset "Gaussian covariance crosses zero coupling, validates each turn and preserves the kernel" begin
    O = Octopus
    for T in (Float32, Float64), n in (4, 6)
        v = O.TurnValue([0.0, 0.013, 2.0]; name="correlation")
        function make(x)
            cov = Matrix{Any}(Matrix{T}(I, n, n))
            cov[1,3] = cov[3,1] = x
            n == 6 && (cov[2,5] = cov[5,2] = x)
            return GaussianStrongBeamSpec{T}(; kbb=1e-9, covariance=cov,
                                             ns=3, sigz=n == 4 ? 0.01 : nothing)
        end
        spec = make(v)
        row = O._TurnRow()
        base = O._turn_base(spec, compile_runtime(make(0.0)))
        kernel = base.thin
        refresh = O._turn_realiser(row, spec, base, nothing, nothing)
        for turn in 0:1
            O._fill_turn_row!(row, turn)
            numeric = compile_runtime(make(O.turn_value(v,turn)))
            refresh(base,nothing)
            @test base.thin === kernel
            @test isequal(transverse_covariance(kernel.moments), transverse_covariance(numeric.thin.moments))
            @test isequal(base.slice_pxoffset, numeric.slice_pxoffset)
            point = ntuple(i -> T(i * 1e-5), 6)
            @test base(point...) === numeric(point...)
        end
        O._fill_turn_row!(row, 2)
        @test_throws "covariance" refresh(base,nothing)
        O._restore_turn!(refresh,base)
        @test base.thin === kernel
        @test isequal(transverse_covariance(kernel.moments), Matrix{T}(I,4,4))
    end
end

@testset "A programmed Gaussian kick matches explicit live scales across a split window" begin
    O = Octopus
    energies = [275e9, 271000000017.0, 258000000055.0, 265e9]
    @knob sbs_program.E0 = TurnProgram(energies)
    reference_program = ReferenceParticle(:proton; E0=@knob_expr(sbs_program.E0))
    policy = _sbs_policy()
    for T in (Float32, Float64)
        b = Beam(31, policy, T; reference=_SBS_REF, npart=_SBS_NW, optics=_SBS_IP,
                 emit=_SBS_EMIT, cutoff=5.0, rng_id=1)
        split, witness = deepcopy(b), deepcopy(b)
        beam(; scale...) = GaussianStrongBeamSpec{T}(; scale..., beta=(0.55, 0.056),
                          sigma=(95.0e-6, 8.5e-6), ns=3, sigz=0.007)
        task(g) = TrackingTask((g,); policy, reference_program, loss_report=false)
        live = beam(charge=-1.0, npart=_SBS_NS)
        whole = task(live)
        execute!(whole, b; turns=3)
        parts = task(live)
        execute!(parts, split; turns=1)
        execute!(parts, split; turns=2)
        for turn in 0:2
            kbb = O._strong_beam_kick_scale(one(T), -one(T), T(_SBS_NS), T(_SBS_REF.r0),
                                             T(_SBS_REF.mc2), T(energies[turn+1]))
            execute!(task(beam(; kbb)), witness; start_turn=turn, turns=1)
        end
        @test b.reference.E0 == split.reference.E0 == witness.reference.E0 == last(energies)
        @test isequal(coordinate_arrays(b.rep), coordinate_arrays(split.rep))
        @test isequal(coordinate_arrays(b.rep), coordinate_arrays(witness.rep))
        @test _sbs_scales(_sbs_runtime(whole))[1] === O._strong_beam_kick_scale(one(T), -one(T), T(_SBS_NS),
                                            T(_SBS_REF.r0), T(_SBS_REF.mc2), T(first(energies)))
    end
end

@testset "A bad Gaussian turn restores the nominal moments and cannot track the upstream drift" begin
    O = Octopus
    for T in (Float32, Float64)
        v = O.TurnValue([0.01, 2.0]; name="bad_correlation")
        cov = Matrix{Any}(Matrix{T}(I,4,4))
        cov[1,3] = cov[3,1] = v
        g = GaussianStrongBeamSpec{T}(; covariance=cov, kbb=1e-9, ns=1, name="IP")
        policy = _sbs_policy()
        upstream = GaussianStrongBeamSpec{T}(; covariance=Matrix{T}(I,4,4), kbb=1e-9,
                                            ns=1, center=(v, 0., 0.), name="upstream")
        task() = TrackingTask((upstream, DriftSpec{T}(; L=2.0), g); policy, loss_report=false)
        b = Beam(19, policy, T; reference=_SBS_REF, optics=_SBS_IP, emit=_SBS_EMIT, cutoff=5.0, rng_id=1)
        witness = deepcopy(b)
        execute!(task(), witness; turns=1)
        interrupted = task()
        message = _sbs_refusal(() -> execute!(interrupted, b; turns=2))
        @test message !== nothing && occursin("turn 1", message) && occursin("IP", message) && occursin("covariance", message)
        @test isequal(coordinate_arrays(b.rep), coordinate_arrays(witness.rep))
        @test iszero(_sbs_runtime(interrupted).thin.xo)
        last_beam = last(O._physics_line(interrupted.runtime_entries_cache[][1]))
        @test isequal(transverse_covariance(last_beam.thin.moments), Matrix{T}(I,4,4))
    end
end

@testset "Gaussian turn inputs follow effective overrides and cannot hide in a raw kernel" begin
    O = Octopus
    size_x = TurnValue([0.002, 0.001]; nominal=0.001, name="sigma_x")
    source = GaussianStrongBeamSpec(; kbb=1e-9, beta=(1, 2), sigma=(size_x, 0.001),
                                    ns=3, sigz=0.012, name="IP")
    fixed = GaussianStrongBeamSpec(; kbb=2e-9, beta=(1, 2), sigma=(0.003, 0.001),
                                   ns=3, sigz=0.012)
    lattice = Lattice(BeamLine("L", [source]))
    variant = with_overrides(lattice, "L/IP" => (thin=fixed.thin,))
    @test O._has_turn_value(O._effective_spec(lattice.line[1]))
    @test !O._has_turn_value(O._effective_spec(variant.line[1]))
    @test compile_runtime(variant.line[1]).thin.moments === compile_runtime(fixed).thin.moments
    # A different live field on the overridden spec still reaches the row.
    moved = with_overrides(variant, "L/IP" => (sigz=size_x,))
    spec = O._effective_spec(moved.line[1])
    row = O._TurnRow()
    base = compile_runtime(spec)
    f = O._turn_realiser(row, spec, base, nothing, nothing)
    O._fill_turn_row!(row, 0)
    f(base, nothing)
    @test base.thin.moments === compile_runtime(fixed).thin.moments
    @test base.slice_center == collect(first(O._gaussian_slices(Float64, 3, nothing, nothing,
                                                                0.002, :sqrt_density, nothing)))
    for k in (:beta, :alpha, :sigma)
        thin = ElementSpec{:thin_strong_beam}(merge(params(fixed.thin), Dict{Symbol,Any}(k => (size_x, 1.0))))
        @test_throws string(k) compile_runtime(thin)
        @test_throws string(k) compile_runtime(GaussianStrongBeamSpec(; thin, ns=1))
    end
    cov = Matrix{Any}(Matrix{Float64}(I,4,4))
    cov[1,1] = size_x
    thin = ElementSpec{:thin_strong_beam}(merge(params(fixed.thin), Dict{Symbol,Any}(:covariance => cov)))
    @test_throws "thin.covariance" compile_runtime(GaussianStrongBeamSpec(;
        thin, covariance=Matrix{Float64}(I,6,6), ns=1))
end

@testset "Gaussian dispersive optics use the original covariance before placement overrides" begin
    O = Octopus
    for T in (Float32, Float64)
        optics = LinearOptics(; beta=(1.4,1.6,1.2), R=(0.2,0.,0.05,0.15),
                              zeta=(0.2,0.05,0.05,0.), eta=(0.,0.,.001,0.))
        v = TurnValue([0.012,0.021]; nominal=0.012, name="length")
        make(x) = GaussianStrongBeamSpec{T}(; kbb=1e-9, optics, sigma=(x, 0.01),
                                             sigz=x, sigma_delta=x, ns=3, name="IP")
        dynamic = make(v)
        row = O._TurnRow()
        base = compile_runtime(dynamic)
        refresh = O._turn_realiser(row, dynamic, base, nothing, nothing)
        for turn in 0:1
            O._fill_turn_row!(row, turn)
            numeric = compile_runtime(make(turn_value(v, turn)))
            refresh(base, nothing)
            @test _sbs_refresh_bytes(refresh, base, nothing) == 0
            @test isequal(transverse_covariance(base.thin.moments), transverse_covariance(numeric.thin.moments))
            @test isequal(base.slice_center, numeric.slice_center)
            @test isequal(base.slice_pxoffset, numeric.slice_pxoffset)
        end
        lat = Lattice(BeamLine("L", [dynamic]); eltype=T)
        variant = with_overrides(lat, "L/IP" => (sigz=T(0.012),))
        spec = O._effective_spec(variant.line[1])
        newrow = O._TurnRow()
        placed = compile_runtime(spec)
        f = O._turn_realiser(newrow, spec, placed, nothing, nothing)
        O._fill_turn_row!(newrow, 1)
        @test_throws "sigz" f(placed, nothing)
    end
end

@testset "A changed static knob reaches the nominal Gaussian covariance inside a turn expression" begin
    O = Octopus
    gain = @knob sbs_turn.gain = 2.0
    size_x = TurnValue([0.004]; nominal=0.001, name="scan")
    make(x) = GaussianStrongBeamSpec(; kbb=1e-9, beta=(1, 2), sigma=(x, 0.001), ns=1)
    spec = make(gain * size_x)
    set_knob!("sbs_turn.gain", 3.0)
    base = compile_runtime(spec)
    expected = compile_runtime(make(0.003))
    @test base.thin.moments === expected.thin.moments
    row = O._TurnRow()
    f = O._turn_realiser(row, spec, base, nothing, nothing)
    O._fill_turn_row!(row, 0)
    f(base, nothing)
    @test base.thin.moments === compile_runtime(make(0.012)).thin.moments
    O._restore_turn!(f, base)
    @test base.thin.moments === expected.thin.moments
end

@testset "Gaussian slice widths and slice entries must produce finite active slices" begin
    O = Octopus
    for T in (Float32, Float64)
        make(width; method=:equal_width, kwargs...) = GaussianStrongBeamSpec{T}(;
            kbb=1e-9, beta=(1, 2), sigma=(0.001, 0.001), ns=3, sigz=0.01,
            slice_method=method, slice_width=width, kwargs...)
        for invalid in (0.0, -0.005, Inf, NaN)
            @test_throws "slice_width" compile_runtime(make(invalid))
        end
        @test_throws "slice_width" compile_runtime(make(TurnValue([0.005]; name="unused"); method=:equal_area))
        width = TurnValue([0.005, 0.0]; nominal=0.001, name="spacing")
        spec = make(width)
        row = O._TurnRow()
        base = compile_runtime(spec)
        f = O._turn_realiser(row, spec, base, nothing, nothing)
        O._fill_turn_row!(row, 0)
        f(base, nothing)
        @test isequal(base.slice_weight, compile_runtime(make(0.005)).slice_weight)
        O._fill_turn_row!(row, 1)
        @test_throws "slice_width" f(base, nothing)
        @test_throws "slice_width" compile_runtime(make(width; slice_center=(-0.01, 0.0, 0.01),
                                                               slice_weight=(0.25, 0.5, 0.25)))
        large = TurnValue([1e300]; nominal=0.0, name="center")
        bad = make(nothing; method=:equal_area, slice_center=(-0.01, 0.0, large * 1e300),
                   slice_weight=(0.25, 0.5, 0.25))
        raw = compile_runtime(bad)
        data = O._TurnRow()
        apply = O._turn_realiser(data, bad, raw, nothing, nothing)
        O._fill_turn_row!(data, 0)
        @test_throws "slice_center" apply(raw, nothing)
    end
end

@testset "A Gaussian after a station on a single pass kicks at its own energy" begin
    # Oracle: the same line cut by hand. The first task moves the beam's
    # reference to the station's exit, the next compiles at that energy.
    ref = ReferenceParticle(:proton; E0=2.5e9)
    policy = CPUThreadsExecutionPolicy(threads=1)
    for T in (Float32,Float64)
        beam() = Beam(16,policy,T;reference=ref,npart=1e10,emit=(1e-7,1e-7,1e-5),rng_id=77310)
        gauss(;kw...) = GaussianStrongBeamSpec{T}(;charge=-1,npart=1e11,beta=(0.5,0.5),sigma=(1e-4,8e-5),
                                                  sigz=1e-2,ns=2,kw...)
        station(V;kw...) = ThinAcceleratingCavitySpec{T}(1e9;voltage=V,kw...)
        first_turn(v,nominal) = TurnValue([v];nominal,name="first")
        coordinates(b) = map(copy,Octopus.coordinate_arrays(b.rep))
        function whole(line)
            b = beam()
            t = TrackingTask(line;policy)
            execute!(t,b)
            return coordinates(b), b.reference.E0, t
        end
        function parts(lines)
            b = beam()
            foreach(line -> execute!(TrackingTask(line;policy),b),lines)
            return coordinates(b), b.reference.E0
        end
        compare(line,lines) = (a=whole(line); b=parts(lines); @test a[1] == b[1]; @test a[2] == b[2]; a)
        s = station(1e9)
        g = gauss()
        _,_,t = compare((s,g),((s,),(g,)))
        # The scale itself against the formula, outside every compile.
        kbb = last(Octopus._physics_line(t.runtime_entries_cache[][1])).thin.kbb
        @test isapprox(kbb,-1e11*ref.r0*ref.mc2/3.5e9;rtol=8eps(T))
        s2 = station(5e8)
        compare((g,s,g,s2,g),((g,),(s,),(g,),(s2,),(g,)))
        compare((s,DriftSpec{T}(L=1),gauss(x_offset=1e-5)),((s,),(DriftSpec{T}(L=1),),(gauss(x_offset=1e-5),)))
        # A gain, a population, or a placement read on the turn itself. The
        # nominal values differ, so a scale left at the compile would show.
        live = station(first_turn(1e9,4e8))
        compare((live,g),((s,),(g,)))
        compare((s2,live,g),((s2,),(s,),(g,)))
        compare((live,s2,g),((s,),(s2,),(g,)))
        compare((g,live),((g,),(s,)))
        many = gauss(npart=first_turn(1e11,3e10))
        compare((s,many),((s,),(g,)))
        compare((live,many),((s,),(g,)))
        compare((live,gauss(x_offset=first_turn(1e-5,0.))),((s,),(gauss(x_offset=1e-5),)))
    end
end

@testset "Gaussian quadrature differentiates the same potential across both transitions" begin
    O = Octopus
    # Exaggerate the difference between one and two panels. A production
    # GL16 rule is too accurate to detect a missing derivative of the weight.
    rule = O._gaussian_legendre_rule(2)
    function potential(p)
        x, y, l, m = p
        v = (l + m)/2
        eta = (l - m)/(l + m)
        q = (x*x + y*y)/(l + m)
        function panel(a, h)
            sum(rule) do (u, w)
                z = a + h*u
                A, B = v + (l-m)*z/2, v - (l-m)*z/2
                w*h*(v*exp(-z*(x*x/A + y*y/B)/2)/sqrt(A*B) - 1)/z
            end
        end
        smooth(t) = (t = clamp(t, 0, 1); t^3*(10 - 15t + 6t^2))
        r = smooth((q-7)/3)
        s = smooth(2eta/(1-eta) - 1)
        w = 1 - (1-r)*(1-s)
        -log(v) + (1-w)*panel(0., 1.) + w*(panel(0., .5) + panel(.5, .5))
    end
    for (eta, q) in ((.4, 8.), (.005, 8.), (.4, 1.))
        p = [sqrt(2q)*.8, sqrt(2q)*.6, 1+eta, 1-eta]
        expected = ForwardDiff.gradient(potential, p) .* [-1, -1, 2, 2]
        x, y, l, m = p
        out = O._quadrature_response(1., sqrt(l), sqrt(m), x, y, rule)
        @test maximum(abs, collect(out[1:4]) .- expected) < 2e-13
        @test abs(out[5]*(l-m) - (out[1]*y-out[2]*x)) < 2e-15
    end

    # At unit mean variance probe both sides of each overlap, its
    # intersection, the two further endpoint panels and the 100:1 limit.
    for T in (Float64, Float32)
        points = [(T(sqrt(1+e)), T(sqrt(1-e)), T(.8r), T(-.6r))
                  for e in (0., .0003, .005, .19999, .2, .20001, .25, 1/3, .4, .5, .8, .98, 9999/10001)
                  for r in (0., 1e-6, .03, 1., 2.99999, 3., 3.00001, 3.5, sqrt(14.), 4., sqrt(20.), 6., 16.)]
        # Widen the actual T inputs before evaluating Bassetti-Erskine.
        refs = map(points) do p
            O._gaussian_beambeam_kick_response_principal(big(1.), BigFloat.(p)...)
        end
        eval_point(p) = Octopus._quadrature_response(one(p[1]), p...)
        function check(result)
            for (i, r) in enumerate(result)
                err = abs.(r .- refs[i])
                @test maximum(err[1:2]) < 32eps(T)
                @test maximum(err[3:5]) < 256eps(T)
            end
        end
        check(eval_point.(points))
        if O._HAS_CUDA && O.CUDA.functional()
            check(Array(eval_point.(O.CUDA.CuArray(points))))
        else
            @test_skip "CUDA quadrature values across both overlaps require a device"
        end
    end
end

@testset "Gaussian field evaluator selection, precision, snapshots and continuation" begin
    O = Octopus
    make(; kwargs...) = GaussianStrongBeamSpec(; ns=1, kbb=1e-4, beta=(1.,1.),
        sigma=(sqrt(1.005/.995)*.002,.002), kwargs...)
    q = make(field_evaluator=:quadrature)
    default = make()
    point = (1e-4,0.,1e-4,0.,0.,0.)
    standard = compile_runtime(default)(point...)
    @test standard === compile_runtime(make(field_evaluator=:standard))(point...)
    @test standard != compile_runtime(q)(point...)
    m = Machine(_sbs_lattice(q))
    @test parse_machine(machine_toml(m)) == m
    width = TurnValue(Float32[0.001, 0.002]; name="sx", nominal=0.001)
    moving = GaussianStrongBeamSpec(; name="G", kbb=1e-6, ns=3, sigz=0.1, beta=(1.,1.),
                                    sigma=(width,0.002), field_evaluator=:quadrature)
    mktempdir() do dir
        path = joinpath(dir, "moving.toml")
        write_machine(path, Machine(Lattice(BeamLine("PROGRAM", moving))))
        saved = only(line_entries(read_machine(path)[:PROGRAM])).spec
        @test getparam(saved, :field_evaluator) === :quadrature
        @test getparam(saved, :_turn_inputs).field_evaluator === :quadrature
    end
    schema = parameter_schema(ElementSpec{:gaussian_strong_beam})[:field_evaluator]
    @test schema.default === :standard
    @test schema.alternatives == (:standard, :quadrature)
    for query in (:gaussian_strong_beam, GaussianStrongBeamSpec)
        io = IOBuffer()
        element_help(query; io)
        page = String(take!(io))
        @test all(s -> occursin(s, page), ("field_evaluator", ":standard", ":quadrature"))
    end
    for solver in (GaussianPoissonSolver, GaussianPICPoissonSolver)
        @test solver_option_schema(solver).field_evaluator.default === schema.default
        @test solver_configuration(solver()).field_evaluator === schema.default
        s = solver(; field_evaluator=:quadrature)
        @test solver_configuration(s).field_evaluator === :quadrature
        @test O._solver_field_tag(O._solver_at_type(s, Float32, "test")) === Val(:quadrature)
        @test only(filter(e -> e.name === :field_evaluator, configuration_report(s))).resolved === :quadrature
        for query in (solver, s)
            io = IOBuffer()
            solver_help(query; io)
            page = String(take!(io))
            @test all(x -> occursin(x, page), ("field_evaluator", ":standard", ":quadrature"))
        end
    end
    for f in (make, GaussianPoissonSolver, GaussianPICPoissonSolver), bad in (:auto, "quadrature", false, nothing)
        err = try f(; field_evaluator=bad); nothing catch e; e end
        @test err isa ArgumentError && occursin("field_evaluator", sprint(showerror, err))
    end
    invalid = deepcopy(default)
    params(invalid)[:field_evaluator] = :auto
    @test_throws ArgumentError compile_runtime(invalid)
    @test O._gaussian_field_tag(:quadrature, BigFloat) === Val(:standard)
    @test O._field_name(compile_runtime(O._cross_backend_in_precision(q,BigFloat)).field_evaluator) === :standard
    @test_throws ArgumentError O._gaussian_field_tag(:quadrature, Float16)
    for policy in (CPUThreadsExecutionPolicy(), CUDAExecutionPolicy())
        gpu = policy isa CUDAExecutionPolicy
        if gpu && !(O._HAS_CUDA && O.CUDA.functional())
            @test_skip "CUDA Gaussian selector and artifact continuation require a device"
            continue
        end
        mktempdir() do dir
            path = joinpath(dir,"fields.h5")
            rep = Phase6DRep(map(x -> gpu ? O.CUDA.fill(x,32) : fill(x,32), point)...)
            task = TrackingTask((q,default); policy, artifact=RunArtifact(path; append=true))
            @test getproperty.(configuration_report(task,rep).gaussian_fields, :resolved) == (:quadrature,:standard)
            for i in 1:2
                audit = with_execution_audit(() -> execute!(task,rep;turns=1))
                selected = [r.values.field_evaluator for r in execution_receipts(audit) if r.consumer === :gaussian_field]
                @test selected == [:quadrature, :standard]
            end
            rows = read(TaskOutput(path), :gaussian_fields)
            @test rows.slot == [1,1,2,2]
            @test rows.requested == rows.actual == repeat(["quadrature","standard"],2)
            @test read(TaskOutput(path), :all).gaussian_fields == rows
            # Compare the actual selected kick with an independent scalar
            # integral at this cancellation-sensitive point.
            p = Phase6DRep(map(x -> gpu ? O.CUDA.fill(x,32) : fill(x,32), point)...)
            execute!(TrackingTask((q,); policy), p; turns=1)
            ref = compile_runtime(O._cross_backend_in_precision(q, BigFloat))(BigFloat.(point)...)
            py = first(Array(p.py))
            @test abs(py-ref[4]) <= 10eps(Float64)*abs(ref[4])
            @test abs(standard[4]-ref[4]) <= 10eps(Float64)*abs(ref[4])
            # The two accurate rules can agree after storage. Test actual
            # selection separately on anisotropic inputs beyond the core.
            for method in (:standard, :quadrature)
                flat = GaussianStrongBeamSpec(; ns=1, kbb=1.e-4, beta=(1.,1.),
                    sigma=(.002,.0002), field_evaluator=method)
                p = Phase6DRep(map(x -> gpu ? O.CUDA.fill(x,32) : fill(x,32), point)...)
                execute!(TrackingTask((flat,); policy), p; turns=1)
                expected = compile_runtime(O._cross_backend_in_precision(flat,BigFloat))(BigFloat.(point)...)
                @test abs(first(Array(p.py))-expected[4]) <= 32eps(Float64)*abs(expected[4])
            end
        end
    end
end

@testset "Standard Gaussian forces and covariance derivatives retain core digits" begin
    O = Octopus
    inner, outer = O._near_round_eta_bounds(0.)
    for eta in (inner, (inner+outer)/2, outer, .0003, .005, .01, .085, .1, .199999, .200001),
        r in (1.e-6,.003,.03,.1,.99999,1.00001,3.), (a,b) in ((1.,0.), (0.,1.), (.8,-.6))
        p = (sqrt(1+eta),sqrt(1-eta),a*r,b*r)
        actual = O._gaussian_beambeam_kick_response_principal(1.,p...)
        ref = O._gaussian_beambeam_kick_response_principal(big(1.),BigFloat.(p)...)
        @test gaussian_beambeam_kick(p...) == actual[1:2]
        @test hypot((actual[1:2].-ref[1:2])...) <= 32eps(Float64)*hypot(ref[1:2]...)
        @test maximum(abs,actual[3:5].-ref[3:5]) <= 64eps(Float64)
    end
end

@testset "A live Gaussian restores its slices without writing through a borrowed kernel" begin
    O = Octopus
    k = ThinStrongBeam(O._thin_strong_beam_spec(; kbb=1.e-9, klum=2., beta=(1.,1.), sigma=(.001,.001)))
    make(s) = GaussianStrongBeamSpec(; thin=k, ns=3, sigz=s)
    static = compile_runtime(make(.01))
    policy = CPUThreadsExecutionPolicy(threads=4)
    values = TurnValue([.01,.02,.015,-.01]; name="kernel width", nominal=.01)
    art = RunArtifact(; storage=:memory, append=true)
    task = TrackingTask((make(values),); policy, artifact=art, loss_report=false)
    rep = Phase6DRep((fill(v,32) for v in (1.e-4,0.,1.e-4,0.,.002,0.))...)
    live = only(O._strong_beams_of(O._physics_line(O._runtime_entries(task,rep))))
    @test static.thin === live.thin === k
    centers = copy(live.slice_center)
    k.last_luminosity = 42.
    for (start,n) in ((0,2),(2,1),(3,1))
        k.kbb, k.xo = (start+5)*1.e-9, (start+1)*1.e-6
        before = map(f -> getfield(k,f),fieldnames(typeof(k)))
        if start == 3
            @test_throws ArgumentError execute!(task,rep; turns=n, start_turn=start)
        else
            expected = deepcopy(rep)
            for t in start:(start+n-1)
                execute!(TrackingTask((make(turn_value(values,t)),); policy,loss_report=false),
                         expected; turns=1,start_turn=t)
            end
            execute!(task,rep; turns=n,start_turn=start)
            @test coordinate_arrays(rep) == coordinate_arrays(expected)
            @test live.last_luminosity == last(read(TaskOutput(art),:luminosity; name="strong_beam_1").value) > 0
        end
        @test isequal(map(f -> getfield(k,f),fieldnames(typeof(k))),before)
        @test static.thin.kbb == (start+5)*1.e-9 && k.last_luminosity == 42.
        @test live.slice_center == centers
    end
    close(art.image)
end

@testset "A compiled Gaussian kernel already supplies the only scale" begin
    k = ThinStrongBeam(Octopus._thin_strong_beam_spec(; kbb=1.e-9, beta=(1.,1.), sigma=(.001,.001)))
    for width in (.01, TurnValue([.01,.02];name="length",nominal=.01))
        make() = GaussianStrongBeamSpec(;thin=k, ns=3, sigz=width, name="g")
        g = make()
        set_param!(g,:kbb,5.e-9)
        @test_throws "stored twice" execute!(_sbs_task(g),_sbs_beam(;n=32);turns=2)
        line = with_overrides(Lattice(BeamLine("L",[make()])),"L/g"=>(charge=-1.,npart=1.e11))
        @test_throws "stored twice" execute!(_sbs_task(line),_sbs_beam(;n=32);turns=2)
        @test k.kbb === 1.e-9 && k.klum === 1.
    end
end

@testset "Standard Gaussian tail retains the inverse length scale" begin
    f(s) = gaussian_beambeam_kick(1.01s,s,10s,10s)
    @test all(isapprox.(1.e153 .* f(1.e153), f(1.); rtol=32eps(Float64),atol=0.))
    for e in (.0003,.005,.024999,.025001), q in (6.,7.,8.,32.,5000.)
        p = (sqrt(1+e),sqrt(1-e),.8sqrt(2q),-.6sqrt(2q))
        r = Octopus._gaussian_beambeam_kick_response_principal(1.,p...)
        ref = Octopus._gaussian_beambeam_kick_response_principal(big(1.),BigFloat.(p)...)
        @test maximum(abs,r[1:2].-ref[1:2]) < 32eps(Float64)
        @test maximum(abs,r[3:5].-ref[3:5]) < 256eps(Float64)
    end
end

@testset "Standard Gaussian blend differentiates both weights" begin
    O = Octopus
    rule = O._gaussian_legendre_rule(2)
    ref = O._gaussian_legendre_rule(32)
    function scalar(p)
        x, y, l, m = p
        v, d = (l+m)/2, (l-m)/2
        q, e = (x*x+y*y)/(2v), d/v
        integral(nodes) = sum(nodes) do (t,w)
            a, b = v+d*t, v-d*t
            w*(v*exp(-t*(x*x/a+y*y/b)/2)/sqrt(a*b)-1)/t
        end
        S(t) = (t=clamp(t,0,1); t^3*(10-15t+6t^2))
        w = 1-(1-S(10*(e-.2)))*(1-S((q-6)/2))
        -log(v)+(1-w)*integral(rule)+w*integral(ref)
    end
    for (eta,q) in ((.25,1.),(.005,7.),(.25,7.),(.24,6.7))
        p = [sqrt(2q)*.8,-sqrt(2q)*.6,1+eta,1-eta]
        expected = ForwardDiff.gradient(scalar,p).*[-1,-1,2,2]
        x,y,l,m = p
        k = O._standard_core(1.,sqrt(l),sqrt(m),x,y,1.,eta,O._elliptic_gaussian_kick_principal,rule)
        @test maximum(abs,collect(k[1:4]).-expected) < 2e-13
    end
end

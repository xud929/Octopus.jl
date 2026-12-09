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

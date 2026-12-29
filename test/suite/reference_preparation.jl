# Reference preparation: stage 6 of the API migration (docs/design/api_reference_and_task_interfaces.md, "Stage
# 6 Reuse TurnModulated for reference-aware preparation", coordinator rulings 36-43). The RF cavities store their
# physical inputs and derive the normalized triple at compile (ruling 36); the physical-input form takes its
# reference from the executing beam or the compile context (ruling 42); the reference chain is validated on the
# compiled values; the ramp's run check reads the stored input. Every helper carries the `_rp_` prefix.

_rp_msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
# Two compiled elements field by field (`isequal`, so a NaN survey slot equals itself), the tracking method
# object left out. Each independent compile allocates its own host cell.
_rp_fieldequal(a, b) = typeof(a) === typeof(b) &&
    all(f -> (x = getfield(a, f); y = getfield(b, f); x isa Octopus.AbstractTrackingMethod || isequal(x, y)),
        fieldnames(typeof(a)))
function _rp_fieldequal(a::TurnModulated,b::TurnModulated)
    return typeof(a) === typeof(b) && _rp_fieldequal(a.base,b.base) &&
           _rp_fieldequal(a.inner,b.inner) && _rp_fieldequal(a.dependence.value,b.dependence.value) &&
           isequal(a.dependence.local_ref,b.dependence.local_ref)
end
# The compiled cavities of a task's line in line order, through the frame wrappers and the turn-modulation
# wrapper (its nominal), read from the task's compile cache (`_runtime_entries` without a representation).
function _rp_compiled_cavities(task)
    out = Any[]
    for e in Octopus._runtime_entries(task)
        e isa Octopus.PhysicsEntry && _rp_collect_cavities!(out, e.element)
    end
    return out
end
function _rp_collect_cavities!(out, op)
    if op isa Union{Octopus.ThinRFCavity,Octopus.ThinAcceleratingCavity}
        push!(out, op)
    elseif op isa Octopus.TurnModulated
        _rp_collect_cavities!(out, op.base)
    elseif op isa Union{Octopus.MisalignedElement,Octopus.RefTilted}
        _rp_collect_cavities!(out, op.inner)
    elseif op isa Octopus.CompositeLine
        foreach(o -> _rp_collect_cavities!(out, o), op.ops)
    end
    return out
end
_rp_arrays(b) = map(a -> Array(a), coordinate_arrays(b))
const _RP_CPU = CPUThreadsExecutionPolicy(threads=1)
# A beam drawn from a fixed seed: two calls with one `rng_id` draw the same coordinates.
function _rp_beam(T, ref; n=16, rng_id=61001)
    set_global_rng!(seed=123456789, method=:philox)
    return Beam(n, _RP_CPU, T; reference=ref, npart=1.0e10, emit=(1.0e-4, 5.0e-5, 1.0e-2) .^ 2, rng_id=rng_id)
end
# The one cavity of a lattice read back from its snapshot text.
function _rp_read_cavity(lat)
    m = parse_machine(machine_toml(Machine(lat)))
    back = m[Symbol(lat.name)]
    return getfield(only(e for e in line_entries(back.line)
                         if Octopus.kind(getfield(e, :spec)) in (:thin_rf_cavity, :thin_accelerating_cavity)), :spec)
end

@testset "Reference preparation: the voltage route stores its physical inputs and compiles the strength-built element bit for bit, both kinds, both precisions" begin
    P = PMASS_EV
    b, g = reference_beta_gamma(275.0e9, P)
    s = rf_strength(; voltage=12.0e6, e0=275.0e9, charge=1, beta0=b)
    ref = ReferenceParticle(:proton; E0=275.0e9)
    rf_keys = [:frequency, :phase, :L, :tracking_method]
    # (a) the stored form: the voltage route keeps its four inputs as given and no derived number; the strength
    #     route is what it was
    L = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=P, phase=0.3, L=0.5)
    @test sort(collect(keys(params(L))); by=string) == sort(vcat(rf_keys, [:voltage, :e0, :mc2, :charge]); by=string)
    @test params(L)[:voltage] === 12.0e6 && params(L)[:e0] === 275.0e9 && params(L)[:mc2] === P && params(L)[:charge] === 1
    N = ThinRFCavitySpec(400.8e6; strength=s, gamma0=g, phase=0.3, L=0.5)
    @test sort(collect(keys(params(N))); by=string) == sort(vcat(rf_keys, [:strength, :gamma0]); by=string)
    @test _rp_fieldequal(compile_runtime(L), compile_runtime(N))
    # (b) every spelling of the voltage route against the strength-built twin built from the same numbers
    R = ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=ref, phase=0.3, L=0.5)
    @test params(R)[:e0] === ref.E0 && params(R)[:mc2] === ref.mc2 && params(R)[:charge] === ref.charge
    @test _rp_fieldequal(compile_runtime(R), compile_runtime(N))
    C3 = ThinRFCavitySpec(400.8e6; voltage=1.1e6, e0=275.0e9, mc2=P, charge=3)
    @test params(C3)[:charge] === 3 && _rp_fieldequal(compile_runtime(C3),
        compile_runtime(ThinRFCavitySpec(400.8e6; strength=rf_strength(; voltage=1.1e6, e0=275.0e9, charge=3, beta0=b),
                                         gamma0=g)))
    refe = ReferenceParticle(:electron; p0c=10.0e9)
    be, ge = reference_beta_gamma(refe)
    @test _rp_fieldequal(compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=refe)),
                         compile_runtime(ThinRFCavitySpec(400.8e6; strength=rf_strength(; voltage=12.0e6, e0=refe.E0, charge=-1, beta0=be),
                                                          gamma0=ge)))
    H = ThinRFCavitySpec(; harmon=360, voltage=12.0e6, reference=ref)
    @test !hasparam(H, :frequency) && params(H)[:harmon] == 360 &&
          _rp_fieldequal(compile_runtime(H), compile_runtime(ThinRFCavitySpec(; harmon=360, strength=s, gamma0=g)))
    # (c) the typed Float32 form keeps the inputs at the precision they were given in: the compiled cavity is the
    #     Float32 rounding of the Float64 derivation, as the strength-built twin's is
    F = ThinRFCavitySpec{Float32}(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=P, phase=0.3, L=0.5)
    @test numeric_type(F) === Float32 && params(F)[:mc2] === P && params(F)[:voltage] === 12.0e6 && params(F)[:phase] === 0.3f0
    @test compile_runtime(F) isa Octopus.ThinRFCavity{Symplectic6DMap,Float32}
    @test _rp_fieldequal(compile_runtime(F), compile_runtime(ThinRFCavitySpec{Float32}(400.8e6; strength=s, gamma0=g, phase=0.3, L=0.5)))
    @test compile_runtime(F).strength === Float32(s) && compile_runtime(F).beta0 === Float32(b) && compile_runtime(F).gamma0 === Float32(g)
    @test _rp_fieldequal(compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=P, phase=0.3, L=0.5, numeric_type=Float32)),
                         compile_runtime(F))
    # (d) the untyped form given Float32 inputs derives in Float32, as it did, and compiles in Float64
    P32 = Float32(P)
    U = ThinRFCavitySpec(197.0f6; voltage=1.0f6, e0=275.0f9, mc2=P32, phase=0.3f0)
    b32, g32 = reference_beta_gamma(275.0f9, P32)
    s32 = rf_strength(; voltage=1.0f6, e0=275.0f9, charge=1, beta0=b32)
    @test params(U)[:voltage] === 1.0f6 && numeric_type(U) === Float64
    @test _rp_fieldequal(compile_runtime(U), compile_runtime(ThinRFCavitySpec(197.0f6; strength=s32, gamma0=g32, phase=0.3f0)))
    @test compile_runtime(U).strength === Float64(s32) && compile_runtime(U).beta0 === Float64(b32)
    # (e) the accelerating kind, the same rule
    A = ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, e0=1.0e9, mc2=EMASS_EV)
    ba, ga = reference_beta_gamma(1.0e9, EMASS_EV)
    @test sort(collect(keys(params(A))); by=string) == sort([:frequency, :voltage, :e0, :mc2, :charge, :phase, :L, :tracking_method]; by=string)
    @test _rp_fieldequal(compile_runtime(A), compile_runtime(ThinAcceleratingCavitySpec(1.3e9;
        strength=rf_strength(; voltage=25.0e6, e0=1.0e9, charge=1, beta0=ba), gamma0=ga)))
    A32 = ThinAcceleratingCavitySpec{Float32}(1.3e9; reference=ReferenceParticle(:proton; E0=2.5e9), voltage=1.0e8)
    @test numeric_type(A32) === Float32 && params(A32)[:e0] === 2.5e9 &&
          compile_runtime(A32) isa Octopus.ThinAcceleratingCavity{NonSymplectic6DMap,Float32}
    # (f) a knob-built reference: the stored input is the knob's expression, and the compile follows the knob,
    #     equal to the literal spelling at every value
    @knob rp6a.E0 = 275.0e9
    refk = ReferenceParticle(:proton; E0=@knob_expr(rp6a.E0))
    K = ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=refk, phase=0.3, L=0.5)
    @test params(K)[:e0] isa Octopus.AbstractKnobExpression && params(K)[:mc2] === P && !hasparam(K, :beta0) && !hasparam(K, :strength)
    @test _rp_fieldequal(compile_runtime(K), compile_runtime(N))
    set_knob!("rp6a.E0", 300.0e9)
    @test _rp_fieldequal(compile_runtime(K), compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=300.0e9, mc2=P, phase=0.3, L=0.5)))
    set_knob!("rp6a.E0", 275.0e9)
    Kf = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=@knob_expr(rp6a.E0), mc2=P)
    @test params(Kf)[:e0] == KnobRef(Symbol("rp6a.E0")) &&
          _rp_fieldequal(compile_runtime(Kf), compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=P)))
    @test _rp_fieldequal(compile_runtime(ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=refk)),
                         compile_runtime(ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ref)))
    # (g) the voltage route's refusals, by name, as before
    @test occursin("not both", _rp_msg(() -> ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=P, strength=s)))
    @test occursin("not a mix", _rp_msg(() -> ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=P, gamma0=g)))
    @test occursin("given beside `reference`", _rp_msg(() -> ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=ref, e0=275.0e9)))
    @test occursin("given without `voltage`", _rp_msg(() -> ThinRFCavitySpec(400.8e6; strength=s, gamma0=g, e0=275.0e9)))
    # (h) the keyword rebuild from the stored parameters round-trips both kinds
    @test _rp_fieldequal(compile_runtime(ThinRFCavitySpec(; params(L)...)), compile_runtime(L))
    @test _rp_fieldequal(compile_runtime(ThinRFCavitySpec{Float32}(; params(F)...)), compile_runtime(F))
    @test _rp_fieldequal(compile_runtime(ThinAcceleratingCavitySpec(; params(A)...)), compile_runtime(A))
end

@testset "Reference preparation: the physical-input form takes its reference from the compile context or the executing beam, is refused by name without either, and admits no silent precedence" begin
    ref = ReferenceParticle(:proton; E0=275.0e9)
    refe = ReferenceParticle(:electron; E0=10.0e9)
    b, g = reference_beta_gamma(ref)
    s = rf_strength(; voltage=12.0e6, e0=ref.E0, charge=ref.charge, beta0=b)
    S = ThinRFCavitySpec(400.8e6; voltage=12.0e6, phase=0.3)
    @test sort(collect(keys(params(S))); by=string) ==
          sort([:frequency, :voltage, :phase, :L, :tracking_method]; by=string)
    # (a) no context: refused by name, naming both contexts
    m = _rp_msg(() -> compile_runtime(S))
    @test occursin("physical-input", m) && occursin("compile_runtime(spec; reference = ", m) && occursin("executing beam", m)
    # (b) the compile context: the reference-built element, bit for bit, on each reference, both kinds, the typed form
    @test _rp_fieldequal(compile_runtime(S; reference=ref), compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=ref, phase=0.3)))
    @test _rp_fieldequal(compile_runtime(S; reference=refe), compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=refe, phase=0.3)))
    S32 = ThinRFCavitySpec{Float32}(400.8e6; voltage=12.0e6)
    @test _rp_fieldequal(compile_runtime(S32; reference=ref), compile_runtime(ThinRFCavitySpec{Float32}(400.8e6; voltage=12.0e6, reference=ref)))
    SA = ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8)
    @test occursin("physical-input", _rp_msg(() -> compile_runtime(SA)))
    @test _rp_fieldequal(compile_runtime(SA; reference=ref), compile_runtime(ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ref)))
    @test _rp_fieldequal(compile_runtime(S, Symplectic6DMap(); reference=refe), compile_runtime(S; reference=refe))
    # (c) no silent precedence: a cavity that declares its reference refuses the context keyword, `charge` alone is
    #     refused by name, and a knob-given context is refused (the context is a number the executing beam holds)
    @test occursin("declares its own reference", _rp_msg(() -> compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=ref); reference=ref)))
    @test occursin("declares its own reference", _rp_msg(() -> compile_runtime(ThinRFCavitySpec(400.8e6; strength=s, gamma0=g); reference=ref)))
    @test occursin("declares its own reference", _rp_msg(() -> compile_runtime(ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ref); reference=ref)))
    mc = _rp_msg(() -> ThinRFCavitySpec(400.8e6; voltage=12.0e6, charge=2))
    @test occursin("`charge`", mc) && occursin("`e0`", mc) && occursin("`mc2`", mc) && occursin("executing beam", mc)
    @knob rp6b.E0 = 275.0e9
    @test occursin("numeric", _rp_msg(() -> compile_runtime(S; reference=ReferenceParticle(:proton; E0=@knob_expr(rp6b.E0)))))
    @test occursin("ReferenceParticle", _rp_msg(() -> compile_runtime(S; reference=275.0e9)))
    # (d) the executing beam supplies the context: the physical-input line tracks the reference-built line's
    #     coordinates on each reference and in each precision
    for (T, r) in ((Float64, ref), (Float64, refe), (Float32, ref))
        cav = T === Float64 ? S : S32
        lit = T === Float64 ? ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=r, phase=0.3) :
                              ThinRFCavitySpec{Float32}(400.8e6; voltage=12.0e6, reference=r)
        line(c) = (DriftSpec{T}(L=10.0), c, DriftSpec{T}(L=5.0))
        b1 = _rp_beam(T, r)
        b2 = _rp_beam(T, r)
        execute!(TrackingTask(line(cav); policy=_RP_CPU, loss_report=false), b1; turns=3)
        execute!(TrackingTask(line(lit); policy=_RP_CPU, loss_report=false), b2; turns=3)
        @test _rp_arrays(b1) == _rp_arrays(b2) && all(all(isfinite, a) for a in _rp_arrays(b1))
    end
    # (e) one task, beams of two references: the line recompiles for the other reference and follows it; a beam
    #     without a reference is refused by name
    task = TrackingTask((DriftSpec(L=10.0), S); policy=_RP_CPU, loss_report=false)
    twin(r) = TrackingTask((DriftSpec(L=10.0), ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=r, phase=0.3)); policy=_RP_CPU, loss_report=false)
    bp, bp2 = _rp_beam(Float64, ref), _rp_beam(Float64, ref)
    execute!(task, bp; turns=1); execute!(twin(ref), bp2; turns=1)
    c1 = task.runtime_entries_cache[]
    @test _rp_arrays(bp) == _rp_arrays(bp2)
    be1, be2 = _rp_beam(Float64, refe), _rp_beam(Float64, refe)
    execute!(task, be1; turns=1); execute!(twin(refe), be2; turns=1)
    @test _rp_arrays(be1) == _rp_arrays(be2) && task.runtime_entries_cache[] !== c1
    execute!(task, bp; turns=1); execute!(twin(ref), bp2; turns=1)     # back on the first reference: recompiled again
    @test _rp_arrays(bp) == _rp_arrays(bp2)
    bare = Beam(Phase6DRep((Float64[1.0e-4 * sin(0.7 * i + k) for i in 1:8] for k in 1:6)...), CPUThreadsBackend)
    mb = _rp_msg(() -> execute!(task, bare; turns=1))
    @test occursin("physical-input", mb) && occursin("no reference", mb) && task.next_turn[] == 3
    # (f) a strong-strong task: each line's physical-input cavity compiles on its own beam's reference
    solver = GaussianPoissonSolver{Float64}(; slicing=LongitudinalSlicing(nslices=1))
    ip = StrongStrongCollision(:rp6b; poisson_solver=solver)
    lit1 = ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=ref, phase=0.3)
    lit2 = ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=refe, phase=0.3)
    beams() = (_rp_beam(Float64, ref; n=17, rng_id=61011), _rp_beam(Float64, refe; n=23, rng_id=61012))
    p1, p2 = beams()
    l1, l2 = beams()
    execute!(StrongStrongTask((DriftSpec(L=1.0), S, ip), (ip, S); policy=_RP_CPU), p1, p2; turns=2)
    execute!(StrongStrongTask((DriftSpec(L=1.0), lit1, ip), (ip, lit2); policy=_RP_CPU), l1, l2; turns=2)
    @test _rp_arrays(p1) == _rp_arrays(l1) && _rp_arrays(p2) == _rp_arrays(l2)
    @test all(all(isfinite, a) for a in _rp_arrays(p1)) && all(all(isfinite, a) for a in _rp_arrays(p2))
end

@testset "Reference preparation: the reference chain is validated on the compiled values, so knob-built cavities compose and a broken chain is still refused by name" begin
    @knob rp6c.E0 = 2.5e9
    ref = ReferenceParticle(:proton; E0=@knob_expr(rp6c.E0))
    two(T) = (DriftSpec{T}(L=100.0),
              ThinRFCavitySpec{T}(; harmon=1, voltage=2.0e5, reference=ref, phase=WhiteNoise(T(1.0e-5); rng_id=61021)),
              ThinRFCavitySpec{T}(; harmon=2, voltage=2.0e5, reference=ref, phase=WhiteNoise(T(2.0e-5); rng_id=61022)))
    # (a) two knob-built ring cavities (the ramp instrument's `two_noise` shape) compile through a task in both
    #     precisions: the chain reads the compiled gamma0 and the harmon frequencies resolve against the arc
    for T in (Float64, Float32)
        set_knob!("rp6c.E0", 2.5e9)
        task = TrackingTask(two(T); policy=_RP_CPU, loss_report=false)
        cavs = _rp_compiled_cavities(task)
        @test length(cavs) == 2 && cavs[1].gamma0 === cavs[2].gamma0 === T(2.5e9 / PMASS_EV)
        @test cavs[1].k === T(2 * pi * 1 * cavs[1].beta0 / 100.0) && cavs[2].k === T(2 * pi * 2 * cavs[2].beta0 / 100.0)
        b = _rp_beam(T, ReferenceParticle(:proton; E0=2.5e9))
        execute!(task, b; turns=2)
        @test all(all(isfinite, a) for a in _rp_arrays(b))
    end
    # (b) the knob moves the whole chain
    set_knob!("rp6c.E0", 3.0e9)
    cavs = _rp_compiled_cavities(TrackingTask(two(Float64); policy=_RP_CPU, loss_report=false))
    @test cavs[1].gamma0 === cavs[2].gamma0 === 3.0e9 / PMASS_EV
    set_knob!("rp6c.E0", 2.5e9)
    # (c) a broken chain is refused by name with the compiled numbers: an accelerating cavity followed by a ring
    #     cavity on the entry reference, literal or knob-built; one on the exit reference composes
    entry = ReferenceParticle(:proton; E0=2.5e9)
    acc = ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=entry)
    compile(elems) = _rp_msg(() -> Octopus._runtime_entries(TrackingTask(elems; policy=_RP_CPU, loss_report=false)))
    m = compile((acc, DriftSpec(L=1.0), ThinRFCavitySpec(1.3e9; voltage=1.0e5, reference=entry)))
    @test occursin("cavity reference chain broken", m) && occursin("ring cavity", m) && occursin("gamma0 = $(entry.gamma0)", m)
    mk = compile((acc, DriftSpec(L=1.0), ThinRFCavitySpec(1.3e9; voltage=1.0e5, reference=ref)))
    @test occursin("cavity reference chain broken", mk) && !occursin("cannot be converted to a number eagerly", mk)
    g1 = compile_runtime(acc).gamma1
    @test compile((acc, DriftSpec(L=1.0), ThinRFCavitySpec(1.3e9; voltage=1.0e5, reference=ReferenceParticle(:proton; E0=g1 * PMASS_EV)))) == "ACCEPTED"
    @test compile((acc, DriftSpec(L=1.0), ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ReferenceParticle(:proton; E0=g1 * PMASS_EV)))) == "ACCEPTED"
    @test occursin("accelerating cavity", compile((acc, DriftSpec(L=1.0), acc)))
    # (d) review lead R6-4 (the pair-5+6 correction batch): a physical-input ACCELERATING cavity downstream of
    #     an accelerating cavity is re-prepared from the preceding exit reference by the ordered walk (the
    #     design's "a downstream operation uses the preceding exit reference"), as a physical-input ring
    #     cavity was: it compiles as the literal-exit twin bit for bit and the chain composes (measured
    #     before the fix: refused, "it declares gamma0 = 2.664472308367128" -- the beam's entry gamma --
    #     "Renormalize the cavity to the local reference")
    exit_ref = ReferenceParticle(:proton; E0=g1 * PMASS_EV)
    phys_acc = ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8)
    function cavities_of(task)
        out = Any[]
        for e in task.runtime_entries_cache[][1]
            e isa Octopus.PhysicsEntry && _rp_collect_cavities!(out, e.element)
        end
        return out
    end
    task_p = TrackingTask((acc, DriftSpec(L=1.0), phys_acc); policy=_RP_CPU, loss_report=false)
    bP = _rp_beam(Float64, entry)
    mP = _rp_msg(() -> execute!(task_p, bP; turns=1))
    @test mP == "ACCEPTED"
    if mP == "ACCEPTED"
        twin = TrackingTask((acc, DriftSpec(L=1.0), ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=exit_ref)); policy=_RP_CPU, loss_report=false)
        bT = _rp_beam(Float64, entry)
        execute!(twin, bT; turns=1)
        second = compile_runtime(phys_acc; reference=exit_ref)
        @test _rp_arrays(bP) == _rp_arrays(bT) && all(all(isfinite, a) for a in _rp_arrays(bP))
        @test bP.reference.E0 == bT.reference.E0 == second.gamma1 * PMASS_EV && bP.construction_reference === entry
        cp, ct = cavities_of(task_p), cavities_of(twin)
        @test length(cp) == 2 && _rp_fieldequal(cp[2], ct[2]) && _rp_fieldequal(cp[2], second) && cp[2].gamma0 === second.gamma0
        @test _rp_fieldequal(cp[1], compile_runtime(acc))
    end
    # a physical-input ring cavity downstream, the case that held already (the control), and the physical-input
    # accelerating cavity FIRST compiles at the beam's entry reference, which is the chain's start
    @test _rp_msg(() -> execute!(TrackingTask((acc, DriftSpec(L=1.0), ThinRFCavitySpec(1.3e9; voltage=1.0e5)); policy=_RP_CPU, loss_report=false), _rp_beam(Float64, entry); turns=1)) == "ACCEPTED"
    bF = _rp_beam(Float64, entry)
    @test _rp_msg(() -> execute!(TrackingTask((phys_acc, DriftSpec(L=1.0), ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=exit_ref)); policy=_RP_CPU, loss_report=false), bF; turns=1)) == "ACCEPTED"
    @test bF.reference.E0 == second.gamma1 * PMASS_EV
    # the chain validator's remedy names the physical-input form when the broken cavity is one (the message
    # helper, both readings)
    mphys = Octopus._reference_chain_break_message(:accelerating, 1.0, 2, 2, 2.664472308367128, 2.771051200701813, 0.0, true)
    mlit = Octopus._reference_chain_break_message(:ring, 1.0, 2, 2, 2.664472308367128, 2.771051200701813, 0.0, false)
    @test occursin("cavity reference chain broken at the accelerating cavity at s = 1.0", mphys) &&
          occursin("physical-input form", mphys) && occursin("reference in scope", mphys) && !occursin("Renormalize", mphys)
    @test occursin("cavity reference chain broken at the ring cavity at s = 1.0", mlit) && occursin("Renormalize the cavity", mlit) &&
          !occursin("physical-input", mlit)
end

@testset "Reference preparation: the snapshot round trip of a voltage-built cavity reproduces its compiled element, the typed Float32 form and the knob-built reference included" begin
    @knob rp6d.E0 = 2.5e9
    refk = ReferenceParticle(:proton; E0=@knob_expr(rp6d.E0))
    ref = ReferenceParticle(:proton; E0=2.5e9)
    specs = (ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref),
             ThinRFCavitySpec{Float32}(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref),
             ThinRFCavitySpec{Float32}(400.0e6; voltage=2.0e5, reference=refk, phase=WhiteNoise(1.0f-5; rng_id=61031)),
             ThinAcceleratingCavitySpec{Float32}(1.3e9; voltage=1.0e8, reference=ref),
             ThinRFCavitySpec(400.0e6; voltage=2.0e5, phase=0.1),
             ThinRFCavitySpec(400.0e6; strength=1.0e-3, gamma0=ref.gamma0),
             # Review lead R6-2 (the pair-5+6 correction batch): the inputs given in Float32 -- the untyped
             # all-Float32 call (a Float64 element deriving in Float32) and the typed {Float32} form with
             # Float32 inputs -- round-trip at their own precision through the codec's typed-value form, so
             # the read-back element compiles bit for bit (measured before the fix: strength
             # 3.636384917626856e-6 compiled, 3.6363847953249566e-6 read back, the inputs read as Float64)
             ThinRFCavitySpec(197.0f6; voltage=1.0f6, e0=275.0f9, mc2=Float32(PMASS_EV), phase=0.3f0),
             ThinRFCavitySpec{Float32}(400.8f6; voltage=1.0f6, e0=275.0f9, mc2=Float32(PMASS_EV)),
             # (the accelerating kind on the same Float32 inputs; until the API cleanup an all-Float32 accelerating
             # cavity at gamma 2.66 was refused at construction by the removed pair check, residual one Float32 eps)
             ThinAcceleratingCavitySpec{Float32}(1.3f9; voltage=1.0f6, e0=275.0f9, mc2=Float32(PMASS_EV)),
             ThinRFCavitySpec(197.0f6; voltage=1.0f6, e0=275.0e9, mc2=Float32(PMASS_EV)))
    for (i, spec) in enumerate(specs)
        knobbed = Octopus._has_knob_parameters(spec)
        T = numeric_type(spec)
        lat = knobbed ? Lattice(BeamLine("RP6D$(i)", DriftSpec{T}(L=1.0), spec); knob_root=:rp6d, eltype=T) :
                        Lattice(BeamLine("RP6D$(i)", DriftSpec{T}(L=1.0), spec); eltype=T)
        rspec = _rp_read_cavity(lat)
        @test sort(collect(keys(params(rspec))); by=string) == sort(collect(keys(params(spec))); by=string)
        for key in (:voltage, :e0, :mc2, :charge, :gamma0)
            hasparam(spec, key) && @test params(rspec)[key] === params(spec)[key]
        end
        if hasparam(spec, :e0) || hasparam(spec, :strength)
            @test _rp_fieldequal(compile_runtime(rspec), compile_runtime(spec))
            if Octopus._has_turn_value(spec)
                @test params(spec)[:phase] == params(rspec)[:phase]
                @test params(spec)[:phase] !== params(rspec)[:phase]
                function refreshed(s,n)
                    task = TrackingTask((s,))
                    Octopus._runtime_entries(task)
                    plan = Octopus._turn_plan(task)
                    Octopus._refresh_plan!(plan,nothing,n)
                    return only(plan.bindings).cell.value
                end
                @test all(n -> _rp_fieldequal(refreshed(spec,n),refreshed(rspec,n)),0:3)
            end
        else
            @test _rp_fieldequal(compile_runtime(rspec; reference=ref), compile_runtime(spec; reference=ref))
        end
    end
    # the text names the inputs of the voltage route, not derived numbers
    text = machine_toml(Machine(Lattice(BeamLine("RP6DT", specs[2]); eltype=Float32)))
    @test occursin("voltage = 200000.0", text) && occursin("e0 = 2.5e9", text) && occursin("mc2 = ", text) &&
          occursin("charge = 1.0", text) && !occursin("beta0 = ", text) && !occursin("strength = ", text)
    @test !occursin("{ type = \"Float", text)       # Float64 inputs print as plain floats, as before (R6-2)
    # a Float32 input is written in the typed-value form and nothing else of the table changes
    text32 = machine_toml(Machine(Lattice(BeamLine("RP6DU", specs[7]))))
    @test occursin("voltage = { type = \"Float32\", value = 1.0e6 }", text32) &&
          occursin("e0 = { type = \"Float32\", value = $(Float64(275.0f9)) }", text32) &&
          occursin("mc2 = { type = \"Float32\", value = $(Float64(Float32(PMASS_EV))) }", text32) &&
          occursin("charge = 1\n", text32)
    # ... and so are the untyped element's other Float32 literals, which the Float64 element's reader would
    # otherwise widen (they decide the storage type of the Float32-derived cavity's numbers)
    @test occursin("frequency = { type = \"Float32\", value = 1.97e8 }", text32) &&
          occursin("phase = { type = \"Float32\", value = 0.30000001192092896 }", text32) &&
          occursin("L = { type = \"Float32\", value = 0.0 }", text32)
    # the mixed spelling (specs[10]): the one Float64 input stays plain beside the typed ones, and the
    # constructor's Float64 frequency prints plain
    textm = machine_toml(Machine(Lattice(BeamLine("RP6DM", specs[10]))))
    @test occursin("e0 = 2.75e11\n", textm) && occursin("voltage = { type = \"Float32\"", textm) && occursin("frequency = 1.97e8\n", textm)
    # the typed {Float32} form with Float32 inputs (specs[8]) in a Float32 lattice: the inputs typed (the reader's
    # rule for them is Float64), the other floats plain (the element's own type recovers them)
    text8 = machine_toml(Machine(Lattice(BeamLine("RP6DF", specs[8]); eltype=Float32)))
    @test occursin("voltage = { type = \"Float32\", value = 1.0e6 }", text8) && occursin("frequency = 4.008e8\n", text8) &&
          occursin("numeric_type = \"Float32\"", text8)
    # a typed-value form naming a non-float type, or carrying a non-number, is refused by name; on an ordinary key
    # it reads back in the type it names
    @test occursin("typed-value form", _rp_msg(() -> parse_machine(replace(text32, "{ type = \"Float32\", value = 1.0e6 }" => "{ type = \"Int\", value = 1 }"))))
    @test occursin("typed-value form", _rp_msg(() -> parse_machine(replace(text32, "{ type = \"Float32\", value = 1.0e6 }" => "{ type = \"Float32\", value = \"x\" }"))))
    pu = params(_rp_read_cavity(Lattice(BeamLine("RP6DP", specs[7]))))
    @test pu[:phase] === 0.3f0 && pu[:frequency] === 197.0f6 && pu[:L] === 0.0f0 && pu[:voltage] === 1.0f6
end

@testset "Reference preparation: physical and declared voltage routes agree with a programmed magnet" begin
    @knob rp6e.E0 = 2.5e9
    ref = ReferenceParticle(:proton; E0=@knob_expr(rp6e.E0))
    program = [2.5e9 + 1.0e5 * i for i in 0:3]
    b0, g0 = reference_beta_gamma(2.5e9, PMASS_EV)
    function run(cavs...; turns=2)
        @knob rp6e.E0 = TurnProgram(program)
        b = _rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9))
        task = TrackingTask((DriftSpec(L=100.0), cavs...); reference_program=ref,
                            policy=_RP_CPU, loss_report=false)
        audit = ExecutionAudit()
        m = Ref("")
        with_execution_audit(audit) do
            m[] = _rp_msg(() -> execute!(task, b; turns=turns))
        end
        return m[], b, audit
    end
    @test run(ThinRFCavitySpec(; harmon=1, voltage=2.0e5, reference=ref))[1] == "ACCEPTED"
    m = run(ThinRFCavitySpec(; harmon=1, voltage=2.0e5, reference=ReferenceParticle(:proton; E0=2.5e9)))[1]
    @test occursin("e0 = 2.5e9", m) && occursin("plain number", m) && occursin("reference = ref", m)
    m2 = run(ThinRFCavitySpec(; harmon=1, strength=1.0e-4, gamma0=g0))[1]
    @test occursin("gamma0 = $(g0)", m2) && occursin("plain number", m2)
    # The physical-input form beside a ramp (ruling 42 with ruling 37): prepared from the program's record on
    # the prepared route, so its coordinates are the knob-built cavity's bit for bit and the beam's reference
    # moves to the program's record for the next turn; the receipt names the route and counts it.
    mK, bK, _ = run(ThinRFCavitySpec(; harmon=1, voltage=2.0e5, reference=ref))
    mP, bP, aP = run(ThinRFCavitySpec(; harmon=1, voltage=2.0e5))
    @test mK == "ACCEPTED" && mP == "ACCEPTED" && _rp_arrays(bP) == _rp_arrays(bK) && bP.reference.E0 == program[3]
    rP = only(r for r in execution_receipts(aP) if r.consumer === :turn_values).values
    @test rP.recompiles == 0 && length(rP.realisers) == 1 && rP.fills == 2
    function magnet(k)
        run(QuadrupoleSpec(; L=0.4, k1=k), ThinRFCavitySpec(; harmon=1, voltage=2.0e5))
    end
    m3, b3, a3 = magnet(@knob_expr(1.0e-3 + (rp6e.E0 - 2.5e9) * 1e-7))
    @test m3 == "ACCEPTED"
    receipt = only(r.values for r in execution_receipts(a3) if r.consumer === :turn_values)
    @test receipt.recompiles == 0 && receipt.fills == 2
    @test any(s -> occursin("quadrupole",s) && occursin("kn",s),receipt.fields)
    @test _rp_arrays(b3) == _rp_arrays(magnet(TurnValue([1e-3,1e-3+1e5*1e-7]; name="gradient"))[2])
    @test _rp_arrays(b3) != _rp_arrays(magnet(1e-3)[2])
end

@testset "Reference preparation: mixed PTC and physical-input thin cavities share a reference program" begin
    O = Octopus
    @knob rp7r.E0 = 2.5e9
    ref = ReferenceParticle(:proton; E0=@knob_expr(rp7r.E0))
    program = [2.5e9 + 1.0e5 * i for i in 0:3]
    function run(elements...; turns=2)
        @knob rp7r.E0 = TurnProgram(program)
        b = _rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9))
        task = TrackingTask((DriftSpec(L=100.0), elements...); reference_program=ref,
                            policy=_RP_CPU, loss_report=false)
        return _rp_msg(() -> execute!(task, b; turns=turns))
    end
    phys() = ThinRFCavitySpec(; harmon=1, voltage=2.0e5)
    onramp() = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, reference=ref)
    # the PTC cavity on the ramp's reference by its voltage route (plan step 7: a plain strength beside a ramp is
    # refused by name since the owner's answer 12 of 2026-12-07; the voltage route's e0 reads the knob)
    ptc() = RFCavitySpec(; L=0.6, frequency=197.0e6, voltage=2.0e5, phase=0.2, nst=2, reference=ref)
    magnet(k1) = QuadrupoleSpec(; L=0.4, k1=k1)
    @test run(magnet(@knob_expr(1.0e-3 + 0 * rp7r.E0)), phys()) == "ACCEPTED"
    @test run(magnet(1.0e-3), phys()) == "ACCEPTED"
    @test run(ptc(), phys()) == "ACCEPTED"
    @test run(ptc(), onramp()) == "ACCEPTED"
    @test occursin("plain number", run(RFCavitySpec(; L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, nst=2,
                                                    gamma0=2.5e9 / PMASS_EV), phys()))
    # (c) The required keys are the ones the run check refuses as plain numbers, per kind and route.
    @test O._ramp_required_keys(ptc()) == (:e0,) && O._ramp_required_keys(onramp()) == (:e0,)
    @test O._ramp_required_keys(RFCavitySpec(; L=0.6, frequency=197.0e6, strength=0.003, nst=2, reference=ref)) == (:gamma0, :strength)
    @test O._ramp_required_keys(CrabCavitySpec(; L=0.6, frequency=197.0e6, strengthX=0.002, nst=2, reference=ref)) == (:gamma0, :strengthX)
    @test O._ramp_required_keys(ThinRFCavitySpec(; harmon=1, strength=1.0e-4, gamma0=3.0)) == (:gamma0, :strength)
    @test O._ramp_required_keys(phys()) == () && O._ramp_required_keys(magnet(1.0e-3)) == () &&
          O._ramp_required_keys(RFCavitySpec(; L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, nst=2)) == (:strength,)
end

@testset "PTC cavities: the voltage route derives the strength at compile and follows a reference_program's energy; a plain strength beside a ramp is refused by name with that remedy (plan step 7, the owner's answer 12)" begin
    # The owner's answer 12 of 2026-12-07 (plan step 6's question 12, unit QE's Q1): a PTC finite-length cavity's
    # plain `strength` is stale under a reference_program as the thin ring cavity's is, but the PTC kinds had no voltage
    # route, so refusing it left no spelling. Now `RFCavitySpec(; voltage, e0, mc2, charge | reference)` and
    # `CrabCavitySpec(; voltageX, voltageY, ...)` store the physical inputs and the compile derives the strengths
    # charge V / (beta0 e0) and the pair by the thin cavity's functions; beside a ramp the voltage route on the
    # ramp's reference recompiles per step, and a plain nonzero strength is refused by name with that remedy. On
    # e3eb90d the voltage keywords were stored unread and the compile asked for `strength` (red at the `isa`
    # lines), and the plain strength on the ramp's reference ran ACCEPTED (red at the "plain number" lines).
    O = Octopus
    V = 2.0e5; E0 = 3.2 * PMASS_EV
    b, g = reference_beta_gamma(E0, PMASS_EV)
    sref = rf_strength(; voltage=V, e0=E0, charge=1, beta0=b)
    ref0 = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=E0)
    compiled(f) = try; f(); catch err; err; end
    same(a, c) = typeof(a) === typeof(c) && all(f -> getfield(a, f) === getfield(c, f), fieldnames(typeof(a)))
    # (1) At a fixed reference the voltage route IS the strength route built from the same numbers, bit for bit
    #     (Float64: the same functions, operands and order as rf_strength and reference_beta_gamma), on every
    #     spelling: flat, reference = ref, and the physical-input voltage under a compile context.
    for (vspec, sspec) in ((RFCavitySpec(L=0.6, frequency=197.0e6, voltage=V, e0=E0, mc2=PMASS_EV, phase=0.2, nst=2),
                            RFCavitySpec(L=0.6, frequency=197.0e6, strength=sref, gamma0=g, phase=0.2, nst=2)),
                           (RFCavitySpec(L=0.6, frequency=197.0e6, voltage=V, reference=ref0, phase=0.2, nst=2),
                            RFCavitySpec(L=0.6, frequency=197.0e6, strength=sref, gamma0=g, phase=0.2, nst=2)),
                           (CrabCavitySpec(L=0.6, frequency=197.0e6, voltageX=V, voltageY=-V / 2, reference=ref0, nst=2),
                            CrabCavitySpec(L=0.6, frequency=197.0e6, strengthX=sref,
                                           strengthY=rf_strength(; voltage=-V / 2, e0=E0, charge=1, beta0=b), gamma0=g, nst=2)))
        a = compiled(() -> compile_runtime(vspec))
        @test a isa Union{O.RFCavity,O.CrabCavity}
        a isa Union{O.RFCavity,O.CrabCavity} && @test same(a, compile_runtime(sspec))
    end
    pin = RFCavitySpec(L=0.6, frequency=197.0e6, voltage=V, phase=0.2, nst=2)       # the physical-input voltage form
    @test O._takes_reference_context(pin) && !O._takes_reference_context(RFCavitySpec(frequency=197.0e6, voltage=V, reference=ref0))
    a = compiled(() -> compile_runtime(pin; reference=ref0))
    @test a isa O.RFCavity
    a isa O.RFCavity && @test same(a, compile_runtime(RFCavitySpec(L=0.6, frequency=197.0e6, voltage=V, reference=ref0, phase=0.2, nst=2)))
    # Float32: the voltage route derives the pair in its inputs' precision and rounds once; the strength route
    # narrows gamma0 to Float32 first (unchanged since plan step 6), so beta0 differs by one Float32 ulp (measured
    # 0.9955885 against 0.99558854) and the strength is the same number
    a32 = compiled(() -> compile_runtime(RFCavitySpec{Float32}(L=0.6, frequency=197.0e6, voltage=V, reference=ref0, nst=2)))
    s32 = compile_runtime(RFCavitySpec{Float32}(L=0.6, frequency=197.0e6, strength=sref, gamma0=g, nst=2))
    @test a32 isa O.RFCavity{<:Any,Float32}
    a32 isa O.RFCavity && @test a32.strength === s32.strength && abs(a32.beta0 - s32.beta0) <= eps(Float32) &&
                                abs(a32.beta0 - Float32(b)) <= eps(Float32) / 2
    # (2) Refused by name before anything is built: two spellings of one kick or of one reference, a half energy,
    #     the other kind's voltage key, charge on the physical-input form; a flexible-form spec storing a mix is
    #     refused at compile by the one stray rule (the override routes' door)
    for (f, needle) in ((() -> RFCavitySpec(frequency=1.0e8, voltage=V, strength=sref, gamma0=g), "not both"),
                        (() -> RFCavitySpec(frequency=1.0e8, voltage=V, gamma0=g), "`gamma0` was given beside `voltage`"),
                        (() -> RFCavitySpec(frequency=1.0e8, voltage=V, e0=E0), "needs both `e0` and `mc2`"),
                        (() -> RFCavitySpec(frequency=1.0e8, strength=sref, gamma0=g, e0=E0), "without `voltage`"),
                        (() -> RFCavitySpec(frequency=1.0e8, voltageX=V, reference=ref0), "not this cavity's voltage key"),
                        (() -> CrabCavitySpec(frequency=1.0e8, voltage=V, reference=ref0), "not this cavity's voltage key"),
                        (() -> RFCavitySpec(frequency=1.0e8, voltage=V, charge=-1), "physical-input form"),
                        (() -> RFCavitySpec(frequency=1.0e8, voltage=V, reference=ref0, e0=E0), "beside `reference`"),
                        (() -> compile_runtime(ElementSpec{:rf_cavity}(; frequency=1.0e8, voltage=V, strength=sref, e0=E0, mc2=PMASS_EV)), "two spellings of one kick"))
        @test occursin(needle, _rp_msg(f))
    end
    # (3) Under a reference_program: the PTC cavity's compiled strength follows the knob's energy as the thin ring
    #     cavity's does (both charge V / (beta0 E0) by the same functions: bit for bit at every program energy), the
    #     line takes the recompile route and runs; a plain strength on the ramp's reference is refused by name
    #     with the voltage remedy, and the remedy as written runs
    @knob rp7v.E0 = 3.0e9                               # set to E0 by `run` and the loop below
    try
        ref = ReferenceParticle(:proton; E0=@knob_expr(rp7v.E0))
        program = [E0 + 1.0e6 * i for i in 0:3]
        ptcv = RFCavitySpec(; L=0.6, frequency=197.0e6, voltage=V, phase=0.2, nst=2, reference=ref)
        thinv = ThinRFCavitySpec(197.0e6; voltage=V, reference=ref)
        strengths = Float64[]
        for E in program
            set_knob!("rp7v.E0", E)
            p = compiled(() -> compile_runtime(ptcv)); t = compile_runtime(thinv)
            @test p isa O.RFCavity && p.strength === t.strength && p.beta0 === t.beta0
            p isa O.RFCavity && push!(strengths, p.strength)
        end
        @test length(strengths) == 4 && allunique(strengths)                       # the energy is read every time
        function run(elements...; turns=2)
            @knob rp7v.E0 = TurnProgram(program)
            bm = _rp_beam(Float64, ReferenceParticle(:proton; E0=E0))
            task = TrackingTask((DriftSpec(L=100.0), elements...); reference_program=ref,
                                policy=_RP_CPU, loss_report=false)
            return _rp_msg(() -> execute!(task, bm; turns=turns)), task, bm
        end
        m, task, bm = run(ptcv)
        @test m == "ACCEPTED"
        m == "ACCEPTED" && @test O._turn_plan(task).fills[] == 2 && all(all(isfinite, x) for x in _rp_arrays(bm))
        @test O._ramp_required_keys(ptcv) == (:e0,)
        for (plain, key) in ((RFCavitySpec(; L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, nst=2, reference=ref), "strength"),
                             (CrabCavitySpec(; L=0.6, frequency=197.0e6, strengthX=0.002, nst=2, reference=ref), "strengthX"))
            mp = run(plain)[1]
            @test occursin("declares $(key) = ", mp) && occursin("plain number", mp) && occursin("reference = ref", mp) &&
                  occursin("voltage", mp)
        end
        @test run(CrabCavitySpec(; L=0.6, frequency=197.0e6, voltageX=V, nst=2, reference=ref))[1] == "ACCEPTED"   # the remedy
        # a given strength is refused zero included, the thin ring cavity's rule (plan step 8, the owner's answer 8 of
        # 2026-12-08; plan step 7 accepted an exact zero here): the testset "PTC cavities: a strength given beside a
        # reference_program is refused zero included ..." below holds the rule on every strength key
        mz = run(CrabCavitySpec(; L=0.6, frequency=197.0e6, strengthX=0.0, nst=2, reference=ref))[1]
        @test occursin("declares strengthX = 0.0", mz) && occursin("plain number", mz)
        # a knob-expression strength reading the ramp's knob is the strength route's accepted spelling, as on the thin cavity
        @test run(RFCavitySpec(; L=0.6, frequency=197.0e6, strength=@knob_expr(1.0e-3 + 0 * rp7v.E0), nst=2, reference=ref))[1] == "ACCEPTED"
        # the physical-input voltage form beside a ramp is refused by name (no route prepares the PTC kinds)
        mpi = run(RFCavitySpec(; L=0.6, frequency=197.0e6, voltage=V, nst=2))[1]
        @test mpi == "ACCEPTED"
    finally
        reset_knobs!()
    end
    # (4) The reference chain reads the voltage route's declared energy: beside a thin ring cavity at another
    #     energy it breaks by name, at the same energy it composes
    chain(e) = _rp_msg(() -> execute!(TrackingTask((ThinRFCavitySpec(197.0e6; voltage=V, reference=ref0), DriftSpec(L=1.0),
                                                    RFCavitySpec(; L=0.6, frequency=197.0e6, voltage=V, e0=e, mc2=PMASS_EV, nst=2));
                                                   policy=_RP_CPU, loss_report=false), _rp_beam(Float64, ref0); turns=1))
    @test chain(E0) == "ACCEPTED"
    @test occursin("reference chain broken", chain(1.5 * E0))
end
if _lane_gate("Reference preparation: the effectiveness contract decides the four physical inputs and the normalized triple of both cavity kinds")
@testset "Reference preparation: the effectiveness contract decides the four physical inputs and the normalized triple of both cavity kinds" begin
    r = validate(ElementParameterEffectivenessContract())
    @test r.passed
    for k in ("thin_rf_cavity", "thin_accelerating_cavity"), p in ("voltage", "e0", "mc2", "charge", "strength", "gamma0")
        name = "$(k).$(p)"
        @test haskey(r.metrics[:deviations], name) && r.metrics[:deviations][name] > 0.0
        @test !(name in r.metrics[:rejected_names]) && !(name in r.metrics[:unperturbable_names])
    end
    for name in ("thin_rf_cavity.voltage", "thin_rf_cavity.e0", "thin_rf_cavity.mc2", "thin_accelerating_cavity.voltage")
        @test name in r.metrics[:expression_checked_names]
    end
    # the PTC finite-length cavities' voltage route (plan step 7): each input decided through the voltage spelling
    # (on e3eb90d `rf_cavity.voltage` did not exist; on the first plan step 7 tree it was counted REJECTED, the
    # generic move putting it beside the probe's strength)
    for (k, ps) in (("rf_cavity", ("voltage", "e0", "mc2", "charge", "strength", "gamma0")),
                    ("crab_cavity", ("voltageX", "voltageY", "e0", "mc2", "charge", "strengthX", "strengthY", "gamma0"))), p in ps
        name = "$(k).$(p)"
        @test haskey(r.metrics[:deviations], name) && r.metrics[:deviations][name] > 0.0
        @test !(name in r.metrics[:rejected_names]) && !(name in r.metrics[:unperturbable_names])
    end
end
end

@testset "Reference preparation: the beam's reference is the current reference, the construction reference stays as provenance, and only the executor's transition moves it" begin
    ref = ReferenceParticle(:proton; E0=275.0e9)
    b = _rp_beam(Float64, ref; rng_id=61041)
    B = typeof(b)
    # (a) the record: `reference` is CURRENT (mutable, moved by the executor alone), `construction_reference`
    #     is the reference the beam was built on (constant), equal at construction
    # `recipe` since plan step 9 part (c): how the beam was built, constant.
    @test fieldnames(Beam) == (:rep, :reference, :construction_reference, :npart, :npart_given, :n_global, :reference_spelling,
                               :recipe)
    @test isconst(B, :construction_reference) && !isconst(B, :reference)
    @test fieldtype(B, :construction_reference) === Union{Nothing,ReferenceParticle{Float64}}
    @test b.construction_reference === ref && b.reference === ref
    m = _rp_msg(() -> (b.reference = ReferenceParticle(:proton; E0=100.0e9)))
    @test occursin("API migration stage 6", m) && occursin("executor", m) && b.reference === ref
    @test occursin("const field", _rp_msg(() -> setproperty!(b, :construction_reference, ref)))
    # (b) the executor's transition (internal): the current reference moves, the construction reference and
    #     every scale consumer's scalars do not (the frozen energy of the API-only route, ruling 38)
    moved = ReferenceParticle(:proton; E0=300.0e9)
    Octopus._transition_reference!(b, moved)
    @test b.reference === moved && b.construction_reference === ref
    @test Octopus._beam_scalars(b).E0 == 275.0e9 && Octopus._strong_beam_factors(b).E0 == 275.0e9 &&
          Octopus._strong_beam_factors(b).E0_current == 300.0e9
    # (c) refused by name: another species, a coordinate-only beam, a knob-given reference
    @test occursin("species", _rp_msg(() -> Octopus._transition_reference!(b, ReferenceParticle(:electron; E0=300.0e9))))
    bare = Beam(Phase6DRep((Float64[1.0e-4 * sin(0.7 * i + k) for i in 1:8] for k in 1:6)...), CPUThreadsBackend)
    @test bare.reference === nothing && bare.construction_reference === nothing
    @test occursin("no reference", _rp_msg(() -> Octopus._transition_reference!(bare, moved)))
    @knob rp6g.E0 = 275.0e9
    @test occursin("numeric", _rp_msg(() -> Octopus._transition_reference!(b, ReferenceParticle(:proton; E0=@knob_expr(rp6g.E0)))))
    @test b.reference === moved
    # (d) the backend copy carries both references
    c = Octopus._beam_with_rep(b, b.rep, CPUThreadsBackend)
    @test c.reference === moved && c.construction_reference === ref
    # (e) the strong-beam factors and their receipt name both energies, equal while nothing moved; a Float32 beam
    #     reports both through the coordinate type, as the factors always did
    strong = GaussianStrongBeamSpec(; charge=-1, npart=1.0e9, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), ns=1, sigz=1.0e-2)
    b2 = _rp_beam(Float64, ref)
    audit = ExecutionAudit()
    with_execution_audit(audit) do
        execute!(TrackingTask((DriftSpec(L=1.0), strong); policy=_RP_CPU, loss_report=false), b2; turns=1)
    end
    weak = only(r for r in execution_receipts(audit) if r.consumer === :strong_beam_scale).values.weak
    @test haskey(weak, :E0_current) && weak.E0 == 275.0e9 && weak.E0_current == 275.0e9
    f32 = Octopus._strong_beam_factors(_rp_beam(Float32, ref))
    @test f32.E0 == Float64(Float32(275.0e9)) == f32.E0_current
end

@testset "Reference preparation: a single accelerating pass moves the beam's reference to the chain's exit, a strong beam behind it kicks at that exit energy, and a strong-strong accelerating line is single-pass too" begin
    entry = ReferenceParticle(:proton; E0=2.5e9)
    accT(T) = ThinAcceleratingCavitySpec{T}(1.3e9; voltage=1.0e8, reference=entry)
    strongT(T) = GaussianStrongBeamSpec{T}(; charge=-1, npart=1.0e9, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), ns=1, sigz=1.0e-2)
    # the chain's exit energy in Float64 from the compiled entry values, as the chain validator derives it
    exit_of(op) = Octopus._accelerating_exit_pair(Float64(op.strength), Float64(op.phase), Float64(op.beta0), Float64(op.gamma0))[2] * entry.mc2
    for T in (Float64, Float32)
        exit_E0 = exit_of(compile_runtime(accT(T)))
        b = _rp_beam(T, entry; n=17, rng_id=61051)
        task = TrackingTask((accT(T), strongT(T)); policy=_RP_CPU, loss_report=false)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(task, b; turns=1)
        end
        # (a) the beam's current reference is the exit, its construction reference and the scalars the entry
        @test b.reference.E0 == exit_E0 && b.reference.mc2 == entry.mc2 && b.reference.charge == entry.charge
        @test b.construction_reference === entry && Octopus._beam_scalars(b).E0 == T(2.5e9) && task.next_turn[] == 1
        # (b) the strong beam compiled at its own position's energy, the
        #     receipt recorded at the window's start naming both entrance
        #     energies equal. Until 2026-12-22 this pin held the kick at the
        #     entrance energy, 4% too strong here (owner decision 7 of
        #     2026-12-05: the reference at the strong beam's own position).
        weak = only(r for r in execution_receipts(audit) if r.consumer === :strong_beam_scale).values
        @test weak.weak.E0 == Float64(T(2.5e9)) && weak.weak.E0_current == Float64(T(2.5e9))
        at(E0) = Base.ScopedValues.with(Octopus._STRONG_BEAM_FACTORS => merge(Octopus._strong_beam_factors(b), (; E0_current=Float64(T(E0))))) do
            compile_runtime(strongT(T)).thin.kbb
        end
        @test only(weak.elements).kbb == at(exit_E0) != at(2.5e9)
        # (c) a second pass stays refused by the single-pass rule, the reference unmoved
        m = _rp_msg(() -> execute!(task, b; turns=1))
        @test occursin("SINGLE-PASS", m) && b.reference.E0 == exit_E0 && task.next_turn[] == 1
    end
    # (d) two accelerating cavities: the exit of the chain, read through the second cavity
    acc = accT(Float64)
    acc2 = ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ReferenceParticle(:proton; E0=exit_of(compile_runtime(acc))))
    b = _rp_beam(Float64, entry)
    execute!(TrackingTask((acc, DriftSpec(L=1.0), acc2); policy=_RP_CPU, loss_report=false), b; turns=1)
    @test b.reference.E0 == exit_of(compile_runtime(acc2))
    # (e) a coordinate-only beam has no reference to move and tracks as before
    bare = Beam(Phase6DRep((Float64[1.0e-4 * sin(0.7 * i + k) for i in 1:8] for k in 1:6)...), CPUThreadsBackend)
    execute!(TrackingTask((acc,); policy=_RP_CPU, loss_report=false), bare; turns=1)
    @test bare.reference === nothing && all(all(isfinite, a) for a in _rp_arrays(bare))
    # (f) the strong-strong task: one pass moves the accelerated beam's reference and not the other's; a
    #     window of two passes is refused by name with nothing moved (ruling 39; the stage-0 acceleration
    #     witness accepted it), and so is a second window
    solver = GaussianPoissonSolver{Float64}(; slicing=LongitudinalSlicing(nslices=1))
    ip = StrongStrongCollision(:rp6h; poisson_solver=solver)
    refe = ReferenceParticle(:electron; E0=10.0e9)
    beams() = (_rp_beam(Float64, entry; n=17, rng_id=61052), _rp_beam(Float64, refe; n=23, rng_id=61053))
    b1, b2 = beams()
    ss = StrongStrongTask((acc, ip), (ip,); policy=_RP_CPU)
    execute!(ss, b1, b2; turns=1)
    @test b1.reference.E0 == exit_of(compile_runtime(acc)) && b1.construction_reference === entry && b2.reference === refe
    c1, c2 = beams()
    before = (_rp_arrays(c1), _rp_arrays(c2))
    twice = StrongStrongTask((acc, ip), (ip,); policy=_RP_CPU)
    m = _rp_msg(() -> execute!(twice, c1, c2; turns=2))
    @test occursin("SINGLE-PASS", m) && twice.next_turn[] == 0 && (_rp_arrays(c1), _rp_arrays(c2)) == before &&
          c1.reference === entry && c2.reference === refe
    m2 = _rp_msg(() -> execute!(ss, b1, b2; turns=1))
    @test occursin("SINGLE-PASS", m2) && ss.next_turn[] == 1 && b1.reference.E0 == exit_of(compile_runtime(acc))
end

# Deliberate mid-run failure (the artifact_observers.jl pattern): a task-level action that throws at one turn.
struct _RpFailAtTurn <: Octopus.AbstractBeamAction
    at::Int64
end
Octopus.apply_action!(a::_RpFailAtTurn, ctx, rep) =
    (ctx.turn == a.at && error("rp6i: deliberate failure at turn $(ctx.turn)"); nothing)

@testset "Reference preparation: the run artifact records each execute!'s design, initial, current and construction references per beam, blessed row by row, and the receipt appears only when a reference can move" begin
    ref = ReferenceParticle(:proton; E0=2.5e9)
    refe = ReferenceParticle(:electron; E0=10.0e9)
    acc = ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ref)
    op = compile_runtime(acc)
    exit_E0 = Octopus._accelerating_exit_pair(Float64(op.strength), Float64(op.phase), Float64(op.beta0), Float64(op.gamma0))[2] * ref.mc2
    ring = ThinRFCavitySpec(400.0e6; voltage=1.0e5, reference=ref)
    mktempdir() do dir
        # (a) a fixed-reference tracking task: one row per execute!, source "beam", the beam's three references
        #     equal, no design reference (a tuple task), completed 1, the group in the table of contents, and no
        #     receipt (nothing could move: ruling 41 keeps fixed-reference records unchanged)
        p = joinpath(dir, "fixed.h5")
        task = TrackingTask((DriftSpec(L=1.0), ring); policy=_RP_CPU, artifact=RunArtifact(p; append=true))
        b = _rp_beam(Float64, ref)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(task, b; turns=2)
            execute!(task, b; turns=1)
        end
        @test !any(r -> r.consumer === :beam_references, execution_receipts(audit))
        rows = read(TaskOutput(p), :beam_references)
        @test rows.profile == ["none", "none"]
        @test rows.slot == [1, 2] && rows.beam == [1, 1] && rows.source == ["beam", "beam"] && rows.completed == [1, 1]
        @test rows.design_present == [0, 0] && rows.initial_present == [1, 1] && rows.current_present == [1, 1]
        @test rows.initial_value == [2.5e9, 2.5e9] && rows.current_value == rows.initial_value && rows.construction_value == rows.initial_value
        @test rows.initial_key == ["E0", "E0"] && rows.initial_charge == [1.0, 1.0] && rows.initial_mc2 == [PMASS_EV, PMASS_EV]
        @test :beam_references in Octopus._RA_KINDS && Octopus._RA_GROUPS.beam_references === :single
        @test haskey(read(TaskOutput(p)), "beam_references") && haskey(read(TaskOutput(p), :all), :beam_references)
        @test read(TaskOutput(p))["beam_references"].rows == 2
        # (b) an accelerating line selected from a machine that saves its design reference: source
        #     "accelerating", current the chain's exit, the design column present, the receipt recorded
        lat = Lattice(BeamLine("RP6I", acc))
        m = Machine(lat; data=Dict(:design_references => Dict{Symbol,Any}(:RP6I => ref)))
        p2 = joinpath(dir, "acc.h5")
        t2 = TrackingTask(m[:RP6I]; machine=m, policy=_RP_CPU, artifact=RunArtifact(p2))
        b2 = _rp_beam(Float64, ref)
        audit2 = ExecutionAudit()
        with_execution_audit(audit2) do
            execute!(t2, b2; turns=1)
        end
        r2 = read(TaskOutput(p2), :beam_references)
        @test r2.profile == ["none"]
        @test r2.source == ["accelerating"] && r2.completed == [1] && r2.current_value == [b2.reference.E0] == [exit_E0]
        @test r2.initial_value == [2.5e9] && r2.construction_value == [2.5e9] && r2.design_present == [1] &&
              r2.design_value == [2.5e9] && r2.design_key == ["E0"] && r2.design_charge == [1.0]
        rc = only(r for r in execution_receipts(audit2) if r.consumer === :beam_references).values
        @test rc.slot == 1 && rc.beam == 1 && rc.source === :accelerating && rc.design.value == 2.5e9 &&
              rc.initial.value == 2.5e9 && rc.current.value == exit_E0 && rc.construction.value == 2.5e9 &&
              rc.current.key === :E0 && rc.current.charge == 1.0 && rc.current.mc2 == PMASS_EV
        # (c) a coordinate-only beam: source "none", no reference present, the row itself blessed
        p3 = joinpath(dir, "bare.h5")
        bare = Beam(Phase6DRep((Float64[1.0e-4 * sin(0.7 * i + k) for i in 1:8] for k in 1:6)...), CPUThreadsBackend)
        execute!(TrackingTask((DriftSpec(L=1.0),); policy=_RP_CPU, artifact=RunArtifact(p3)), bare; turns=1)
        r3 = read(TaskOutput(p3), :beam_references)
        @test r3.source == ["none"] && r3.initial_present == [0] && r3.current_present == [0] &&
              r3.construction_present == [0] && r3.completed == [1] && r3.initial_key == [""]
        # (d) a strong-strong task: two rows per execute!, beam 1 through the accelerating line, beam 2 fixed,
        #     the receipt for beam 1 alone (ruling 41: a receipt only where a reference can move)
        solver = GaussianPoissonSolver{Float64}(; slicing=LongitudinalSlicing(nslices=1))
        ip = StrongStrongCollision(:rp6i; poisson_solver=solver)
        p4 = joinpath(dir, "ss.h5")
        ss = StrongStrongTask((acc, ip), (ip,); policy=_RP_CPU, artifact=RunArtifact(p4))
        s1, s2 = _rp_beam(Float64, ref; n=17, rng_id=61061), _rp_beam(Float64, refe; n=23, rng_id=61062)
        audit4 = ExecutionAudit()
        with_execution_audit(audit4) do
            execute!(ss, s1, s2; turns=1)
        end
        r4 = read(TaskOutput(p4), :beam_references)
        @test r4.slot == [1, 1] && r4.beam == [1, 2] && r4.source == ["accelerating", "beam"] && r4.completed == [1, 1]
        @test r4.current_value == [s1.reference.E0, 10.0e9] && r4.initial_value == [2.5e9, 10.0e9] && r4.initial_charge == [1.0, -1.0]
        rc4 = [r.values for r in execution_receipts(audit4) if r.consumer === :beam_references]
        @test length(rc4) == 1 && rc4[1].beam == 1 && rc4[1].source === :accelerating && rc4[1].current.value == s1.reference.E0
        # (e) a window that fails after its prepare leaves its row blessed with completed 0 and current = initial
        #     (the reference did not move), and the continued file's next window appends its own row
        p5 = joinpath(dir, "torn.h5")
        t5 = TrackingTask((DriftSpec(L=1.0), ring); policy=_RP_CPU, hooks=(_RpFailAtTurn(1),),
                          artifact=RunArtifact(p5; append=true))
        b5 = _rp_beam(Float64, ref)
        @test occursin("deliberate failure", _rp_msg(() -> execute!(t5, b5; turns=3))) && b5.reference === ref
        r5 = read(TaskOutput(p5), :beam_references)
        @test r5.slot == [1] && r5.completed == [0] && r5.current_value == r5.initial_value == [2.5e9]
        t6 = TrackingTask((DriftSpec(L=1.0), ring); policy=_RP_CPU, artifact=RunArtifact(p5; append=true))
        execute!(t6, b5; turns=1)
        r6 = read(TaskOutput(p5), :beam_references)
        @test r6.slot == [1, 2] && r6.completed == [0, 1]
        # (f) a continued file written before the group existed gains it: the group removed, the next window
        #     writes its row alone
        Octopus.HDF5.h5open(p5, "r+") do f
            Octopus.HDF5.delete_object(f, "beam_references")
        end
        execute!(t6, b5; turns=1)
        r7 = read(TaskOutput(p5), :beam_references)
        @test r7.slot == [3] && r7.completed == [1] && r7.source == ["beam"]
        # (g) review lead R6-3 (the pair-5+6 correction batch): a row torn by a crash between its first and last
        #     column write -- simulated by extending `slot` alone, the cursor untouched -- is hidden by the
        #     reader, TRUNCATED by the next window's writer (which appends at the cursor, not after the on-disk
        #     length) and never returned; measured before the fix: the continued window appended after the
        #     torn row and the whole group read "cannot convert NULL to string"
        p8 = joinpath(dir, "torn_row.h5")
        t8 = TrackingTask((DriftSpec(L=1.0), ring); policy=_RP_CPU, artifact=RunArtifact(p8; append=true))
        b8 = _rp_beam(Float64, ref)
        execute!(t8, b8; turns=1)
        Octopus.HDF5.h5open(p8, "r+") do f
            d = f["beam_references"]["slot"]
            Octopus.HDF5.set_extent_dims(d, (2,)); d[2] = Int64(99)
        end
        r8 = read(TaskOutput(p8), :beam_references)
        @test r8.slot == [1] && read(TaskOutput(p8))["beam_references"].rows_on_disk == 2
        execute!(TrackingTask((DriftSpec(L=1.0), ring); policy=_RP_CPU, artifact=RunArtifact(p8; append=true)), b8; turns=1)
        r9 = read(TaskOutput(p8), :beam_references)
        @test r9.slot == [1, 2] && r9.beam == [1, 1] && r9.source == ["beam", "beam"] && r9.completed == [1, 1] &&
              !(99 in r9.slot) && read(TaskOutput(p8))["beam_references"].rows_on_disk == 2
        # a torn STRING column (extended, its new element never written) is read past by the reader before any
        # continuation, and truncated by the next window's writer like any torn tail
        Octopus.HDF5.h5open(p8, "r+") do f
            Octopus.HDF5.set_extent_dims(f["beam_references"]["source"], (3,))
        end
        r10 = read(TaskOutput(p8), :beam_references)
        @test r10.slot == [1, 2] && r10.source == ["beam", "beam"]
        execute!(TrackingTask((DriftSpec(L=1.0), ring); policy=_RP_CPU, artifact=RunArtifact(p8; append=true)), b8; turns=1)
        r11 = read(TaskOutput(p8), :beam_references)
        @test r11.slot == [1, 2, 3] && r11.source == ["beam", "beam", "beam"] && r11.completed == [1, 1, 1] &&
              read(TaskOutput(p8))["beam_references"].rows_on_disk == 3
        # a cursor claiming rows the columns do not hold is refused by name at the next window (torn the other way)
        Octopus.HDF5.h5open(p8, "r+") do f
            Octopus._ra_set_attr!(f["beam_references"], "rows_valid", Int64(7))
        end
        m8 = _rp_msg(() -> execute!(TrackingTask((DriftSpec(L=1.0), ring); policy=_RP_CPU, artifact=RunArtifact(p8; append=true)), b8; turns=1))
        @test occursin("beam_references", m8) && occursin("torn", m8) && occursin("rows_valid = 7", m8)
    end
end

# ---------------------------------------------------------------------------
# Independent oracle. Compile a numeric ring afresh at each turn and apply
# the theory's momentum ratio after the cavity, including the final step.
function _rp_ring(T, ref; noise=false, phase=asin(0.5))
    M = T[1 0 0 0 0 0; 0 1 0 0 0 0; 0 0 1 0 0 0; 0 0 0 1 0 0; 0 0 0 0 1 -20; 0 0 0 0 0 1]
    value = noise ? phase + WhiteNoise(T(1.0e-5); rng_id=61071) : phase
    cav = ThinRFCavitySpec{T}(; harmon=1, voltage=2.0e5, phase=value, reference=ref)
    return (DriftSpec{T}(L=100.0), Linear6DSpec{T}(matrix=M), QuadrupoleSpec{T}(; L=0.4, k1=1e-3), cav)
end
_rp_receipt(audit, consumer) = only(r for r in execution_receipts(audit) if r.consumer === consumer).values

@testset "Reference preparation: reference programs agree with numeric replay and split windows" begin
    O = Octopus
    linear = [2.5e9 + 1e5*i for i in 0:11]
    staircase = [2.5e9 + 1e5*div(i,2) for i in 0:11]
    for T in (Float32,Float64), energies in (linear, staircase, reverse(linear), fill(first(linear),12)), noise in (false,true)
        phases = synchronous_phase_program(energies,2e5)
        @knob rp6j.E0 = TurnProgram(energies)
        @knob rp6j.phi = TurnProgram(phases)
        ref = ReferenceParticle(:proton; E0=@knob_expr(rp6j.E0))
        line = _rp_ring(T,ref; noise,phase=@knob_expr(rp6j.phi))
        make() = TrackingTask(line; reference_program=ref,policy=_RP_CPU,loss_report=false)
        fresh() = _rp_beam(T,ReferenceParticle(:proton; E0=first(energies)); n=32,rng_id=61072)
        b, split, replay = fresh(), fresh(), fresh()
        task, other = make(), make()
        audit = ExecutionAudit()
        with_execution_audit(()->execute!(task,b; turns=12), audit)
        rr = _rp_receipt(audit,:turn_values)
        @test rr.recompiles == 0 && rr.fills == 12 && rr.lookahead == 0
        @test rr.reference_program.steps == count(!iszero, diff(energies))
        execute!(other,split;turns=5)
        execute!(other,split;turns=7)
        @test _rp_arrays(b) == _rp_arrays(split)
        @test b.reference.E0 == split.reference.E0 == last(energies)
        for i in 1:12
            here = ReferenceParticle(:proton; E0=energies[i])
            after = ReferenceParticle(:proton; E0=energies[min(i+1,12)])
            numeric = _rp_ring(T,here;noise,phase=phases[i])
            execute!(TrackingTask(numeric; policy=_RP_CPU,loss_report=false), replay;start_turn=i-1)
            if after.p0c != here.p0c
                O._ramp_rescale!(replay.rep,here.p0c/after.p0c)
                O._transition_reference!(replay,after)
            end
        end
        @test _rp_arrays(b) == _rp_arrays(replay)
    end
    for key in O._REFERENCE_ENERGY_KEYS
        r = ReferenceParticle(:proton; E0=first(linear))
        values = [O._ramp_knob_value(ReferenceParticle(:proton; (key=>getproperty(r,key),)...), E) for E in linear]
        @knob rp6j4.energy = TurnProgram(values; start_turn=2)
        ref = ReferenceParticle(:proton; (key=>@knob_expr(rp6j4.energy),)...)
        for n in 0:16
            got = O._reference_at(ref,O._turn_program(reference_energy(ref)),n)
            want = ReferenceParticle(:proton; (key=>values[clamp(n-1,1,12)],)...)
            @test got === want
        end
    end
end

@testset "Reference preparation: the ramp's entrance check compares the beam's current reference with the program's record for the window's first turn, a continued window passes, a cavity on another knob is refused by name, and a frozen accelerating reference is refused" begin
    @knob rp6k.E0 = 2.5e9
    @knob rp6k_o.E0 = 2.5e9
    ref = ReferenceParticle(:proton; E0=@knob_expr(rp6k.E0))
    program = [2.5e9 + 1.0e5 * i for i in 0:5]
    @knob rp6k.E0 = TurnProgram(program)
    line() = _rp_ring(Float64,ref)
    function run(beam; turns=1, start_turn=nothing)

        return _rp_msg(() -> execute!(TrackingTask(line(); reference_program=ref, policy=_RP_CPU, loss_report=false), beam;
                                      turns=turns, start_turn=start_turn))
    end
    # (a) a beam built on the program's first-turn reference passes; one normalized to another energy, or of
    #     another species, is refused by name with both energies and the turn, before anything moves
    @test run(_rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9))) == "ACCEPTED"
    b26 = _rp_beam(Float64, ReferenceParticle(:proton; E0=2.6e9))
    x0 = _rp_arrays(b26)
    m = run(b26)
    @test occursin("normalized to", m) && occursin("2.6e9", m) && occursin("2.5e9", m) && occursin("turn 0", m) &&
          occursin("start_turn", m) && _rp_arrays(b26) == x0 && b26.reference.E0 == 2.6e9
    me = run(_rp_beam(Float64, ReferenceParticle(:electron; E0=2.5e9)))
    @test occursin("normalized to", me) && occursin("charge -1.0", me) && occursin("charge 1.0", me)
    # (b) a continued window passes because the beam's reference is current; repositioned with start_turn to a
    #     turn whose energy is another, refused by name, the task's turn and the beam untouched

    b = _rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9))
    task = TrackingTask(line(); reference_program=ref, policy=_RP_CPU, loss_report=false)
    execute!(task, b; turns=2)
    @test b.reference.E0 == program[3] && _rp_msg(() -> execute!(task, b; turns=1)) == "ACCEPTED" && task.next_turn[] == 3
    x3 = _rp_arrays(b)
    m2 = _rp_msg(() -> execute!(task, b; turns=1, start_turn=0))
    @test occursin("normalized to", m2) && occursin("turn 0", m2) && task.next_turn[] == 3 && _rp_arrays(b) == x3 &&
          b.reference.E0 == program[4]
    # (b2) ruling 40's third accepted case (review lead R6-6, a test gap): a NEW beam built on the program's
    #      record for the continued window's first turn passes, the task's turn advancing and the beam's
    #      reference moving to the next record; beside it, a new beam at another energy for that turn is
    #      refused by name with the turn, nothing moved

    t6 = TrackingTask(line(); reference_program=ref, policy=_RP_CPU, loss_report=false)
    execute!(t6, _rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9)); turns=2)
    newb = _rp_beam(Float64, ReferenceParticle(:proton; E0=program[3]))
    @test _rp_msg(() -> execute!(t6, newb; turns=1)) == "ACCEPTED" && t6.next_turn[] == 3 && newb.reference.E0 == program[4]
    newb2 = _rp_beam(Float64, ReferenceParticle(:proton; E0=program[1]))
    x6 = _rp_arrays(newb2)
    m6 = _rp_msg(() -> execute!(t6, newb2; turns=1))
    @test occursin("normalized to", m6) && occursin("turn 3", m6) && t6.next_turn[] == 3 && newb2.reference.E0 == program[1] &&
          _rp_arrays(newb2) == x6
    # (c) a bare representation has no reference and no entrance check; the knob check stands as before

    @test _rp_msg(() -> execute!(TrackingTask(line(); reference_program=ref, policy=_RP_CPU, loss_report=false),
                                 Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0]); turns=1)) == "ACCEPTED"
    @test_throws ArgumentError set_knob!("rp6k.E0", 2.6e9)
    # (d) the stronger guard (amendment 26): a cavity whose e0 reads another knob than the ramp's is refused by
    #     name with both knobs, on a tuple task as on a lattice task
    other = ReferenceParticle(:proton; E0=@knob_expr(rp6k_o.E0))
    cav_o = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=other)

    m3 = _rp_msg(() -> execute!(TrackingTask((DriftSpec(L=100.0), cav_o); reference_program=ref, policy=_RP_CPU, loss_report=false),
                                _rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9)); turns=1))
    @test occursin("rp6k_o.E0", m3) && occursin("does not depend on the reference_program's knob rp6k.E0", m3) &&
          occursin("reference = ref", m3)
    # (e) a fixed numeric declaration still cannot follow a ramp
    acc = ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ReferenceParticle(:proton; E0=2.5e9))

    m4 = _rp_msg(() -> execute!(TrackingTask((acc, DriftSpec(L=1.0)); reference_program=ref, policy=_RP_CPU, loss_report=false),
                                _rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9)); turns=1))
    @test occursin("ThinAcceleratingCavitySpec", m4) && occursin("reference_program", m4) && occursin("plain number", m4)

end

# A user hook that moves a knob at one turn (the pair-5+6 correction batch, review lead R6-1): placed in the
# line it is an `ActionSegment` of the plan, placed on the task it runs before the turn's stale test.
struct _RpKnobMove <: Octopus.AbstractBeamAction
    at::Int64
    path::String
    value::Float64
end
Octopus.apply_action!(a::_RpKnobMove, ctx, rep) = (ctx.turn == a.at && set_knob!(a.path, a.value); nothing)

@testset "Reference preparation: a knob moved by a task action or line action recompiles exactly once" begin
    program = [2.5e9 + 1.0e5 * i for i in 0:11]
    @knob rp6l.E0 = TurnProgram(program)
    @knob rp6l.k1 = 1.0e-3
    ref = ReferenceParticle(:proton; E0=@knob_expr(rp6l.E0))
    M = Float64[1 0 0 0 0 0; 0 1 0 0 0 0; 0 0 1 0 0 0; 0 0 0 1 0 0; 0 0 0 0 1 -20; 0 0 0 0 0 1]
    function run(hook)
        set_knob!("rp6l.k1", 1.0e-3)
        k1 = @knob_expr(rp6l.k1)
        cav = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref)
        mover = _RpKnobMove(3, "rp6l.k1", 5.0e-3)
        head = (DriftSpec(L=100.0), Linear6DSpec(matrix=M), QuadrupoleSpec(; L=0.4, k1=k1), cav)
        elems = hook === :line ? (head...,mover) : head
        task = TrackingTask(elems; reference_program=ref, policy=_RP_CPU, loss_report=false,
                            hooks=hook === :task ? (mover,) : ())
        b = _rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9); n=32, rng_id=61081)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(task, b; turns=12)
        end
        rr = _rp_receipt(audit, :turn_values)
        @test rr.reference_program.steps == 11 && rr.fills == 12
        return (coords=_rp_arrays(b), recompiles=rr.recompiles, k1_end=knob_value("rp6l.k1"))
    end
    pn, pl, pt = run(:none), run(:line), run(:task)
    @test pn.k1_end == 1e-3 && pn.recompiles == 0
    @test pl.k1_end == pt.k1_end == 5e-3 && pl.recompiles == pt.recompiles == 1
    @test all(all(isfinite, a) for a in pl.coords)
    @test pl.coords != pn.coords && pt.coords != pn.coords && pl.coords != pt.coords
    set_knob!("rp6l.k1",1e-3)
end
# The API cleanup's cavity items (plan step 2, owner decisions 4, 5, 6 and 11 (1), 2026-12-05; unit U3).
@testset "Reference preparation: the thin cavities take one reference input, the beta0 spelling refused by name on every route before anything is built" begin
    P = PMASS_EV
    b, g = reference_beta_gamma(275.0e9, P)
    removed(m) = occursin("removed in the API cleanup (owner decision 6, 2026-12-05)", m)
    # (a) the friendly constructors, every form of both kinds: the pair, beta0 alone (its gamma0 written out),
    #     beta0 beside voltage or reference, an explicit `nothing`; each names the spelling and the replacement
    for K in (ThinRFCavitySpec, ThinAcceleratingCavitySpec, ThinRFCavitySpec{Float32}, ThinAcceleratingCavitySpec{Float32})
        m = _rp_msg(() -> K(4.0e8; strength=1.0e-4, beta0=b, gamma0=g))
        @test removed(m) && occursin("the `beta0` plus `gamma0` spelling", m) && occursin("gamma0 = $(g), ...) without `beta0`", m)
        m = _rp_msg(() -> K(; frequency=4.0e8, strength=1.0e-4, beta0=b, gamma0=g))
        @test removed(m) && occursin("the `beta0` plus `gamma0` spelling", m)
        m = _rp_msg(() -> K(4.0e8; strength=1.0e-4, beta0=0.95))
        @test removed(m) && occursin("`beta0` (beta0 = 0.95)", m) && occursin("gamma0 = $(inv(sqrt((1 - 0.95) * (1 + 0.95))))", m)
        m = _rp_msg(() -> K(4.0e8; voltage=1.0e6, e0=275.0e9, mc2=P, beta0=b))
        @test removed(m) && occursin("`beta0` beside `voltage`", m) && occursin("voltage, e0, mc2, ...) without `beta0`", m)
        m = _rp_msg(() -> K(4.0e8; strength=1.0e-4, beta0=b, reference=ReferenceParticle(:proton; E0=275.0e9)))
        @test removed(m) && occursin("`beta0` beside `reference`", m)
        @test removed(_rp_msg(() -> K(4.0e8; strength=1.0e-4, beta0=nothing, gamma0=g)))
        # first, before any other check or derivation: an invalid frequency or a missing energy beside it is not
        # what the call meets
        @test removed(_rp_msg(() -> K(-1.0; strength=1.0e-4, beta0=b, gamma0=g)))
        @test removed(_rp_msg(() -> K(4.0e8; voltage=1.0e6, beta0=b)))
    end
    @test removed(_rp_msg(() -> ThinRFCavitySpec(; harmon=7560, strength=1.0e-4, beta0=b, gamma0=g)))
    @test removed(_rp_msg(() -> ThinRFCavitySpec(4.0e8; numeric_type=Float32, strength=1.0e-4, beta0=b, gamma0=g)))
    # (b) the flexible form (the snapshot reader's elements, resolve_knobs rebuilds and the class form build
    #     through it): refused before the spec exists
    @test removed(_rp_msg(() -> ElementSpec{:thin_rf_cavity}(; frequency=4.0e8, strength=1.0e-4, beta0=b, gamma0=g)))
    @test removed(_rp_msg(() -> ElementSpec{:thin_accelerating_cavity}(; frequency=4.0e8, strength=1.0e-4, beta0=0.95)))
    # (c) assignment, placement override and with_overrides; a gamma0 override is the one input and is taken
    rf = ThinRFCavitySpec(4.0e8; strength=1.0e-4, gamma0=g, name="RF")
    @test removed(_rp_msg(() -> (rf.beta0 = 0.9)))
    line = BeamLine("RPU3L", DriftSpec(L=1.0), rf)
    @test removed(_rp_msg(() -> (line_entries(line)[2].beta0 = 0.9)))
    mw = _rp_msg(() -> with_overrides(Lattice(line), "RPU3L/RF" => (; beta0=0.9)))
    @test removed(mw) && occursin("placement RPU3L/RF", mw)
    moved = with_overrides(Lattice(line), "RPU3L/RF" => (; gamma0=300.0))
    @test compile_runtime(line_entries(moved.line)[2]).gamma0 === 300.0
    @test !hasparam(rf, :beta0) && !haskey(getfield(line_entries(line)[2], :overrides), :beta0)   # nothing was stored
    # (d) set_param!, the deliberate metadata door, refuses it too since plan step 4 (the one table of removed
    #     stored keys); a key put past every door through the raw dictionary is refused at compile
    @test removed(_rp_msg(() -> set_param!(rf, :beta0, 0.9))) && !hasparam(rf, :beta0)
    Octopus.params(rf)[:beta0] = 0.9
    @test removed(_rp_msg(() -> compile_runtime(rf)))
    delete!(Octopus.params(rf), :beta0)
    @test compile_runtime(rf).beta0 === b                                          # the control compiles
    # (e) the snapshot reader: an element table and a member override, refused by name at their location
    lat = Lattice(BeamLine("RPU3T", DriftSpec(L=1.0), ThinRFCavitySpec(4.0e8; strength=1.0e-4, gamma0=g, name="RFN")))
    text = machine_toml(Machine("RPU3M"; lattices=(lat,)))
    doc = Octopus.TOML.parse(text)
    edited(f) = (d = Octopus.TOML.parse(text); f(d); _rp_msg(() -> parse_machine(sprint(Octopus.TOML.print, d))))
    @test edited(d -> nothing) == "ACCEPTED"
    cav = only(k for (k, v) in doc["lattices"]["RPU3T"]["elements"] if v["kind"] == "thin_rf_cavity")
    lid = doc["lattices"]["RPU3T"]["line"]
    members(d) = d["lattices"]["RPU3T"]["lines"][lid]["members"]
    i = only(j for (j, m) in enumerate(members(doc)) if m["ref"] == cav)
    me = edited(d -> (d["lattices"]["RPU3T"]["elements"][cav]["beta0"] = 0.9))
    @test removed(me) && occursin("elements.$(cav).beta0", me)
    mo = edited(d -> (members(d)[i]["overrides"] = Dict("beta0" => 0.9)))
    @test removed(mo) && occursin("overrides.beta0", mo)
    @test edited(d -> (members(d)[i]["overrides"] = Dict("gamma0" => 300.0))) == "ACCEPTED"
    # (f) a reference key the stored route does not read is refused at compile rather than ignored
    @test occursin("both `voltage` and `gamma0`", _rp_msg(() -> compile_runtime(
        ElementSpec{:thin_rf_cavity}(; frequency=4.0e8, voltage=1.0e6, e0=275.0e9, mc2=P, gamma0=g))))
    @test occursin("`strength` with `e0`", _rp_msg(() -> compile_runtime(
        ElementSpec{:thin_rf_cavity}(; frequency=4.0e8, strength=1.0e-4, gamma0=g, e0=275.0e9))))
    @test occursin("`mc2` without `e0`", _rp_msg(() -> compile_runtime(
        ElementSpec{:thin_rf_cavity}(; frequency=4.0e8, voltage=1.0e6, mc2=P); reference=ReferenceParticle(:proton; E0=275.0e9))))
    # (g) the one input: a moving reference is the only check on it (gamma0 >= 1 here; = 1 and non-finite in the
    #     testset on a reference at rest), and the compiled pair is derived, the reference's
    #     own bit for bit on every Float64 spelling; the stored form holds no beta0
    @test occursin("ThinRFCavitySpec: gamma0 = 0.5 is below 1", _rp_msg(() -> ThinRFCavitySpec(4.0e8; strength=1.0e-4, gamma0=0.5)))
    @test occursin("needs `gamma0` beside `strength`", _rp_msg(() -> ThinRFCavitySpec(4.0e8; strength=1.0e-4)))
    for spec in (ThinRFCavitySpec(4.0e8; strength=1.0e-4, gamma0=g),
                 ThinRFCavitySpec(4.0e8; strength=1.0e-4, reference=ReferenceParticle(:proton; E0=275.0e9)),
                 ThinRFCavitySpec(4.0e8; voltage=1.0e6, e0=275.0e9, mc2=P),
                 ThinAcceleratingCavitySpec(4.0e8; strength=1.0e-4, gamma0=g))
        @test !hasparam(spec, :beta0) && compile_runtime(spec).beta0 === b && compile_runtime(spec).gamma0 === g
    end
    @test !haskey(Octopus.ELEMENT_META_BY_KIND[:thin_rf_cavity].parameters, :beta0) &&
          !haskey(Octopus.ELEMENT_META_BY_KIND[:thin_accelerating_cavity].parameters, :beta0)
end

@testset "Reference preparation: an all-Float32 cavity constructs and compiles over the record's energy grid, both kinds" begin
    # Owner decision 4 (record section 5.2): the construction check refused an all-Float32 pair derived from the
    # energy at 71 % of proton energies (1 to 300 GeV) and 54 % of electron energies (0.1 to 20 GeV), a rounding
    # lottery against a fixed 1e-10; with the pair derived, never checked, every one constructs and compiles.
    P32 = Float32(PMASS_EV)
    a = ThinAcceleratingCavitySpec{Float32}(1.3f9; voltage=1.0f8, e0=2.5f9, mc2=P32)      # the todo row's spelling
    @test compile_runtime(a) isa Octopus.ThinAcceleratingCavity{NonSymplectic6DMap,Float32}
    @test compile_runtime(ThinRFCavitySpec{Float32}(1.3f9; voltage=1.0f8, e0=2.5f9, mc2=P32)) isa Octopus.ThinRFCavity{Symplectic6DMap,Float32}
    grid(Emin, Emax, n) = [Float32(Emin * (Emax / Emin)^(k / (n - 1))) for k in 0:n-1]
    n_ok = 0
    worst = 0.0
    for (mc2, Emin, Emax) in ((P32, 1.0e9, 3.0e11), (Float32(EMASS_EV), 1.0e8, 2.0e10)), E in grid(Emin, Emax, 400)
        for K in (ThinAcceleratingCavitySpec{Float32}, ThinRFCavitySpec{Float32})
            op = compile_runtime(K(1.3f9; voltage=1.0f8, e0=E, mc2=mc2))
            gg = op.gamma0
            n_ok += gg === E / mc2 && op.beta0 === reference_beta(E, mc2)
            # the derived pair is one particle to its own rounding (four units, the bound the removed compile
            # allowance stated): the residual in Float64 of the Float32 numbers
            r = abs(reference_pair_residual(Float64(op.beta0), Float64(gg))) /
                (eps(Float32) * (1 + inv(Float64(op.beta0) * Float64(gg))^2))
            worst = max(worst, r)
        end
    end
    @test n_ok == 2 * 2 * 400
    @test worst <= 4
end

@testset "Reference preparation: a knob energy below the rest energy is refused by name at the cavity's compile, every route" begin
    # Decision 11 (1): `ReferenceParticle(:proton; E0 = @knob_expr(k.E0))` with the knob at 1e8 eV constructs, and
    # the compile of a cavity built on it died in the derived tree's `sqrt` with a bare DomainError (the strength
    # route); every route now goes through the one guard of `reference_beta` (`_beta_from_gamma`), by name.
    @knob rpu3k.E0 = 2.5e9
    refk = ReferenceParticle(:proton; E0=@knob_expr(rpu3k.E0))
    specs = ((ThinRFCavitySpec(4.0e8; strength=1.0e-4, reference=refk), "ThinRFCavitySpec", false),
             (ThinRFCavitySpec(4.0e8; voltage=1.0e6, reference=refk), "ThinRFCavitySpec", true),
             (ThinAcceleratingCavitySpec(1.3e9; strength=1.0e-4, reference=refk), "ThinAcceleratingCavitySpec", false),
             (ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e6, reference=refk), "ThinAcceleratingCavitySpec", true),
             (ThinRFCavitySpec(4.0e8; voltage=1.0e6, e0=@knob_expr(rpu3k.E0), mc2=PMASS_EV), "ThinRFCavitySpec", true))
    set_knob!("rpu3k.E0", 1.0e8)
    g = 1.0e8 / PMASS_EV
    for (spec, source, energy) in specs
        err = try compile_runtime(spec); nothing catch e; e end
        m = err === nothing ? "" : sprint(showerror, err)
        @test err isa ArgumentError && occursin("$(source): gamma0 = $(g)", m) && occursin("is below 1", m) &&
              occursin("knob", m) && (!energy || occursin("E0 = 1.0e8 eV", m))
    end
    set_knob!("rpu3k.E0", 2.5e9)
    for (spec, _, _) in specs
        @test compile_runtime(spec).gamma0 == 2.5e9 / PMASS_EV                           # the control compiles
    end
    # the unsourced refusal of `reference_beta` itself keeps its text
    @test _rp_msg(() -> reference_beta(1.0e8, PMASS_EV)) ==
          "ArgumentError: reference gamma must be at least 1; got E0/mc2 = $(g). E0 is the TOTAL energy, not the kinetic energy"
end

@testset "Reference preparation: a thin cavity's reference at rest or non-finite is refused by name, as ReferenceParticle refuses it" begin
    # The API cleanup's neighbour review, lead R2-3: with the pair checks removed (decision 4), gamma0 = 1 (or e0
    # == mc2) and a non-finite reference constructed, compiled (strength Inf, beta0 0 or NaN) and tracked every
    # particle to NaN; the removed pair check had refused them as a side effect. Unfixed (5be9a7a) each row
    # below read "ACCEPTED". The reference must move and be finite, as ReferenceParticle's own rule says.
    rows = (("strength, gamma0 = 1", () -> ThinRFCavitySpec(4.0e8; strength=1.0e-4, gamma0=1.0)),
            ("voltage, e0 == mc2", () -> ThinRFCavitySpec(4.0e8; voltage=1.0e6, e0=PMASS_EV, mc2=PMASS_EV)),
            ("strength, gamma0 = Inf", () -> ThinRFCavitySpec(4.0e8; strength=1.0e-4, gamma0=Inf)),
            ("strength, gamma0 = 1e200 (beta0 overflows)", () -> ThinRFCavitySpec(4.0e8; strength=1.0e-4, gamma0=1.0e200)),
            ("voltage, e0 = Inf", () -> ThinRFCavitySpec(4.0e8; voltage=1.0e6, e0=Inf, mc2=PMASS_EV)),
            ("accelerating, gamma0 = 1", () -> ThinAcceleratingCavitySpec(1.3e9; strength=1.0e-4, gamma0=1.0)),
            ("accelerating, e0 == mc2", () -> ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e6, e0=EMASS_EV, mc2=EMASS_EV)))
    for (label, f) in rows
        @testset let row = label
            m = _rp_msg(f)
            @test startswith(m, "ArgumentError: ") && occursin("a cavity's reference must be a moving particle of finite energy", m)
        end
    end
    # ... and the same refusal reaches the compile of a knob reference that resolves to rest.
    @knob rpr23.E0 = 2.5e9
    spec = ThinRFCavitySpec(4.0e8; voltage=1.0e6, e0=@knob_expr(rpr23.E0), mc2=PMASS_EV)
    set_knob!("rpr23.E0", PMASS_EV)
    @test occursin("a cavity's reference must be a moving particle of finite energy", _rp_msg(() -> compile_runtime(spec)))
    set_knob!("rpr23.E0", 2.5e9)
    @test compile_runtime(spec).gamma0 == 2.5e9 / PMASS_EV                               # the control compiles
    # A reference just above rest still constructs (the bound is strict, not wider).
    @test ThinRFCavitySpec(4.0e8; strength=1.0e-4, gamma0=1.0 + 1.0e-6) isa ElementSpec
end

@testset "Reference preparation: an all-Float32 accelerating chain executes; the chain check's tolerance is the cavities' own roundoff" begin
    # The API cleanup's neighbour review, lead R2-4: decision 4 let an all-Float32 cavity construct, and the
    # line's reference-chain check then refused two consistent ones at execute! by its fixed 1e-10 (rel 9.6e-8,
    # under one Float32 eps: the entry gamma0 of the second is rounded to Float32). Unfixed (5be9a7a) the
    # Float32 row was refused "cavity reference chain broken"; a real break (twice the gain) still is, in both types.
    for T in (Float64, Float32)
        m = T(EMASS_EV); E1 = T(2.5e9); V = T(1.0e8)
        chain(E2) = TrackingTask((ThinAcceleratingCavitySpec{T}(T(1.3e9); voltage=V, e0=E1, mc2=m, name="RP24_A1"),
                                  DriftSpec{T}(L=T(1.0), name="RP24_D"),
                                  ThinAcceleratingCavitySpec{T}(T(1.3e9); voltage=V, e0=E2, mc2=m, name="RP24_A2")))
        beam() = Beam(8, CPUThreadsExecutionPolicy(), T; charge=1, mc2=EMASS_EV, E0=Float64(E1), emit=(1e-9, 1e-9, 1e-6),
                      beta=(1.0, 1.0, 1.0), rng_id=Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000))
        @testset let type = T
            @test _rp_msg(() -> execute!(chain(E1 + V), beam(); turns=1)) == "ACCEPTED"
            @test occursin("cavity reference chain broken", _rp_msg(() -> execute!(chain(E1 + 2V), beam(); turns=1)))
        end
    end
end

# Two actions of different types and some size: a plan of mixed segments, as a ramped line's is.
struct _RpU3ActionA <: Octopus.AbstractBeamAction
    payload::NTuple{14,Float64}
end
struct _RpU3ActionB <: Octopus.AbstractBeamAction
    payload::NTuple{9,Int64}
end
Octopus.apply_action!(::Union{_RpU3ActionA,_RpU3ActionB}, ctx, rep) = nothing
_rp_u3_segment_bytes(rep, seg, ctx) = least_allocated(() -> Octopus._execute_tracking_segment_turn!(rep, seg, nothing, ctx))
_rp_u3_plan_bytes(rep, plan, ctx) = least_allocated(() -> Octopus._execute_tracking_plan_turn!(rep, plan, nothing, ctx))

@testset "Reference preparation: the plan loop boxes no segment, so a ramped line's per-turn bytes are its segments' own" begin
    # Owner decision 5: the prepared ramp route's residual 16 bytes per turn were located by an allocation profile
    # (`Profile.Allocs`, the perf6 fixture): the plan loop took each segment of a mixed plan by a runtime index and
    # boxed it every turn, and review lead R6-1's `epochs` field grew the boxed ramp `ActionSegment` from 120 to
    # 128 bytes, one GC size class (272 -> 288 bytes measured). The loop is unrolled: a turn of the plan allocates
    # exactly what its segments allocate, measured on one plan of two mixed action segments.
    plan = (Octopus.ActionSegment(ScheduledAction(_RpU3ActionA(ntuple(float, 14)), AlwaysSchedule())),
            Octopus.ActionSegment(ScheduledAction(_RpU3ActionB(ntuple(identity, 9)), AlwaysSchedule())))
    rep = _rp_beam(Float64, ReferenceParticle(:proton; E0=2.5e9)).rep
    ctx = TrackingContext(; turn=3)
    for _ in 1:3
        _rp_u3_plan_bytes(rep, plan, ctx); foreach(s -> _rp_u3_segment_bytes(rep, s, ctx), plan)
    end
    own = _rp_u3_segment_bytes(rep, plan[1], ctx) + _rp_u3_segment_bytes(rep, plan[2], ctx)
    @test _rp_u3_plan_bytes(rep, plan, ctx) == own
end

# Plan step 4, unit B2 (docs/todo.md, "A thin cavity's stored reference key on the other route is refused only at
# compile, without the placement's path"; lead R2-8 of the API cleanup's review). A reference key the cavity's
# stored route never reads (`e0` or `voltage` on a strength-built cavity, or its `charge` without `mc2` since unit CP,
# `gamma0` or `strength`
# on a voltage-built one, `mc2` or `charge` on the physical-input form without `e0`) was accepted by every
# override route and refused only at `compile_runtime`, naming the element type but not the placement. The
# compile's rule (`_rf_normalized`) now also runs at the door of every override route on the merged state the
# placement would compile, so the refusal names the placement and nothing is stored; the pair a route takes
# together (`with_overrides`' table) is judged together.
@testset "Reference preparation: a thin cavity's reference key its stored route never reads is refused at the override door with the placement's path" begin
    P = PMASS_EV
    b, g = reference_beta_gamma(275.0e9, P)
    for K in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
        mk() = (K(4.0e8; strength=1.0e-4, gamma0=g, name="C"), K(4.0e8; voltage=1.0e6, e0=275.0e9, mc2=P, name="V"),
                K(4.0e8; voltage=1.0e6, name="PI"))
        line = BeamLine("RPS", DriftSpec(L=1.0), mk()...)
        lat = Lattice(line)
        text = machine_toml(Machine("RPSM"; lattices=(lat,)))
        # (a strength-built cavity's `charge` without `mc2` names no particle: the strength route's particle rule since
        # rounding-triage unit CP, the owner's answer 11 of 2026-12-08; `mc2` and `charge` beside `gamma0` are legal)
        cases = (("RPS/C", :charge, -1, "`charge` on the strength route without `mc2`"),
                 ("RPS/C", :e0, 275.0e9, "`strength` with `e0`"),
                 ("RPS/C", :voltage, 1.0e6, "both `voltage` and `strength`"),
                 ("RPS/V", :gamma0, 300.0, "both `voltage` and `gamma0`"),
                 ("RPS/V", :strength, 1.0e-4, "both `voltage` and `strength`"),
                 ("RPS/PI", :mc2, P, "`voltage` and `mc2` without `e0`"),
                 ("RPS/PI", :charge, -1, "`voltage` and `charge` without `e0`"))
        for (path, key, val, says) in cases
            @testset let case = "$(nameof(K)) $(path).$(key)"
                i = findfirst(e -> entry_path(e) == path, line_entries(line))
                mw = _rp_msg(() -> with_overrides(lat, path => Dict{Symbol,Any}(key => val)))
                @test occursin(says, mw) && occursin("placement $(path)", mw)
                ent = line_entries(line)[i]
                ma = _rp_msg(() -> setproperty!(ent, key, val))
                @test occursin(says, ma) && occursin("placement $(path)", ma) && !haskey(ent.overrides, key)
                spec = mk()[i - 1]
                ms = _rp_msg(() -> setproperty!(spec, key, val))
                @test occursin(says, ms) && !hasparam(spec, key)
                doc = Octopus.TOML.parse(text)
                lid = doc["lattices"]["RPS"]["line"]
                members = doc["lattices"]["RPS"]["lines"][lid]["members"]
                members[i]["overrides"] = Dict(String(key) => val)
                mt = _rp_msg(() -> parse_machine(sprint(Octopus.TOML.print, doc)))
                @test occursin(says, mt) && occursin("overrides", mt) && occursin(members[i]["ref"], mt)
            end
        end
        # The controls, on a line no refused assignment above could have touched: the key the route reads is
        # taken; the physical-input form's energy, given with `with_overrides` as one table or assigned `e0`
        # first, is the voltage route, compiled
        lat = Lattice(BeamLine("RPS", DriftSpec(L=1.0), mk()...))
        @test compile_runtime(line_entries(with_overrides(lat, "RPS/C" => (; gamma0=300.0)).line)[2]).gamma0 === 300.0
        v = with_overrides(lat, "RPS/PI" => (; mc2=P, e0=275.0e9))
        @test compile_runtime(line_entries(v.line)[4]).gamma0 === g
        fresh = BeamLine("RPS2", DriftSpec(L=1.0), K(4.0e8; voltage=1.0e6, name="PI"))
        line_entries(fresh)[2].e0 = 275.0e9
        line_entries(fresh)[2].mc2 = P
        @test compile_runtime(line_entries(fresh)[2]).gamma0 === g
        @test compile_runtime(line_entries(with_overrides(lat, "RPS/V" => (; e0=300.0e9)).line)[3]).gamma0 > g
    end
end

# Plan step 6, the owner's answer 7 of 2026-12-07 (plan step 5b's review, leads R1-4 and R1-5, pre-existing): the
# PTC finite-length cavities (`RFCavitySpec`, `CrabCavitySpec`) were outside the reference-chain validator and the
# ramp's cavity checks: a declared `gamma0` downstream of an accelerating cavity, or disagreeing with another
# cavity's reference in one line, or a plain (or another knob's) `gamma0` beside a `reference_program`, was accepted
# where the thin ring cavity was refused. The kinds both checks walk are derived from the registry
# (`_REFERENCE_CHAIN_KINDS`: every kind whose stored reference keys hold `gamma0`), compared here with an
# independent enumeration (the kinds whose schema declares a `gamma0` parameter), and each non-thin kind of that
# enumeration is probed through the validator and the ramp, every refusal by name with a remedy that, built as
# written, is accepted.
@testset "Reference chain: every kind that declares a reference is walked, a PTC cavity refused by name where its thin twin is (plan step 6, the owner's answer 7)" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    declaring = Set(k for (k, m) in O.ELEMENT_META_BY_KIND if haskey(m.parameters, :gamma0))
    thin = Set((:thin_rf_cavity, :thin_accelerating_cavity))
    @test length(declaring) >= 4 && issubset(thin, declaring)
    @test Set(O._REFERENCE_CHAIN_KINDS) == declaring
    @test Set(O._PTC_REFERENCE_KINDS) == setdiff(declaring, thin)
    cpu = CPUThreadsExecutionPolicy(threads=1)
    ref = ReferenceParticle(:proton; E0=3.2 * O.PMASS_EV)
    coords() = Phase6DRep([2.0e-3, -1.0e-3], [4.0e-4, 1.0e-4], [-3.0e-3, 1.0e-3], [2.0e-4, -1.0e-4], [4.0e-3, -2.0e-3],
                          [1.0e-3, -5.0e-4])
    beam() = Beam(coords(), CPUThreadsBackend; reference=ref, npart=1.0e10)
    run(line) = msg(() -> execute!(TrackingTask(line; policy=cpu, loss_report=false), beam(); turns=1))
    acc = ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ref)
    thin_at(g) = ThinRFCavitySpec(197.0e6; strength=1e-3, gamma0=g)
    # the thin twin, the rule's model: refused downstream of the accelerating cavity at the entry gamma
    @test occursin("cavity reference chain broken", run((acc, DriftSpec(L=1.0), thin_at(3.2))))
    @knob refchain6.E0 = 3.0e9
    @knob refchain6.other = 3.2
    try
        for k in sort!(collect(setdiff(declaring, thin)); by=string)
            meta = O.ELEMENT_META_BY_KIND[k]
            ctor = meta.friendly_constructor
            name = string(nameof(ctor))
            base = delete!(copy(O.params(meta.example)), :gamma0)
            cav(; kw...) = ctor(; base..., kw...)
            @testset let kind = k
                # (1) Downstream of an accelerating cavity, a declared gamma0 at the ENTRY reference is refused by
                #     name, the remedy (the local reference, as the message writes it) accepted; upstream accepted.
                m = run((acc, DriftSpec(L=1.0), cav(; gamma0=3.2)))
                @test occursin("cavity reference chain broken at the ring cavity at s = 1.0", m) && occursin("a $(name)", m) &&
                      occursin("gamma0 = 3.2", m)
                mm = match(r"Give it the local reference: \w+\(\.\.\.; gamma0 = ([0-9.e+-]+)\)", m)
                local_g = mm === nothing ? NaN : parse(Float64, mm[1])
                @test local_g > 3.2
                isnan(local_g) || @test run((acc, DriftSpec(L=1.0), cav(; gamma0=local_g))) == "ACCEPTED"
                @test run((cav(; gamma0=3.2), DriftSpec(L=1.0), acc)) == "ACCEPTED"
                # (2) In a ring, two declared references in one line: refused, beside a thin cavity and beside a
                #     second cavity of the kind, either order; equal references accepted.
                @test occursin("cavity reference chain broken", run((thin_at(3.2), DriftSpec(L=1.0), cav(; gamma0=100.0))))
                @test occursin("cavity reference chain broken", run((cav(; gamma0=100.0), DriftSpec(L=1.0), thin_at(3.2))))
                @test occursin("cavity reference chain broken", run((cav(; gamma0=3.2), DriftSpec(L=1.0), cav(; gamma0=100.0))))
                @test run((thin_at(3.2), DriftSpec(L=1.0), cav(; gamma0=3.2))) == "ACCEPTED"
                # ... the physical-input form takes the beam's reference (3.2): beside a thin cavity declaring 100,
                #     refused; since plan step 8 (the owner's answer 9) the beam is the chain's entry link, so the thin
                #     cavity is refused against the beam, first, whichever order; beside one declaring 3.2, accepted.
                mp = run((thin_at(100.0), DriftSpec(L=1.0), cav()))
                @test occursin("cavity reference chain broken at its entry, the executing beam", mp) &&
                      occursin("ThinRFCavitySpec", mp)
                mp = run((cav(), DriftSpec(L=1.0), thin_at(100.0)))
                @test occursin("cavity reference chain broken at the ring cavity at s = ", mp) &&
                      occursin("(cavity 2 of 2): it declares gamma0 = 100.0", mp)
                @test run((thin_at(3.2), DriftSpec(L=1.0), cav())) == "ACCEPTED"
                # ... a knob-built gamma0 is read at its resolved value
                set_knob!("refchain6.other", 100.0)
                @test occursin("cavity reference chain broken", run((thin_at(3.2), DriftSpec(L=1.0), cav(; gamma0=@knob_expr(refchain6.other)))))
                set_knob!("refchain6.other", 3.2)
                @test run((thin_at(3.2), DriftSpec(L=1.0), cav(; gamma0=@knob_expr(refchain6.other)))) == "ACCEPTED"
                # (3) Beside a reference_program: a plain gamma0 and another knob's are refused by name, the ramp's
                #     reference (the remedy as written) accepted, as is the physical-input refusal of plan step 5b.
                rref = ReferenceParticle(:proton; E0=@knob_expr(refchain6.E0))
                prog = [3.2 * O.PMASS_EV * (1 + 0.2n) for n in 0:9]
                @knob refchain6.E0 = TurnProgram(prog)
                go(c) = (
                         msg(() -> execute!(TrackingTask((DriftSpec(L=0.5), c); reference_program=rref,
                                                         policy=cpu, loss_report=false), beam(); turns=4)))
                mr = go(cav(; gamma0=3.2))
                @test occursin("the $(name) at s = 0.5 m declares gamma0 = 3.2, a plain number, beside a reference_program", mr) &&
                      occursin("reference = ref", mr)
                mo = go(cav(; gamma0=@knob_expr(refchain6.other)))
                @test occursin("does not depend on the reference_program's knob", mo) && occursin(name, mo)
                @test occursin("plain number", go(cav()))
                # plan step 7 (the owner's answer 12 of 2026-12-07): the strength route on the ramp's reference keeps a
                # plain strength, refused by name; the voltage route on it (the remedy the refusal writes) is accepted
                ms = go(cav(; reference=rref))
                @test occursin("a plain number, beside a reference_program", ms) && occursin("reference = ref", ms)
                vbase = Dict{Symbol,Any}(k2 => v for (k2, v) in base if !(k2 in O._ptc_strength_keys(k)))
                for vk in O._ptc_voltage_keys(k)
                    vbase[vk] = 2.0e5
                end
                @test go(ctor(; vbase..., reference=rref)) == "ACCEPTED"
            end
        end
    finally
        reset_knobs!()
    end
end

# Plan step 6, the owner's answer 6 of 2026-12-07: the stored-`nothing` split on a cavity's reference keys is kept
# (plan step 5b's lead R1-3 and its review's R1-14): stored where the spec holds no value it reads as absent,
# written over a stored value it is refused, the constructor keyword is refused. One statement
# (`_REFERENCE_KEY_NOTHING_RULE`) is stated at every consumer (the F-99 rule): every reference key's
# `ParamMeta.meaning` and every constructor docstring of a kind that stores one, both derived here from
# `_class_form_reference_keys` over the registry; and the three behaviours hold as stated, on each such kind.
@testset "Reference keys: the stored-nothing split is stated at every consumer and holds as stated (plan step 6, the owner's answer 6)" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    flat(x) = replace(string(x), r"\s+" => " ")
    rule = flat(O._REFERENCE_KEY_NOTHING_RULE)
    kinds = sort!([k for (k, m) in O.ELEMENT_META_BY_KIND if !isempty(O._class_form_reference_keys(Val(k)))]; by=string)
    @test length(kinds) >= 4
    missing_meaning = Tuple{Symbol,Symbol}[]
    missing_doc = Symbol[]
    for k in kinds
        meta = O.ELEMENT_META_BY_KIND[k]
        for key in O._class_form_reference_keys(Val(k))
            occursin(rule, flat(meta.parameters[key].meaning)) || push!(missing_meaning, (k, key))
        end
        occursin(rule, flat(Base.Docs.doc(meta.friendly_constructor))) || push!(missing_doc, k)
    end
    @test isempty(missing_meaning)
    @test isempty(missing_doc)
    # The behaviours, on each kind's example (a spec storing `gamma0`, the key every such kind stores; for the thin
    # kinds the strength route's): stored on a spec without the key, absent; written over the stored value, refused
    # by name on the assignment and the placement routes; the constructor keyword, refused by name.
    ref = ReferenceParticle(:proton; E0=3.2 * O.PMASS_EV)
    for k in kinds
        meta = O.ELEMENT_META_BY_KIND[k]
        ctor = meta.friendly_constructor
        @testset let kind = k
            ex = k in (:thin_rf_cavity, :thin_accelerating_cavity) ? ctor(1.97e8; strength=1.0e-3, gamma0=5.0) :
                 ctor(; delete!(copy(O.params(meta.example)), :gamma0)..., gamma0=5.0)
            @test getparam(ex, :gamma0) == 5.0
            p = delete!(copy(O.params(ex)), :gamma0)
            @test !hasparam(ElementSpec{k}(merge(p, Dict{Symbol,Any}(:gamma0 => nothing))), :gamma0)      # absent
            s = ElementSpec{k}(copy(O.params(ex)))
            @test occursin("would drop the `gamma0 = 5.0`", msg(() -> (s.gamma0 = nothing))) && s.gamma0 == 5.0
            @test occursin("would drop the `gamma0 = 5.0`", msg(() -> set_param!(s, :gamma0, nothing)))
            line = BeamLine("RKN", s)
            @test occursin("would drop the `gamma0 = 5.0`", msg(() -> (line_entries(line)[1].gamma0 = nothing)))
            @test occursin("would drop the `gamma0 = 5.0`", msg(() -> with_overrides(Lattice(BeamLine("RKN", s)),
                                                                                    entry_path(line_entries(line)[1]) => (gamma0 = nothing,))))
            kw = k in (:thin_rf_cavity, :thin_accelerating_cavity) ? msg(() -> ctor(1.97e8; strength=1.0e-3, gamma0=nothing)) :
                 msg(() -> ctor(; delete!(copy(O.params(meta.example)), :gamma0)..., gamma0=nothing))
            @test occursin("gamma0", kw) && kw != "ACCEPTED"
        end
    end
end

# Plan step 8, the owner's answer 9 of 2026-12-08: a cavity whose declared reference (species or energy) differs
# from the executing beam's is refused by name. The beam is the reference chain's entry link
# (`_chain_beam_link`, src/tasks/Tasks.jl): the first declaring cavity holds the beam's Lorentz factor by the
# chain's own tolerance, every cavity declaring a particle (a stored mc2 and charge: the voltage route's, or the
# strength route's beside gamma0 since rounding-triage unit CP) holds the beam's.
# The kinds are derived from the registry (`_REFERENCE_CHAIN_KINDS`); each is built on a reference by its class
# form from its registry example, so the example's route is the one probed.
@testset "Reference chain: the executing beam is the chain's entry link, a cavity of another species or energy refused by name with both references, every declaring kind and every tracking route (plan step 8, the owner's answer 9)" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    ref = ReferenceParticle(:proton; E0=275.0e9)
    beam(r=ref; T=Float64) = _rp_beam(T, r; n=8, rng_id=61081)
    run(line, b=beam(); turns=1) = msg(() -> execute!(TrackingTask(line; policy=cpu, loss_report=false), b; turns=turns))
    @test !isempty(O._REFERENCE_CHAIN_KINDS)
    for k in O._REFERENCE_CHAIN_KINDS
        meta = O.ELEMENT_META_BY_KIND[k]
        ctor = meta.friendly_constructor
        name = string(nameof(ctor))
        on(r) = ctor(meta.example; name="cv8", reference=r)       # the class form: the example on reference r
        @testset let kind = k
            # (1) the energy: built on the beam's reference accepted; on 100 GeV protons refused, naming the cavity,
            #     both references and the remedy, which runs as written
            @test run((on(ref),)) == "ACCEPTED"
            m = run((DriftSpec(L=1.0), on(ReferenceParticle(:proton; E0=100.0e9))))
            @test occursin("cavity reference chain broken at its entry, the executing beam", m) && occursin(name, m) &&
                  occursin("s = 1.0 m", m) && occursin("E0 = 2.75e11", m) &&
                  occursin("gamma0 = $(Float64(O.reference_gamma(ref)))", m) && occursin("reference = beam.reference", m)
            b = beam()
            @test run((DriftSpec(L=1.0), on(b.reference)), b) == "ACCEPTED"
            # (2) the species, every kind: built with `reference` either route stores the particle (the voltage route
            #     its mc2 and charge; the strength route beside gamma0 since rounding-triage unit CP, the owner's
            #     answer 11 of 2026-12-08: until then this was skipped for the strength-built examples); electrons at
            #     the beam's energy refused by name
            spec = on(ReferenceParticle(:electron; E0=275.0e9))
            @test O.hasparam(spec, :mc2)
            ms = run((spec,))
            @test occursin("cavity reference chain broken: the", ms) && occursin("declares the particle charge -1.0", ms) &&
                  occursin("mc2 = $(O.EMASS_EV) eV", ms) && occursin("mc2 9.3827208943e8 eV", ms) && occursin(name, ms)
            # (3) the cached line: a second beam of another energy recompiles and is refused (the cache keys a line
            #     holding a declaring cavity on the reference, `_has_reference_cavity`); a bare representation has no
            #     reference and no check (each window from turn 0: an accelerating line is single-pass)
            task = TrackingTask((on(ref),); policy=cpu, loss_report=false)
            @test msg(() -> execute!(task, beam(); turns=1, start_turn=0)) == "ACCEPTED"
            @test occursin("at its entry, the executing beam",
                           msg(() -> execute!(task, beam(ReferenceParticle(:proton; E0=100.0e9)); turns=1, start_turn=0)))
            @test msg(() -> execute!(task, beam().rep; turns=1, start_turn=0)) == "ACCEPTED"
        end
    end
    @test Octopus._has_reference_cavity((DriftSpec(L=1.0), BeamLine("cell", ThinRFCavitySpec(400.0e6; voltage=1.0e5, reference=ref)))) &&
          !Octopus._has_reference_cavity((DriftSpec(L=1.0),))
    # (4) the tolerance: the chain's own, 1e-10 relative plus four units of roundoff of the cavity's type
    g = Float64(O.reference_gamma(ref))
    strength_at(g0; T=Float64) = RFCavitySpec{T}(; L=0.6, frequency=197.0e6, strength=1.0e-6, gamma0=g0, nst=2)
    @test run((strength_at(g * (1 + 5.0e-11)),)) == "ACCEPTED"
    @test occursin("at its entry", run((strength_at(g * (1 + 1.0e-9)),)))
    @test run((strength_at(g; T=Float32),), beam(; T=Float32)) == "ACCEPTED"          # gamma0 narrowed to Float32
    @test occursin("at its entry", run((strength_at(g * (1 + 1.0e-5); T=Float32),), beam(; T=Float32)))
    # (5) the physical-input form takes the beam's reference: nothing to refuse
    @test run((ThinRFCavitySpec(400.0e6; voltage=1.0e5), RFCavitySpec(; L=0.6, frequency=197.0e6, voltage=1.0e5))) == "ACCEPTED"
    # (6) an accelerating line: the entry is the beam's; after the single pass the beam's reference is the exit, so a
    #     re-run from turn 0 (a phase-space reset restores the coordinates, not the reference) is refused by name
    acc = ThinAcceleratingCavitySpec(1.3e9; voltage=2.0e7, reference=ref)
    b = beam()
    task = TrackingTask((PhaseSpaceResetSpec(), acc); policy=cpu, loss_report=true)
    @test msg(() -> execute!(task, b; turns=1, start_turn=0)) == "ACCEPTED" && b.reference.E0 > ref.E0
    @test occursin("at its entry, the executing beam", msg(() -> execute!(task, b; turns=1, start_turn=0)))
    # (7) under a reference_program the ramp's entrance check speaks first (beam against program, species and energy),
    #     so its message names the program; then every cavity declaring a particle is held to the beam's species
    #     by the ramp's run check (a flat electron mc2 beside the ramp's knob energy)
    @knob rp8cv.E0 = 3.0e9
    try
        rref = ReferenceParticle(:proton; E0=@knob_expr(rp8cv.E0))
        prog = [3.0e9 + 1.0e6 * i for i in 0:3]
        @knob rp8cv.E0 = TurnProgram(prog)
        ramped(c, r) = msg(() -> execute!(
            TrackingTask((DriftSpec(L=10.0),c); reference_program=rref, policy=cpu, loss_report=false),
            beam(r); turns=2))
        @test ramped(ThinRFCavitySpec(197.0e6; voltage=1.0e5, reference=rref), ReferenceParticle(:proton; E0=3.0e9)) == "ACCEPTED"
        mr = ramped(ThinRFCavitySpec(197.0e6; voltage=1.0e5, reference=rref), ReferenceParticle(:proton; E0=4.0e9))
        @test occursin("program names", mr) && !occursin("at its entry", mr)
        @test occursin("program names", ramped(ThinRFCavitySpec(197.0e6; voltage=1.0e5, reference=rref),
                                              ReferenceParticle(:electron; E0=3.0e9)))
        @test occursin("declares the particle charge -1.0",
                       ramped(ThinRFCavitySpec(197.0e6; voltage=1.0e5, e0=@knob_expr(rp8cv.E0), mc2=EMASS_EV, charge=-1),
                              ReferenceParticle(:proton; E0=3.0e9)))
    finally
        reset_knobs!()
    end
    # (8) the strong-strong task: each line's cavities against its own beam
    solver = GaussianPoissonSolver{Float64}(; slicing=LongitudinalSlicing(nslices=1))
    ip = StrongStrongCollision(:rp8cv; poisson_solver=solver)
    refe = ReferenceParticle(:electron; E0=10.0e9)
    pair() = (beam(), _rp_beam(Float64, refe; n=8, rng_id=61082))
    ring_on(r) = ThinRFCavitySpec(400.0e6; voltage=1.0e5, reference=r)
    @test msg(() -> execute!(StrongStrongTask((ring_on(ref), ip), (ring_on(refe), ip); policy=cpu), pair()...; turns=1)) == "ACCEPTED"
    mss = msg(() -> execute!(StrongStrongTask((ring_on(ref), ip), (ring_on(ReferenceParticle(:electron; E0=18.0e9)), ip); policy=cpu),
                             pair()...; turns=1))
    @test occursin("at its entry, the executing beam", mss) && occursin("E0 = 1.0e10", mss)
    @test occursin("declares the particle charge -1.0",
                   msg(() -> execute!(StrongStrongTask((ring_on(refe), ip), (ring_on(refe), ip); policy=cpu), pair()...; turns=1)))
end

# Plan step 8, the owner's answer 8 of 2026-12-08: the PTC finite-length cavities align with the thin ring cavity:
# a strength GIVEN beside a reference_program is refused, zero included (plan step 7 exempted an exact zero); the
# strength keys' default is "not given" (`nothing`), the zero kick, never read beside a ramp; a given strength and
# no ramp compiles bit for bit as before.
@testset "PTC cavities: a strength given beside a reference_program is refused zero included, a strength not given is the zero kick, and the strength route compiles bit for bit (plan step 8, the owner's answer 8)" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    # the default of every PTC strength key is "not given", as the thin cavities' strength is
    for k in O._PTC_REFERENCE_KINDS, key in O._ptc_strength_keys(k)
        pm = O.ELEMENT_META_BY_KIND[k].parameters[key]
        @test pm.default === nothing && pm.type == Union{Nothing,Real}
    end
    @test O.ELEMENT_META_BY_KIND[:thin_rf_cavity].parameters[:strength].default === nothing
    # not given is the zero kick, bit for bit: absent, the `nothing` default stored, and an explicit zero
    base = (; L=0.6, frequency=197.0e6, strengthX=2.0e-3, phase=0.2, gamma0=3.2, nst=2)
    fields(op) = Tuple(getfield(op, f) for f in fieldnames(typeof(op)) if f !== :method)
    absent = compile_runtime(CrabCavitySpec(; base...))
    @test fields(absent) === fields(compile_runtime(CrabCavitySpec(; base..., strengthY=0.0))) ===
          fields(compile_runtime(ElementSpec{:crab_cavity}(; base..., strengthY=nothing)))
    @test absent.strengthY === 0.0
    @test compile_runtime(RFCavitySpec{Float32}(; L=0.6, frequency=197.0e6, strength=3.0e-3, gamma0=3.2)).strength === Float32(3.0e-3)
    # beside a ramp: every given strength key refused, zero included, named with the voltage remedy; a key not given
    # is not read (a knob strengthX reading the ramp's knob and no strengthY accepted)
    @knob rp8z.E0 = 3.0e9
    try
        ref = ReferenceParticle(:proton; E0=@knob_expr(rp8z.E0))
        prog = [3.0e9 + 1.0e6 * i for i in 0:3]
        @knob rp8z.E0 = TurnProgram(prog)
        go(c) = (
                 msg(() -> execute!(TrackingTask((DriftSpec(L=10.0), c); reference_program=ref,
                                                 policy=_RP_CPU, loss_report=false),
                                    _rp_beam(Float64, ReferenceParticle(:proton; E0=3.0e9)); turns=2)))
        for (k, ctor) in ((:rf_cavity, RFCavitySpec), (:crab_cavity, CrabCavitySpec)), key in O._ptc_strength_keys(k), z in (0.0, 0, -0.0)
            m = go(ctor(; L=0.6, frequency=197.0e6, nst=2, reference=ref, key => z))
            @test occursin("declares $(key) = $(repr(z)), a plain number, beside a reference_program", m) && occursin("voltage", m)
            @test O._ramp_required_keys(ctor(; L=0.6, frequency=197.0e6, reference=ref, key => z)) == (:gamma0, key)
        end
        kx = @knob_expr(2.0e-3 + 0 * rp8z.E0)
        @test go(CrabCavitySpec(; L=0.6, frequency=197.0e6, nst=2, reference=ref, strengthX=kx)) == "ACCEPTED"
        @test O._ramp_required_keys(CrabCavitySpec(; L=0.6, frequency=197.0e6, reference=ref, strengthX=kx)) == (:gamma0, :strengthX)
        @test O._ramp_required_keys(ElementSpec{:crab_cavity}(; L=0.6, frequency=197.0e6, gamma0=3.2, strengthX=kx,
                                                               strengthY=nothing)) == (:gamma0, :strengthX)
    finally
        reset_knobs!()
    end
    # the snapshot: a crab with one strength given round-trips, the other key not given (the writer refuses what
    # its reader refuses: neither refuses a not-given key)
    lat = Lattice(BeamLine("rp8z", CrabCavitySpec(; base...)))
    back = getfield(only(line_entries(parse_machine(machine_toml(Machine(lat)))[:rp8z].line)), :spec)
    @test !O.hasparam(back, :strengthY) && fields(compile_runtime(back)) === fields(absent)
end

# Plan step 8, fix unit FX-CV (reviewer leads R1-4, R1-5): the beam link's tolerance is the rounding of the narrower of
# the precisions the two references were GIVEN in (`_declared_reference_eps`: a cavity's Float32 inputs, on an untyped
# Float64-compiled cavity, are held at 4 eps(Float32), Float64 inputs at 4 eps(Float64)); and under a reference_program the
# declared ENERGY is held to the beam's at the window's first turn, after the ramp's own checks, so a key that reads
# the ramp's knob at another energy is refused by name.
@testset "Reference chain: the beam link's tolerance follows the precision the references were given in, and a ramped cavity's declared energy is held to the beam's (FX-CV, R1-4, R1-5)" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    ref = ReferenceParticle(:proton; E0=275.0e9)
    beam(r=ref; T=Float64) = _rp_beam(T, r; n=8, rng_id=61091)
    run(line, b=beam()) = msg(() -> execute!(TrackingTask(line; policy=cpu, loss_report=false), b; turns=1))
    P = PMASS_EV
    ref32 = ReferenceParticle(; charge=1, mc2=Float64(Float32(P)), E0=Float64(275.0f9))   # a beam from Float32 numbers
    # given Float32, compiled Float64 (the untyped all-Float32 voltage routes): accepted on both beams
    for (label, c) in (("thin ring", ThinRFCavitySpec(400.0f6; voltage=1.0f5, e0=275.0f9, mc2=Float32(P), charge=1)),
                       ("thin accelerating", ThinAcceleratingCavitySpec(1.3f9; voltage=1.0f7, e0=275.0f9, mc2=Float32(P), charge=1)),
                       ("PTC ring", RFCavitySpec(; L=0.6f0, frequency=197.0f6, voltage=1.0f5, e0=275.0f9, mc2=Float32(P), charge=1, nst=2)))
        @testset let case = label
            @test O._declared_reference_eps(c) == Float64(eps(Float32))
            @test run((c,)) == "ACCEPTED"
            @test run((c,), beam(ref32)) == "ACCEPTED"
        end
    end
    # given Float64, compiled Float32 (the typed forms), on Float32 beams: accepted, as before
    @test run((ThinRFCavitySpec{Float32}(400.0e6; voltage=1.0e5, e0=275.0e9, mc2=P, charge=1),), beam(; T=Float32)) == "ACCEPTED"
    @test run((CrabCavitySpec{Float32}(; L=0.6, frequency=197.0e6, voltageX=1.0e5, e0=275.0e9, mc2=P, charge=1, nst=2),),
              beam(; T=Float32)) == "ACCEPTED"
    # the untyped STRENGTH route stores its gamma0 at the precision given, on every reference-declaring kind by one
    # rule (`_stored_reference_input`; plan step 8, FX-CV2, R1b-4: until then the thin cavities promoted a Float32
    # gamma0 to Float64 and were refused where the PTC twin was accepted): the kinds from the registry, each built on
    # the strength route by its constructor with a Float32 gamma0, store a Float32, compile one beta0, and are
    # accepted on the beam whose gamma it rounds
    g32 = Float32(275.0e9 / P)
    twins = Dict(:thin_rf_cavity => ThinRFCavitySpec(400.0e6; strength=1.0e-6, gamma0=g32),
                 :thin_accelerating_cavity => ThinAcceleratingCavitySpec(1.3e9; strength=1.0e-6, gamma0=g32),
                 :rf_cavity => RFCavitySpec(; L=0.6, frequency=197.0e6, strength=1.0e-6, gamma0=g32),
                 :crab_cavity => CrabCavitySpec(; L=0.6, frequency=197.0e6, strengthX=1.0e-6, gamma0=g32))
    @test Set(keys(twins)) == Set(O._REFERENCE_CHAIN_KINDS)
    beta0s = Float64[]
    for (k, c) in twins
        @testset let kind = k
            @test O.param(c, :gamma0) === g32 && O._declared_reference_eps(c) == Float64(eps(Float32))
            @test run((c,)) == "ACCEPTED"
            push!(beta0s, Float64(compile_runtime(c).beta0))
        end
    end
    @test allequal(beta0s)
    @test O._stored_reference_input(Float64, g32) === g32 && O._stored_reference_input(Float64, 3) === 3.0
    # given and compiled Float64: the Float64 rule, 1e-9 off refused; given Float32, 1e-5 off refused
    @test O._declared_reference_eps(ThinRFCavitySpec(400.0e6; voltage=1.0e5, e0=275.0e9, mc2=P, charge=1)) == eps(Float64)
    @test occursin("at its entry", run((ThinRFCavitySpec(400.0e6; voltage=1.0e5, e0=275.0e9 * (1 + 1.0e-9), mc2=P, charge=1),)))
    @test occursin("at its entry", run((ThinRFCavitySpec(400.0f6; voltage=1.0f5, e0=Float32(275.0e9 * (1 + 1.0e-5)),
                                                        mc2=Float32(P), charge=1),)))
    # R1-5: under a ramp, a key that reads the ramp's knob at another energy is refused at the window's first turn
    @knob rp8fx.E0 = 3.0e9
    try
        rref = ReferenceParticle(:proton; E0=@knob_expr(rp8fx.E0))
        prog = [3.0e9 + 1.0e6 * i for i in 0:3]
        @knob rp8fx.E0 = TurnProgram(prog)
        ramped(c) = msg(() -> execute!(
            TrackingTask((DriftSpec(L=10.0),c); reference_program=rref, policy=cpu, loss_report=false),
            beam(ReferenceParticle(:proton; E0=3.0e9)); turns=2))
        @test ramped(ThinRFCavitySpec(197.0e6; voltage=1.0e5, reference=rref)) == "ACCEPTED"
        @test ramped(ThinRFCavitySpec(197.0e6; voltage=1.0e5, e0=@knob_expr(rp8fx.E0), mc2=P, charge=1)) == "ACCEPTED"
        @test ramped(CrabCavitySpec(; L=0.6, frequency=197.0e6, voltageX=1.0e5, reference=rref, nst=2)) == "ACCEPTED"
        for (label, c) in (("e0 the knob plus 1 GeV", ThinRFCavitySpec(197.0e6; voltage=1.0e5, e0=@knob_expr(rp8fx.E0 + 1.0e9), mc2=P, charge=1)),
                           ("p0c spelled as e0", ThinRFCavitySpec(197.0e6; voltage=1.0e5, e0=@knob_expr(sqrt(rp8fx.E0^2 - 938.27208943e6^2)),
                                                                   mc2=P, charge=1)),
                           ("PTC e0 the knob plus 1 GeV", RFCavitySpec(; L=0.6, frequency=197.0e6, voltage=1.0e5,
                                                                       e0=@knob_expr(rp8fx.E0 + 1.0e9), mc2=P, charge=1, nst=2)))
            @testset let case = label
                m = ramped(c)
                @test occursin("cavity reference chain broken at its entry, the executing beam", m) && occursin("E0 = 3.0e9", m)
            end
        end
    finally
        reset_knobs!()
    end
end

# Plan step 8, fix unit FX-CV2 (reviewer lead R1b-1): every remedy the beam-versus-cavity refusals print is accepted on
# the route that printed it. Off a ramp: the beam's reference (`reference = beam.reference`), the beam's gamma0 beside
# a strength, the physical-input form, and the beam rebuilt on the cavity's reference (printed as a ReferenceParticle
# to paste); beside a reference_program: the ramp's own remedy only, the voltage route on the ramp's reference (the
# off-ramp remedies are refused by the ramp's checks, and none of them is printed there). Each remedy is built as the
# message writes it and run through the same check.
@testset "Reference chain: every remedy the beam-versus-cavity refusal prints runs on the route that printed it, off and beside a reference_program (FX-CV2, R1b-1)" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    beam(r) = _rp_beam(Float64, r; n=8, rng_id=61095)
    run(line, b) = msg(() -> execute!(TrackingTask(line; policy=cpu, loss_report=false), b; turns=1))
    ref = ReferenceParticle(:proton; E0=275.0e9)
    P = PMASS_EV
    # the pasteable reference the message prints
    printed_ref(m) = (mm = match(r"ReferenceParticle\(; charge = ([-0-9.e+]+), mc2 = ([-0-9.e+]+), gamma0 = ([-0-9.e+]+)\)", m);
                      mm === nothing ? nothing :
                      ReferenceParticle(; charge=parse(Float64, mm[1]), mc2=parse(Float64, mm[2]), gamma0=parse(Float64, mm[3])))
    printed_gamma(m) = (mm = match(r"or gamma0 = ([-0-9.e+]+) beside its strength", m); mm === nothing ? nothing : parse(Float64, mm[1]))
    # (1) off a ramp, the energy refusal, both routes of every kind (strength-route kinds at gamma0 100, voltage-route
    #     kinds at 100 GeV): every printed remedy runs
    cases = (("thin ring, strength", (; kw...) -> ThinRFCavitySpec(400.0e6; strength=1.0e-6, kw...), (; gamma0=100.0), true),
             ("thin ring, voltage", (; kw...) -> ThinRFCavitySpec(400.0e6; voltage=1.0e5, kw...), (; e0=100.0e9, mc2=P), false),
             ("thin accelerating, voltage", (; kw...) -> ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e7, kw...), (; e0=100.0e9, mc2=P), false),
             ("PTC ring, strength", (; kw...) -> RFCavitySpec(; L=0.6, frequency=197.0e6, strength=1.0e-6, kw...), (; gamma0=100.0), true),
             ("PTC crab, voltage", (; kw...) -> CrabCavitySpec(; L=0.6, frequency=197.0e6, voltageX=1.0e5, kw...), (; e0=100.0e9, mc2=P), false))
    for (label, make, wrong, strength_route) in cases
        @testset let case = label
            bad = make(; wrong...)
            m = run((bad,), beam(ref))
            @test occursin("at its entry, the executing beam", m)
            @test occursin("reference = beam.reference", m)
            b = beam(ref)
            @test run((make(; reference=b.reference),), b) == "ACCEPTED"
            # the physical-input form as printed: a thin cavity's voltage alone, a PTC cavity with no reference input
            pinput = occursin("give it its voltage alone, ThinRFCavitySpec(...; voltage = <volts>)", m) ?
                     ThinRFCavitySpec(400.0e6; voltage=1.0e5) :
                     occursin("give it its voltage alone, ThinAcceleratingCavitySpec(...; voltage = <volts>)", m) ?
                     ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e7) :
                     occursin("give it no reference input", m) ? make() : nothing
            @test pinput !== nothing && run((pinput,), beam(ref)) == "ACCEPTED"
            g = printed_gamma(m)
            @test (g !== nothing) == strength_route
            g === nothing || @test run((make(; gamma0=g),), beam(ref)) == "ACCEPTED"
            r = printed_ref(m)
            @test r !== nothing && run((bad,), beam(r)) == "ACCEPTED"                      # the beam on the cavity's reference
        end
    end
    # (2) off a ramp, the species refusal: the beam's reference, the voltage alone, a beam of the cavity's species
    let make = (; kw...) -> ThinRFCavitySpec(400.0e6; voltage=1.0e5, kw...)
        bad = make(; e0=275.0e9, mc2=EMASS_EV, charge=-1)
        m = run((bad,), beam(ref))
        @test occursin("declares the particle charge -1.0", m) && occursin("voltage = <volts>, reference = beam.reference", m)
        b = beam(ref)
        @test run((make(; reference=b.reference),), b) == "ACCEPTED" && run((make(),), beam(ref)) == "ACCEPTED"
        r = printed_ref(m)
        @test r !== nothing && r.charge == -1 && run((bad,), beam(r)) == "ACCEPTED"
    end
    # (3) beside a reference_program: the energy and the species refusals print the ramp's remedy only, and it runs
    @knob rp8fx2.E0 = 3.0e9
    try
        rref = ReferenceParticle(:proton; E0=@knob_expr(rp8fx2.E0))
        prog = [3.0e9 + 1.0e6 * i for i in 0:3]
        @knob rp8fx2.E0 = TurnProgram(prog)
        ramped(c) = (
                     msg(() -> execute!(TrackingTask((DriftSpec(L=10.0), c); reference_program=rref,
                                                     policy=cpu, loss_report=false), beam(ReferenceParticle(:proton; E0=3.0e9)); turns=2)))
        for (label, bad, remedy, fixed) in (
                ("thin energy", ThinRFCavitySpec(197.0e6; voltage=1.0e5, e0=@knob_expr(rp8fx2.E0 + 1.0e9), mc2=P, charge=1),
                 "ThinRFCavitySpec(...; voltage = <volts>, reference = ref)", ThinRFCavitySpec(197.0e6; voltage=1.0e5, reference=rref)),
                ("PTC crab energy", CrabCavitySpec(; L=0.6, frequency=197.0e6, voltageX=1.0e5, e0=@knob_expr(rp8fx2.E0 + 1.0e9), mc2=P, charge=1, nst=2),
                 "CrabCavitySpec(...; voltageX = <volts>, voltageY = <volts>, reference = ref)",
                 CrabCavitySpec(; L=0.6, frequency=197.0e6, voltageX=1.0e5, voltageY=1.0e5, reference=rref, nst=2)),
                ("thin species", ThinRFCavitySpec(197.0e6; voltage=1.0e5, e0=@knob_expr(rp8fx2.E0), mc2=EMASS_EV, charge=-1),
                 "ThinRFCavitySpec(...; voltage = <volts>, reference = ref)", ThinRFCavitySpec(197.0e6; voltage=1.0e5, reference=rref)))
            @testset let case = label
                m = ramped(bad)
                @test occursin("cavity reference chain broken", m) && occursin(remedy, m)
                @test !occursin("beam.reference", m) && !occursin("beside its strength", m) && !occursin("ReferenceParticle(;", m) &&
                      !occursin("physical-input", m)
                @test ramped(fixed) == "ACCEPTED"
            end
        end
    finally
        reset_knobs!()
    end
end

# Rounding-triage unit CP, the owner's answer 11 of 2026-12-08: a strength-route cavity built with `reference = ...`
# stores the reference's particle, `mc2` and `charge`, beside `gamma0` (the flat spelling the same numbers), so the
# beam check's species half reaches it; until then `gamma0` alone named an energy and no particle, and a cavity built
# on 275 GeV protons (gamma0 293.1) was accepted on an electron beam of gamma 293, on every declaring kind. A bare
# `gamma0` still names no particle (the documented gap, pinned). The kinds are the registry's (`_REFERENCE_CHAIN_KINDS`);
# the hand map of strength-route builders is held to it, and the stored particle moves no tracked number.
@testset "Reference chain: a strength-route cavity built with `reference` stores its particle and is held to the beam's species on every route, a bare gamma0 still energy-only (rounding triage CP, the owner's answer 11)" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    P = PMASS_EV
    p = ReferenceParticle(:proton; E0=275.0e9)
    g = Float64(O.reference_gamma(p))
    e = ReferenceParticle(:electron; gamma0=g)                 # the cavity's Lorentz factor, another species
    beam(r; T=Float64) = _rp_beam(T, r; n=8, rng_id=61201)
    run(line, b; turns=1) = msg(() -> execute!(TrackingTask(line; policy=cpu, loss_report=false), b; turns=turns))
    builders = Dict{Symbol,Any}(
        :thin_rf_cavity => (; kw...) -> ThinRFCavitySpec(400.8e6; strength=1.0e-6, kw...),
        :thin_accelerating_cavity => (; kw...) -> ThinAcceleratingCavitySpec(400.8e6; strength=1.0e-6, kw...),
        :rf_cavity => (; kw...) -> RFCavitySpec(; L=0.6, frequency=197.0e6, strength=1.0e-6, nst=2, kw...),
        :crab_cavity => (; kw...) -> CrabCavitySpec(; L=0.6, frequency=197.0e6, strengthX=1.0e-6, nst=2, kw...))
    # the tripwire: the hand map is every reference-declaring kind of the registry, and an omission is seen
    @test Set(keys(builders)) == Set(O._REFERENCE_CHAIN_KINDS)
    @test Set(keys(delete!(copy(builders), :crab_cavity))) != Set(O._REFERENCE_CHAIN_KINDS)
    # one testset per kind, each run to its end whatever another kind's does
    @testset "kind $(k)" for k in sort!(collect(keys(builders)); by=string)
        make = builders[k]
        name = O._cavity_constructor_name(k)
        let
            byref = make(; reference=p)
            bare = make(; gamma0=g)
            # (1) the species, the defect first: an electron beam at the cavity's gamma refused by name, the particle,
            #     the route and the beam named (accepted until unit CP); the proton beam accepted
            m = run((DriftSpec(L=1.0), byref), beam(e))
            @test occursin("cavity reference chain broken: the", m) && occursin("s = 1.0 m", m) && occursin(name, m) &&
                  occursin("declares the particle charge 1.0, mc2 = $(P) eV", m) &&
                  occursin("the particle its strength route's gamma0 = $(g) names", m) && occursin("charge -1.0", m)
            @test run((DriftSpec(L=1.0), byref), beam(p)) == "ACCEPTED"
            # (2) stored: the reference's gamma0 and its particle, what a flat call with its numbers stores (the flat
            #     particle refused by the species rule alike); a bare gamma0 stores no particle
            flat = make(; gamma0=g, mc2=P, charge=1.0)
            @test O.param(byref, :gamma0) === p.gamma0 && O.param(byref, :mc2) === p.mc2 && O.param(byref, :charge) === p.charge
            @test O.params(byref) == O.params(flat) && !O.hasparam(byref, :e0) && !O.hasparam(byref, :reference)
            @test O.param(make(; gamma0=g, mc2=P), :charge) === 1                  # the flat default, as on the voltage route
            @test O._cavity_declared_species(byref) == (charge=1.0, mc2=P, eps=eps(Float64))
            @test O._cavity_declared_species(bare) === nothing && !O.hasparam(bare, :mc2) && !O.hasparam(bare, :charge)
            @test occursin("declares the particle charge 1.0", run((flat,), beam(e)))
            #     the strength route's mc2 sets the species check's rounding, never the energy's: a Float32 mc2 beside a
            #     Float64 gamma0 1e-9 off keeps the Float64 energy rule (refused), its species accepted
            @test O._declared_reference_eps(make(; gamma0=g, mc2=Float32(P))) == eps(Float64)
            @test occursin("at its entry", run((make(; gamma0=g * (1 + 1.0e-9), mc2=Float32(P)),), beam(p)))
            @test run((make(; gamma0=g, mc2=Float32(P)),), beam(p)) == "ACCEPTED"
            # (3) every remedy the refusal prints runs as written: the cavity on the beam's reference, the
            #     physical-input form, the beam on the cavity's reference (pasted from the message)
            b = beam(e)
            @test occursin("reference = beam.reference", m) && run((make(; reference=b.reference),), b) == "ACCEPTED"
            pinput = occursin("give it its voltage alone, $(name)(...; voltage = <volts>)", m) ?
                     (k === :thin_rf_cavity ? ThinRFCavitySpec(400.8e6; voltage=1.0e5) : ThinAcceleratingCavitySpec(400.8e6; voltage=1.0e5)) :
                     occursin("give it no reference input", m) ? make() : nothing
            @test pinput !== nothing && run((pinput,), beam(e)) == "ACCEPTED"
            mm = match(r"ReferenceParticle\(; charge = ([-0-9.e+]+), mc2 = ([-0-9.e+]+), gamma0 = ([-0-9.e+]+)\)", m)
            @test mm !== nothing && run((byref,), beam(ReferenceParticle(; charge=parse(Float64, mm[1]), mc2=parse(Float64, mm[2]),
                                                                          gamma0=parse(Float64, mm[3])))) == "ACCEPTED"
            # (4) the documented gap: a bare gamma0 names an energy and no particle, held to the beam's Lorentz factor only
            @test run((bare,), beam(e)) == "ACCEPTED"
            # (5) no tracked number moves: in both precisions the compiled cavity is the bare-gamma0 one field by
            #     field and one turn of a proton beam is bit for bit (the particle is read by the beam check alone)
            for T in (Float64, Float32)
                c1 = make(; numeric_type=T, reference=p)
                c0 = make(; numeric_type=T, gamma0=g)
                @test O.param(c1, :mc2) === P && _rp_fieldequal(compile_runtime(c1), compile_runtime(c0))
                b1 = beam(p; T=T); b0 = beam(p; T=T)
                @test run((c1,), b1) == "ACCEPTED" && run((c0,), b0) == "ACCEPTED"
                @test _rp_arrays(b1) == _rp_arrays(b0) && _rp_arrays(b1) != _rp_arrays(beam(p; T=T))
            end
            # (6) the cached line: a proton beam, then an electron beam on the same task, recompiles and is refused
            task = TrackingTask((byref,); policy=cpu, loss_report=false)
            @test msg(() -> execute!(task, beam(p); turns=1, start_turn=0)) == "ACCEPTED"
            @test occursin("declares the particle charge 1.0", msg(() -> execute!(task, beam(e); turns=1, start_turn=0)))
            # (7) the lattice spelling and its TOML snapshot: the particle written and read back, the check kept; a
            #     bare gamma0 reads back without one
            lat = Lattice(BeamLine("CP11", DriftSpec(L=1.0), byref))
            @test occursin("declares the particle charge 1.0", msg(() -> execute!(TrackingTask(lat; policy=cpu, loss_report=false), beam(e); turns=1)))
            back = parse_machine(machine_toml(Machine(lat)))[:CP11]
            spec_back = getfield(line_entries(back.line)[2], :spec)
            @test O.params(spec_back) == O.params(byref) && O.param(spec_back, :mc2) === P
            @test occursin("declares the particle charge 1.0", msg(() -> execute!(TrackingTask(back; policy=cpu, loss_report=false), beam(e); turns=1)))
            @test msg(() -> execute!(TrackingTask(back; policy=cpu, loss_report=false), beam(p); turns=1)) == "ACCEPTED"
            bare_back = getfield(line_entries(parse_machine(machine_toml(Machine(Lattice(BeamLine("CP11B", bare)))))[:CP11B].line)[1], :spec)
            @test O.params(bare_back) == O.params(bare) && !O.hasparam(bare_back, :mc2)
            # (8) the override routes: a placement override names the particle on a bare-gamma0 cavity (with_overrides,
            #     an assignment, mc2 first), and the check reaches it
            lat0 = Lattice(BeamLine("CP11W", DriftSpec(L=1.0), bare))
            lat1 = with_overrides(lat0, entry_path(line_entries(lat0.line)[2]) => (mc2=EMASS_EV, charge=-1.0))
            @test occursin("declares the particle charge -1.0", msg(() -> execute!(TrackingTask(lat1; policy=cpu, loss_report=false), beam(p); turns=1)))
            @test msg(() -> execute!(TrackingTask(lat1; policy=cpu, loss_report=false), beam(e); turns=1)) == "ACCEPTED"
            line = BeamLine("CP11A", bare)
            @test occursin("without `mc2`", msg(() -> (line_entries(line)[1].charge = -1.0)))
            @test msg(() -> (line_entries(line)[1].mc2 = EMASS_EV; line_entries(line)[1].charge = -1.0)) == "ACCEPTED"
            @test occursin("declares the particle charge -1.0", run((line,), beam(p)))
            # a `nothing` written over the stored particle is refused by name (it would drop the species check)
            sp = make(; reference=p)
            @test occursin("would drop the `mc2 = $(P)`", msg(() -> (sp.mc2 = nothing))) &&
                  occursin("Lorentz factor only", msg(() -> (sp.mc2 = nothing))) && O.param(sp, :mc2) === P
            # (9) refusals by name, before anything is built: a charge without mc2, a particle without gamma0, an
            #     energy beside the strength, a flat particle key beside `reference`, ReferenceParticle's value rules;
            #     at the compile and the override doors for a stored dictionary alike
            @test occursin("`charge` given beside `strength` without `mc2`", msg(() -> make(; gamma0=g, charge=-1.0)))
            @test occursin("without `gamma0`", msg(() -> make(; mc2=P)))
            @test occursin("`e0` given without `voltage`", msg(() -> make(; gamma0=g, e0=275.0e9)))
            @test occursin("`mc2` was given beside `reference`", msg(() -> make(; reference=p, mc2=P)))
            @test occursin("`charge` was given beside `reference`", msg(() -> make(; reference=p, charge=1)))
            @test occursin("`mc2` must be a finite, positive", msg(() -> make(; gamma0=g, mc2=-1.0)))
            @test occursin("`charge` must be a finite, nonzero", msg(() -> make(; gamma0=g, mc2=P, charge=0)))
            raw = ElementSpec{k}(merge(Dict{Symbol,Any}(O.params(bare)), Dict{Symbol,Any}(:charge => -1.0)))
            @test occursin("without `mc2`", msg(() -> compile_runtime(raw)))
            nog = ElementSpec{k}(delete!(merge(Dict{Symbol,Any}(O.params(bare)), Dict{Symbol,Any}(:mc2 => P)), :gamma0))
            # (a PTC cavity storing no gamma0 is the physical-input form, compiled against a context; a thin one is not)
            @test occursin("without `gamma0`", msg(() -> O._takes_reference_context(nog) ? compile_runtime(nog; reference=p) :
                                                         compile_runtime(nog)))
            @test occursin("without `mc2`", msg(() -> with_overrides(lat0, entry_path(line_entries(lat0.line)[2]) => (charge=-1.0,))))
        end
    end
    # (10) beside a reference_program (the ring kinds that may sit there): a strength-route cavity on an electron reference
    #      reading the ramp's knob, or the flat electron particle at the ramp's own gamma0, is refused at the window's
    #      first turn by the species rule with the ramp's remedy, which runs; the ramp's own reference accepted
    @knob cp11.E0 = 3.0e9
    try
        rref = ReferenceParticle(:proton; E0=@knob_expr(cp11.E0))
        eref = ReferenceParticle(:electron; E0=@knob_expr(cp11.E0))
        prog = [3.0e9 + 1.0e6 * i for i in 0:3]
        @knob cp11.E0 = TurnProgram(prog)
        ramped(c) = msg(() -> execute!(
            TrackingTask((DriftSpec(L=10.0),c); reference_program=rref, policy=cpu, loss_report=false),
            beam(ReferenceParticle(:proton; E0=3.0e9)); turns=2))
        s = @knob_expr(1.0e-6 * cp11.E0 / 3.0e9)
        gk = @knob_expr(cp11.E0 / 9.3827208943e8)
        for (label, make, remedy, fixed) in (
                ("thin ring", (; kw...) -> ThinRFCavitySpec(197.0e6; strength=s, kw...), "ThinRFCavitySpec(...; voltage = <volts>, reference = ref)",
                 ThinRFCavitySpec(197.0e6; voltage=1.0e5, reference=rref)),
                ("PTC ring", (; kw...) -> RFCavitySpec(; L=0.6, frequency=197.0e6, strength=s, nst=2, kw...), "RFCavitySpec(...; voltage = <volts>, reference = ref)",
                 RFCavitySpec(; L=0.6, frequency=197.0e6, voltage=1.0e5, reference=rref, nst=2)),
                ("PTC crab", (; kw...) -> CrabCavitySpec(; L=0.6, frequency=197.0e6, strengthX=s, nst=2, kw...),
                 "CrabCavitySpec(...; voltageX = <volts>, voltageY = <volts>, reference = ref)",
                 CrabCavitySpec(; L=0.6, frequency=197.0e6, voltageX=1.0e5, voltageY=1.0e5, reference=rref, nst=2)))
            @testset let case = label
                @test ramped(make(; reference=rref)) == "ACCEPTED"
                for bad in (make(; reference=eref), make(; gamma0=gk, mc2=EMASS_EV, charge=-1.0))
                    m = ramped(bad)
                    @test occursin("declares the particle charge -1.0", m) && occursin(remedy, m) && !occursin("beam.reference", m)
                end
                @test ramped(fixed) == "ACCEPTED"
            end
        end
    finally
        reset_knobs!()
    end
    # (11) the strong-strong task: each line's cavities against its own beam
    solver = GaussianPoissonSolver{Float64}(; slicing=LongitudinalSlicing(nslices=1))
    ip = StrongStrongCollision(:cp11; poisson_solver=solver)
    pair() = (beam(p), _rp_beam(Float64, e; n=8, rng_id=61202))
    ring_on(r) = ThinRFCavitySpec(400.8e6; strength=1.0e-6, reference=r)
    @test msg(() -> execute!(StrongStrongTask((ring_on(p), ip), (ring_on(e), ip); policy=cpu), pair()...; turns=1)) == "ACCEPTED"
    @test occursin("declares the particle charge 1.0",
                   msg(() -> execute!(StrongStrongTask((ring_on(p), ip), (ring_on(p), ip); policy=cpu), pair()...; turns=1)))
end

@testset "Repeated physical cavity placements use their local references" begin
    entry = ReferenceParticle(:proton; E0=2.5e9)
    for T in (Float32,Float64), repeated in (false,true)
        function chain(v)
            ring = ThinRFCavitySpec{T}(;harmon=1,voltage=v,phase=1.0)
            acc = ThinAcceleratingCavitySpec{T}(1.3e9;voltage=1.0e8,reference=entry)
            d = DriftSpec{T}(L=0.1)
            return repeated ? (ring,d,acc,d,ring) : (d,acc,d,ring)
        end
        function track(v)
            b = _rp_beam(T,entry)
            execute!(TrackingTask(chain(v); policy=_RP_CPU,loss_report=false),b)
            return _rp_arrays(b)
        end
        @test track(TurnValue([1e6];name="voltage")) == track(1e6)
    end
end

@testset "Dynamic reference links on a bare representation agree before every turn" begin
    for first in (ThinRFCavitySpec,RFCavitySpec), second in (ThinRFCavitySpec,RFCavitySpec)
        line = (first(; frequency=4e8,strength=0.1,gamma0=3.2),
                second(; frequency=4e8,strength=0.1,gamma0=3.2+0.1*TURN))
        task = TrackingTask(line;policy=_RP_CPU,loss_report=false)
        rep = Phase6DRep([0.0],[0.0],[0.0],[0.0],[0.001],[0.0])
        execute!(task,rep)
        before = map(copy,coordinate_arrays(rep))
        msg = _rp_msg(()->execute!(task,rep))
        @test occursin("reference chain",msg) && occursin("turn 1",msg)
        @test coordinate_arrays(rep) == before && task.next_turn[] == 1
    end
    @knob tvguard.E = TurnProgram([2.5e9,2.6e9])
    ref = ReferenceParticle(:proton;E0=@knob_expr(tvguard.E))
    task = TrackingTask((DriftSpec(L=1.0),);reference_program=ref,policy=_RP_CPU)
    @knob tvguard.E = TurnProgram([2e5,2.6e9])
    @test_throws "reference_program entry 1" execute!(task,_rp_beam(Float64,ReferenceParticle(:proton;E0=2.5e9)))
end

struct _ReplaceEnergyProgram <: Octopus.AbstractBeamAction end
function Octopus.apply_action!(::_ReplaceEnergyProgram, ctx::TrackingContext, rep)
    @knob tvchange.E = TurnProgram([3e9,3.1e9,3.2e9])
    return nothing
end

@testset "A window cannot replace the admitted energy program" begin
    for at_start in (true,false)
        @knob tvchange.E = TurnProgram([2.5e9,2.6e9,2.7e9])
        ref = ReferenceParticle(:proton;E0=@knob_expr(tvchange.E))
        b = _rp_beam(Float64,ref)
        before = _rp_arrays(b)
        line = at_start ? (DriftSpec(L=1.0),) : (DriftSpec(L=1.0),_ReplaceEnergyProgram())
        task = TrackingTask(line; reference_program=ref, policy=_RP_CPU, loss_report=false,
                            hooks=at_start ? (_ReplaceEnergyProgram(),) : ())
        @test_throws "reference_program changed" execute!(task,b;turns=2)
        @test task.next_turn[] == 0 && b.reference.E0 == 2.5e9
        @test (_rp_arrays(b) == before) == at_start
    end
end

@testset "Dynamic thin and PTC declarations use the local energy after acceleration" begin
    a = ReferenceParticle(:proton;E0=2.5e9)
    acc = ThinAcceleratingCavitySpec(1.3e9;voltage=1e8,reference=a)
    exit = compile_runtime(acc).gamma1*a.mc2
    for ctor in (ThinRFCavitySpec,RFCavitySpec)
        function track(e)
            b = _rp_beam(Float64,a)
            c = ctor(;frequency=197e6,voltage=2e5,e0=e,mc2=a.mc2)
            execute!(TrackingTask((acc,DriftSpec(L=1.0),c);policy=_RP_CPU,loss_report=false),b)
            return _rp_arrays(b)
        end
        @test track(exit+TURN) == track(exit)
    end
end

@testset "A moving single-pass gain binds the next cavity and the recorded exit" begin
    entry = ReferenceParticle(:proton; E0=2.5e9)
    gain = TurnValue([0.75]; nominal=0.25, name="gain")
    for T in (Float32,Float64)
        function line(q)
            ring = ThinRFCavitySpec{T}(; harmon=7, voltage=8e5)
            first = ThinAcceleratingCavitySpec{T}(1.3e9; voltage=1e8*q, phase=q/4)
            second = ThinAcceleratingCavitySpec{T}(8.2e8; voltage=2e7)
            return (DriftSpec{T}(L=2.), ring, BeamLine("C",first,ring; x_offset=2e-5), second, ring)
        end
        function run(q,ss)
            art = RunArtifact(; storage=:memory)
            b = _rp_beam(T,entry; n=17,rng_id=61120)
            if ss
                ip = StrongStrongCollision(:moving; poisson_solver=GaussianPoissonSolver{T}(
                    ; slicing=LongitudinalSlicing(nslices=1)))
                other = _rp_beam(T,ReferenceParticle(:electron; E0=10e9); n=23,rng_id=61121)
                task = StrongStrongTask((line(q)...,ip),(ip,); policy=_RP_CPU,artifact=art)
                beams = (b,other)
            else
                task = TrackingTask(line(q); policy=_RP_CPU,artifact=art,loss_report=false)
                beams = (b,)
            end
            audit = with_execution_audit(() -> execute!(task,beams...))
            r = only(r.values for r in execution_receipts(audit) if r.consumer === :beam_references)
            saved = read(TaskOutput(art),:beam_references)
            @test r.source === :accelerating && r.initial.value == entry.E0
            @test r.current.value == b.reference.E0 == first(saved.current_value)
            @test saved.completed[1] == 1 && b.construction_reference === entry
            @test_throws "SINGLE-PASS" execute!(task,beams...)
            return b.reference.E0, _rp_arrays(b)
        end
        for ss in (false,true)
            actual = run(gain,ss)
            @test actual == run(0.75,ss)
            @test first(actual) != first(run(0.25,ss))
        end
        # At nominal zero the declarations agree. The live gain breaks
        # the chain before the first drift, with and without a beam.
        moving = ThinAcceleratingCavitySpec{T}(1e9; strength=TurnValue([0.1];name="gain"), gamma0=3.)
        fixed = ThinRFCavitySpec{T}(1e9;strength=0.01,gamma0=3.)
        for bare in (false,true)
            b = _rp_beam(T,ReferenceParticle(:proton; E0=3PMASS_EV); n=17,rng_id=61122)
            task = TrackingTask((DriftSpec{T}(L=1.),moving,fixed);policy=_RP_CPU)
            before = _rp_arrays(b)
            @test_throws "reference chain" execute!(task,bare ? b.rep : b)
            @test task.next_turn[] == 0 && before == _rp_arrays(b)
        end
        invalid = ThinAcceleratingCavitySpec{T}(1e9; strength=TurnValue([-5.];name="bad"), gamma0=3.)
        b = _rp_beam(T,entry)
        @test_throws "rest energy" execute!(TrackingTask((invalid,);policy=_RP_CPU),b.rep)
    end
end

@testset "An empty single-pass window leaves both references at the entrance" begin
    entry = ReferenceParticle(:proton; E0=2.5e9)
    for ss in (false,true), strength in (1e7, TurnValue([2e7];nominal=1e7,name="gain"))
        cavity = ThinAcceleratingCavitySpec(1e9;voltage=strength)
        art = RunArtifact(;storage=:memory)
        b = _rp_beam(Float64,entry; n=17,rng_id=61130)
        if ss
            ip = StrongStrongCollision(:empty; poisson_solver=GaussianPoissonSolver{Float64}(
                ;slicing=LongitudinalSlicing(nslices=1)))
            task = StrongStrongTask((cavity,ip),(ip,);policy=_RP_CPU,artifact=art)
            beams = (b,_rp_beam(Float64,ReferenceParticle(:electron;E0=10e9);n=23,rng_id=61131))
        else
            task = TrackingTask((cavity,);policy=_RP_CPU,artifact=art)
            beams = (b,)
        end
        initial = _rp_arrays(b)
        audit = with_execution_audit(()->execute!(task,beams...;turns=0))
        @test b.reference === entry
        @test _rp_arrays(b) == initial && task.next_turn[] == 0
        r = only(r.values for r in execution_receipts(audit) if r.consumer === :beam_references)
        saved = read(TaskOutput(art), :beam_references)
        @test r.current.value == r.initial.value == entry.E0
        @test saved.initial_value == saved.current_value
    end
end

@testset "Live reference checks use the precision of each adjacent declaration" begin
    entry = ReferenceParticle(:proton;E0=3PMASS_EV)
    function check(line)
        b = _rp_beam(Float64,entry)
        return _rp_msg(()->execute!(TrackingTask(line;policy=_RP_CPU),b))
    end
    for ctor in (ThinRFCavitySpec,RFCavitySpec)
        ring(g) = ctor(; frequency=1e9,strength=0.,gamma0=g)
        # The preceding Float32 input sets the precision for this comparison.
        for live in (false,true)
            value(x) = live ? TurnValue([x];nominal=3.,name="gamma") : x
            kick = live ? TurnValue([0.];name="strength") : 0.
            a = ThinAcceleratingCavitySpec(1e9;gamma0=3f0,strength=kick)
            @test check((a,ring(value(3.0000003)))) == "ACCEPTED"
            # Individually close to the beam, too far from each other.
            m = check((ring(value(3-2.4e-10)),ring(value(3+2.4e-10))))
            @test occursin("reference chain",m)
        end
    end
end

@testset "Nominal cavity particles follow the constructor checks" begin
    for ctor in (ThinAcceleratingCavitySpec,ThinRFCavitySpec,RFCavitySpec,CrabCavitySpec)
        amp = ctor === CrabCavitySpec ? (;strengthX=0.) : (;strength=0.)
        for q in (0.,TurnValue([1.];name="charge"))
            @test_throws "charge" compile_runtime(ctor(;frequency=1e9,gamma0=3.,mc2=PMASS_EV,charge=q,amp...))
        end
    end
    @test compile_runtime(BeamLine("C",DriftSpec(L=1.);x_offset=TURN)) isa TurnModulated
end

@testset "A live Float64 cavity field participates in promotion before conversion" begin
    t = TurnValue([0.01,0.02];nominal=0.01,name="kick")
    p = @knob tv_cavity.strength = TurnProgram([0.01,0.02])
    for ctor in (ThinAcceleratingCavitySpec,ThinRFCavitySpec), drive in (t,p)
        build(s) = ctor(1_300_000_001;gamma0=3f0,strength=s)
        w = compile_runtime(build(drive))
        @test w.base === compile_runtime(build(0.01))
        row = Octopus._TurnRow()
        f = Octopus._turn_realiser(row, build(drive), w.base, nothing, 1.0)
        Octopus._fill_turn_row!(row,1)
        @test f(w.base,nothing) === compile_runtime(build(0.02))
    end
end

struct _ShiftTurnKnob <: Octopus.AbstractBeamAction end
function Octopus.apply_action!(::_ShiftTurnKnob, ctx::TrackingContext, rep)
    ctx.turn == 1 && set_knob!("tv_warn.scale",2.)
    return nothing
end
@testset "A program recompile retains emitted warnings for the current window" begin
    scale = @knob tv_warn.scale = 1.
    energy = @knob tv_warn.energy = TurnProgram([2.5e9,2.51e9,2.52e9])
    ref = ReferenceParticle(:proton;E0=energy)
    task = TrackingTask((DriftSpec(L=1.,fint1=scale+TURN),
                         SolenoidSpec(L=1.,ks=0.8+0.001*TURN,h=0.01,nst=1));
                        reference_program=ref, policy=_RP_CPU, hooks=(_ShiftTurnKnob(),))
    b = _rp_beam(Float64,ref)
    logs, audit = Test.collect_test_logs() do
        with_execution_audit(() -> execute!(task,b;turns=2))
    end
    rr = only(r.values for r in execution_receipts(audit) if r.consumer === :turn_values)
    @test rr.fills == 2 && rr.recompiles == 1
    for what in ("feed the hard-edge","not converged")
        hits = [string(l.message) for l in logs if occursin(what,string(l.message))]
        @test length(hits) == 1
        @test occursin("turn 0",first(hits))
    end
end

@testset "Every programmed declaration matches its actual preceding exit" begin
    energy = @knob tv_chain.energy = TurnProgram([2.5e9,2.6e9,2.7e9])
    ref = ReferenceParticle(:proton; E0=energy)
    for ctor in (ThinRFCavitySpec,RFCavitySpec)
        c(v) = ctor(;frequency=1e9,voltage=2e5,e0=v,mc2=PMASS_EV)
        physical = RFCavitySpec(;frequency=1e9,voltage=1e5)
        line(e,x) = (DriftSpec(L=1.),physical,c(e+x),c(e-x))
        numeric = TrackingTask(line(2.6e9,0.2);policy=_RP_CPU)
        @test_throws "reference chain" execute!(numeric,_rp_beam(Float64,ReferenceParticle(:proton;E0=2.6e9)))
        bad = TrackingTask(line(energy,0.2*TURN);policy=_RP_CPU,reference_program=ref)
        @test_throws "turn 1" execute!(bad,_rp_beam(Float64,ref);turns=2)
        @test bad.next_turn[] == 0
        good = TrackingTask(line(energy,0.01*TURN);policy=_RP_CPU,reference_program=ref)
        b = _rp_beam(Float64,ref)
        execute!(good,b;turns=2)
        @test b.reference.E0 == 2.7e9 && good.next_turn[] == 2
    end
end

struct _RecompileNoise{F} <: Octopus.AbstractBeamAction
    change::F
end
function Octopus.apply_action!(a::_RecompileNoise,ctx::TrackingContext,rep)
    ctx.turn == 1 && a.change()
    return nothing
end
@testset "A programmed recompile preserves the admitted RNG and recording columns" begin
    O = Octopus
    scale = @knob tv2m.scale = 1.
    energy = @knob tv2m.energy = TurnProgram([2.5e9,2.51e9,2.52e9])
    ref = ReferenceParticle(:proton;E0=energy)
    noise(i) = WhiteNoise(.01;rng_id=O._unheld_rng_id(10_060_001-i),lane=i)
    x = noise(1)
    for output in (true,false)
        set_global_rng!(seed=5,method=:philox)
        set_knob!("tv2m.scale",1.)
        c = ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(scale*x,))
        hook = _RecompileNoise(() -> (set_global_rng!(seed=6,method=:splitmix);set_knob!("tv2m.scale",2.)))
        art = output ? RunArtifact(; storage=:memory,record_turn_values=true) : nothing
        t = TrackingTask((c,);reference_program=ref,policy=_RP_CPU,hooks=(hook,),artifact=art)
        beam = _rp_beam(Float64,ref)
        set_global_rng!(seed=5,method=:philox)
        audit = with_execution_audit(() -> execute!(t,beam;turns=2))
        r = _rp_receipt(audit,:turn_values)
        @test r.recompiles == 1 && r.fills == 2
        @test [(s.seed,s.method) for s in r.source_metadata if s.kind===:white] == [(5,:philox)]
        if output
            window = only(turn_value_provenance(art))
            @test window.fields[:,1] == [2.5e9,2.51e9]
            @test window.fields[:,2] == [(n+1)*turn_value(x,n;seed=5,method=:philox) for n in 0:1]
        end
        change = _RecompileNoise(() -> set_param!(c,:phase,(x+noise(2),)))
        altered = TrackingTask((c,);reference_program=ref,policy=_RP_CPU,hooks=(change,),artifact=art)
        @test_throws "provenance" execute!(altered,_rp_beam(Float64,ref);turns=2)
    end
end

@testset "A buffered recompile retapes prepared inputs without advancing the generator twice" begin
    scale = @knob tv3m.scale = 1.0
    energy = @knob tv3m.energy = TurnProgram([2.5e9,2.51e9,2.52e9])
    ref = ReferenceParticle(:proton; E0=energy)
    for k in (0,1,7,:auto)
        set_knob!("tv3m.scale",1.)
        calls = Int[]
        values = (begin push!(calls,n); 0.01*n end for n in 0:9)
        x = TurnValue(values; name="angles",nominal=0.0)
        c = ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(scale*x,))
        act = _RecompileNoise(() -> set_knob!("tv3m.scale",2.))
        art = RunArtifact(;storage=:memory,record_turn_values=true,capacity=3)
        task = TrackingTask((c,);reference_program=ref,hooks=(act,),artifact=art,
                            policy=CPUThreadsExecutionPolicy(turn_value_buffer=k))
        beam = _rp_beam(Float64,ref)
        audit = with_execution_audit(()->execute!(task,beam;turns=10))
        r = _rp_receipt(audit,:turn_values)
        @test r.recompiles == 1 && r.fills == (k === :auto ? 1 : k == 7 ? 2 : 10)
        @test calls == collect(0:9)
        w = only(turn_value_provenance(art))
        @test w.values[:,2] == 0.01 .* collect(0:9)
        @test w.fields[:,2] == 0.02 .* collect(0:9)
        @test w.fields[1:3,1] == [2.5e9,2.51e9,2.52e9]
    end
end

@testset "A recompile can change the tape width without resizing the admitted chunk" begin
    energy = @knob tv3resize.energy = TurnProgram([2.5e9,2.51e9,2.52e9])
    ref = ReferenceParticle(:proton;E0=energy)
    for k in (:auto,3)
        calls = Int[]
        x = TurnValue((begin push!(calls,n); 0.01*n end for n in 0:8); name="angle",nominal=0.)
        c = ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(x,))
        policy = CPUThreadsExecutionPolicy(turn_value_buffer=k)
        art = RunArtifact(;storage=:memory,record_turn_values=true)
        hook = _RecompileNoise(()->set_param!(c,:phase,(2*x,)))
        task = TrackingTask((c,);reference_program=ref,hooks=(hook,),policy,artifact=art)
        b = _rp_beam(Float64,ref)
        audit = with_execution_audit(()->execute!(task,b;turns=9))
        r = _rp_receipt(audit,:turn_values)
        @test r.recompiles == 1 && r.fills == (k === :auto ? 1 : 3)
        @test r.bytes == r.rows*2*sizeof(Float64)
        @test calls == collect(0:8)
        @test only(turn_value_provenance(art)).fields[:,2] == 0.02 .* collect(0:8)
    end
end

@testset "Program actions set the placement before validation and recheck isolated luminosity" begin
    energy = @knob tv4e.p = TurnProgram([2.5e9,2.5001e9,2.5002e9])
    ref = ReferenceParticle(:proton;E0=energy)
    scale = @knob tv4e.scale = 1.
    for k in (0,1,7,:auto), at in (0,1)
        set_knob!("tv4e.scale",1.)
        calls = Int[]
        drive = TurnValue((begin push!(calls,i); i+1. end for i in 0:1);name="frame",nominal=0.)
        # The old operand would give a singular frame expression at the
        # update. The second value holds for the rest of the window.
        subtract = at == 0 ? TurnValue([1.,1.];name="step") : TURN
        offset = 1e-4*drive / (scale-subtract)
        art = RunArtifact(;storage=:memory,record_turn_values=true)
        t = TrackingTask((DriftSpec(L=.3,x_offset=offset),);
            reference_program=ref,policy=CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=k),
            hooks=(_RpKnobMove(at,"tv4e.scale",2.),),loss_report=false,artifact=art)
        b = _rp_beam(Float64,ref)
        audit = with_execution_audit(()->execute!(t,b;turns=2))
        @test _rp_receipt(audit,:turn_values).recompiles == 1
        @test calls == [0,1]
        @test only(turn_value_provenance(art)).fields[:,2] == [1e-4,2e-4]
        close(art.image)
    end
    offset = @knob tv4e.shift = 0.
    g = GaussianStrongBeamSpec(;kbb=1e-9,klum=1.,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1,x_offset=offset)
    art = RunArtifact(;storage=:memory,machine_snapshot=false)
    t = TrackingTask((g,);loss_report=false,artifact=art,reference_program=ref,
                     hooks=(_RpKnobMove(1,"tv4e.shift",1e-5),),luminosity_tracking=:isolated)
    @test_throws "hidden behind" execute!(t,_rp_beam(Float64,ref);turns=2)
    @test t.next_turn[] == 0
    @test read(TaskOutput(art),:luminosity;name="strong_beam_1").turn == [0]
    close(art.image)
end

# The external comparison samples both sides of the inter-station drift.
# Reading only the final energy cannot distinguish a misplaced scaling.
struct _RingSample <: Octopus.AbstractBeamObserver
    rows::Vector{Matrix{Float64}}
end
function Octopus.observe!(o::_RingSample,ctx,rep)
    push!(o.rows,hcat(map(Array,coordinate_arrays(rep))...))
    return nothing
end
function _ring_rep(T,device)
    initial = ([0,.0011,-.0021],[0,.002,-.001],[0,-.0002,.0004],
               [0,.0003,-.0005],[0,.003,-.009],[0,.005,-.007])
    Phase6DRep(map(a->device ? Octopus.CUDA.CuArray(T.(a)) : T.(a),initial)...)
end
@testset "Programmed ring stations agree with Xtrack through acceleration and deceleration" begin
    path = joinpath(pkgdir(Octopus),"validation","reference","programmed_ring.tsv")
    rows = [parse.(Float64,split(line)) for line in readlines(path)[2:end]]
    @test [Tuple(r[1:4]) for r in rows] ==
        [(q,n,s,i) for q in (1,-1) for n in 0:2 for s in 1:2 for i in 0:2]
    for q in (1,-1), device in (false,true), T in (Float32,Float64)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for Xtrack station comparison"
            continue
        end
        selected = filter(r->r[1]==q,rows)
        energies = [2.5e9; [r[5] for r in selected if r[3]==2 && r[4]==0]]
        e = @knob tv5xs.energy = TurnProgram(energies)
        ref = ReferenceParticle(;mc2=PMASS_EV,charge=q,E0=e)
        first = ThinAcceleratingCavitySpec{T}(1.3e9;voltage=7e7,phase=.25)
        second = ThinAcceleratingCavitySpec{T}(4e8;voltage=4e7,phase=-.375)
        mid, last = _RingSample(Matrix{Float64}[]), _RingSample(Matrix{Float64}[])
        line = (first,ScheduledObserver(mid),DriftSpec{T}(L=1.25),second)
        rep = _ring_rep(T,device)
        policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
        task = TrackingTask(line;reference_program=ref,policy,hooks=(last,),loss_report=false)
        audit = with_execution_audit(()->execute!(task,rep;turns=3))
        r = _rp_receipt(audit,:turn_values)
        @test r.reference_program.profile === :per_cavity && r.fills == 3
        @test r.reference_program.E0_last == energies[end]
        @test length(mid.rows) == length(last.rows) == 3
        errors = zeros(6)
        for row in selected
            _, n, station, index = Int.(row[1:4])
            got = (station == 1 ? mid : last).rows[n+1][index+1,:]
            errors = max.(errors,abs.(got .- row[6:11]))
        end
        # Xtrack reconstructs delta by subtracting momenta of order P0.
        # Allow 32 roundings on that unit scale in Float64. Float32
        # uses a 0.01 m or dimensionless signal scale over six kicks.
        tol = max(32eps(Float64),128eps(T)*.01)
        println("T12 q=$q device=$device T=$T max_abs=$errors tolerance=$tol")
        @test maximum(errors) <= tol
    end
end

@testset "Programmed rings scale a corrector between stations and close at the next entrance" begin
    e = @knob tv5_witness.E = TurnProgram([2.5e9,2.6e9,2.7e9])
    ref = ReferenceParticle(:proton;E0=e)
    p(E) = sqrt((E-PMASS_EV)*(E+PMASS_EV))
    for T in (Float32,Float64), device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for station damping and windows"
            continue
        end
        a = ThinAcceleratingCavitySpec{T}(1e9;voltage=6e7)
        b = ThinAcceleratingCavitySpec{T}(1e9;voltage=4e7)
        line = (a,CorrectorSpec{T}(hkick=.001),b)
        control = nothing
        for k in (0,1,7,:auto), split in (false,true)
            policy = device ? CUDAExecutionPolicy(turn_value_buffer=k) :
                              CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=k)
            beam = Beam(17,policy,T;reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-4),rng_id=61140)
            foreach(a->fill!(a,zero(T)),coordinate_arrays(beam))
            t = TrackingTask(line;reference_program=ref,policy,loss_report=false)
            for n in (split ? (1,1) : (2,))
                audit = with_execution_audit(()->execute!(t,beam;turns=n))
                r = _rp_receipt(audit,:turn_values)
                @test r.fills == (k in (0,1) ? n : 1) && r.recompiles == 0
                @test beam.reference.E0 == 2.5e9 + 1e8*t.next_turn[]
            end
            coords = _rp_arrays(beam)
            control === nothing && (control = coords)
            @test isequal(coords,control)
            want = .001*(p(2.56e9)+p(2.66e9))/p(2.7e9)
            @test all(v->isapprox(v,want;rtol=8eps(T)),coords[2])
            @test all(iszero,coords[6])
        end
    end
end

@testset "Programmed ring replay follows each station, finite cavity, harmonic and Gaussian" begin
    O = Octopus
    energies = [2.5e9,2.6e9,2.7e9]
    e = @knob tv5local.energy = TurnProgram(energies)
    ref = ReferenceParticle(:proton;E0=e)
    # Keep the same spec on both sides of a changing gain. Host replay
    # compares each occurrence against a fresh numeric build.
    for T in (Float32, Float64), device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for local reference replay"
            continue
        end
        policy = device ? CUDAExecutionPolicy(turn_value_buffer=7) :
                          CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=7)
        beam = Beam(31,policy,T;reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-4),rng_id=61141)
        g = GaussianStrongBeamSpec{T}(;charge=-1,npart=1e9,beta=(1.,1.),
                                      sigma=(1e-3,1e-3),ns=1,sigz=.01)
        h = ThinRFCavitySpec{T}(;harmon=7,voltage=0.)
        a = ThinAcceleratingCavitySpec{T}(1e9;voltage=6e7+1e7*TURN,L=.5)
        b = ThinAcceleratingCavitySpec{T}(1e9;voltage=4e7-1e7*TURN)
        rf = RFCavitySpec{T}(;L=.5,frequency=4e8,voltage=1e5,nst=2)
        crab = CrabCavitySpec{T}(;L=.5,frequency=4e8,voltageX=2e4,nst=2)
        line = (g,h,rf,BeamLine("station",a,h,crab; x_offset=1e-6),g,b,rf)
        art = RunArtifact(;storage=:memory,record_turn_values=true)
        task = TrackingTask(line;policy,reference_program=ref,artifact=art,loss_report=false)
        audit = with_execution_audit(()->execute!(task,beam;turns=2))
        @test _rp_receipt(audit,:turn_values).reference_program.profile == :per_cavity
        @test beam.reference.E0 == energies[end]
        @test all(c->all(isfinite,c),_rp_arrays(beam))
        record = only(turn_value_provenance(art))
        @test record.rows == 2 && record.fields == [2.5e9 6e7 4e7; 2.6e9 7e7 3e7]
        @test length(unique(record.field_labels)) == 3
        plan = O._turn_plan(task)
        bindings = plan.bindings
        scales = _rp_receipt(audit,:strong_beam_scale).elements
        @test length(scales) == 2
        @test scales[2].kbb/scales[1].kbb ≈ 2.5/2.56 rtol=4eps(T)
        @test bindings[7].base.thin.kbb == scales[2].kbb
        # A post-window replay through the already lowered cells reads
        # no new random inputs. All three flight intervals are nonzero.
        O._turn_window!(plan,0,2)
        try
            for n in 0:1
                O._refresh_plan!(plan,ref,n)
                energy, v1, v2 = record.fields[n+1,:]
                refs = map(x->ReferenceParticle(:proton;E0=x),(energy,energy+v1,energy+v1+v2))
                @test Tuple(plan.links.refs) == refs
                t = .75/refs[1].beta0 + .75/refs[2].beta0 + .5/refs[3].beta0
                @test plan.links.ct == t
                @test bindings[2].cell.value.k == bindings[5].cell.value.k == T(2pi*7/t)
                @test bindings[2].cell.value.k != T(2pi*7*refs[1].beta0/2)
                @test map(i->bindings[i].cell.value.ds_turn,(2,4,5,8)) == T.((.5,.75,.25,.5))
                for (i,c,j) in ((3,rf,1),(6,crab,2),(9,rf,3))
                    @test _rp_fieldequal(bindings[i].cell.value,compile_runtime(c;reference=refs[j]))
                end
                for (i,j) in ((1,1),(7,2))
                    factors = merge(O._strong_beam_factors(beam),(;E0_current=Float64(T(refs[j].E0))))
                    numeric = Base.ScopedValues.with(O._STRONG_BEAM_FACTORS=>factors) do
                        compile_runtime(g)
                    end
                    @test bindings[i].base.thin.kbb === numeric.thin.kbb
                    @test bindings[i].base.thin.klum === numeric.thin.klum
                end
            end
        finally
            O._restore_plan!(plan)
            close(art.image)
        end
        @test bindings[7].base.thin.kbb == scales[2].kbb
    end
end

@testset "Programmed ring shared draws, retuning, interruption and adjacent declarations" begin
    e = @knob tv5run.energy = TurnProgram([2.5e9,2.6e9,2.7e9,2.8e9])
    scale = @knob tv5run.scale = 1.
    ref = ReferenceParticle(:proton;E0=e)
    acc(v) = ThinAcceleratingCavitySpec(1e9;voltage=v)
    for k in (0,1,7,:auto)
        set_knob!("tv5run.scale",1.)
        calls = Int[]
        draw = TurnValue((begin push!(calls,n); 1e6*n end for n in 0:2);
                         name="split",nominal=0.)
        hook = _RecompileNoise(()->set_knob!("tv5run.scale",2.))
        line = (acc(6e7+scale*draw),acc(4e7-scale*draw))
        art = RunArtifact(;storage=:memory,record_turn_values=true)
        task = TrackingTask(line;reference_program=ref,hooks=(hook,),artifact=art,
                            policy=CPUThreadsExecutionPolicy(turn_value_buffer=k))
        beam = _rp_beam(Float64,ref)
        audit = with_execution_audit(()->execute!(task,beam;turns=3))
        @test calls == [0,1,2] && _rp_receipt(audit,:turn_values).recompiles == 1
        @test only(turn_value_provenance(art)).fields == [2.5e9 6e7 4e7; 2.6e9 6.2e7 3.8e7; 2.7e9 6.4e7 3.6e7]
        close(art.image)
    end
    for (v,reason) in ((1e7,"do not close"),(-2.5e9,"rest energy"))
        art = RunArtifact(;storage=:memory,record_turn_values=true)
        a = acc(TurnValue([1e8,v,1e8];nominal=1e8,name="gain"))
        t = TrackingTask((a,);reference_program=ref,artifact=art,policy=CPUThreadsExecutionPolicy(turn_value_buffer=7))
        b = _rp_beam(Float64,ref)
        control = deepcopy(b)
        execute!(TrackingTask((acc(1e8),);reference_program=ref,policy=_RP_CPU),control)
        msg = _rp_msg(()->execute!(t,b;turns=3))
        @test occursin(reason,msg) && occursin("turn 1",msg)
        @test _rp_arrays(b) == _rp_arrays(control)
        @test t.next_turn[] == 0 && b.reference.E0 == 2.5e9
        @test only(turn_value_provenance(art)).fields == [2.5e9 1e8]
        @test read(TaskOutput(art),:beam_references).profile == ["per_cavity"]
        @test read(TaskOutput(art),:beam_references).completed == [0]
        close(art.image)
    end
    for ctor in (ThinRFCavitySpec,RFCavitySpec)
        good = ctor(;frequency=1e9,voltage=1e5,e0=e+1e8,mc2=PMASS_EV)
        wrong = ctor(;frequency=1e9,voltage=1e5,e0=e+1e8+1e6*TURN,mc2=PMASS_EV)
        species = ctor(;frequency=1e9,voltage=1e5,e0=e+1e8,mc2=PMASS_EV,charge=1-2TURN)
        run(c) = execute!(TrackingTask((acc(1e8),c);reference_program=ref,policy=_RP_CPU),_rp_beam(Float64,ref);turns=2)
        @test _rp_msg(()->run(good)) == "ACCEPTED"
        @test_throws "reference chain" run(wrong)
        @test_throws "charge" run(species)
    end
end

@testset "Programmed ring admission refuses inconsistent closures before tracking" begin
    O=Octopus
    e = @knob tv5reject.energy = TurnProgram([2.5e9,2.6e9])
    ref = ReferenceParticle(:proton; E0=e)
    acc(v) = ThinAcceleratingCavitySpec(1e9;voltage=v)
    task(line;opts...) = TrackingTask(line;reference_program=ref,policy=_RP_CPU,opts...)
    b = _rp_beam(Float64,ref)
    start = _rp_arrays(b)
    t = task((DriftSpec(L=1.),acc(1e7)))
    audit = with_execution_audit() do
        @test_throws "do not close" execute!(t,b)
    end
    @test !any(r->r.consumer in (:tracking_output,:tracking_line_binding,:tracking_turn_timing),
               execution_receipts(audit))
    @test b.reference.E0 == 2.5e9 && t.next_turn[] == 0 && _rp_arrays(b) == start
    for c in (RFCavitySpec(;frequency=1e8,voltage=1e6,L=.3),CrabCavitySpec(;frequency=1e8,voltageX=1e6,L=.3))
        raw = compile_runtime(c;reference=b.reference)
        @test_throws "spec" execute!(task((acc(1e8),raw)),b)
        @test _rp_arrays(b) == start
    end
    d = DriftSpec(L=1.)
    retune = _RecompileNoise(()->set_param!(d,:L,2.))
    two = @knob tv5reject.two = TurnProgram([2.5e9,2.6e9,2.7e9])
    r = ReferenceParticle(:proton;E0=two)
    moving = TrackingTask((d,acc(1e8));reference_program=r,hooks=(retune,),policy=_RP_CPU)
    @test_throws "survey" execute!(moving,b;turns=2)
    @test b.reference.E0 == 2.5e9 && moving.next_turn[] == 0
    E = @knob tv5reject.clock = TurnProgram([3.75e9,5e9])
    clock = ReferenceParticle(;charge=1,mc2=3e9,E0=E)
    bad = TrackingTask((DriftSpec(L=-3.),acc(1.25e9),DriftSpec(L=4.),
                         ThinRFCavitySpec(;harmon=1,voltage=1e6));reference_program=clock)
    @test_throws "time of flight" O._runtime_entries(bad)
end

@testset "Programmed ring matching uses momentum near rest" begin
    e = @knob tv5precision.E = TurnProgram([2e9,2e9])
    ref = ReferenceParticle(;mc2=1e9,charge=1,E0=e)
    down,up = map(v->ThinAcceleratingCavitySpec{Float32}(1e8;voltage=v),(-999999000.,999999000.))
    r = Phase6DRep([0f0],[1f-6],[0f0],[0f0],[0f0],[0f0])
    t = TrackingTask((down,up);reference_program=ref,policy=_RP_CPU)
    execute!(t,r)
    a,b = map(b->b.base,Octopus._turn_plan(t).bindings)
    @test a.beta1 == b.beta0
    @test isapprox(r[1][2],1f-6;rtol=4eps(Float32))
    @test a.rho*b.rho ≈ 1 rtol=2eps(Float32)
end

@testset "Programmed ring observation positions and aperture losses use the surveyed arc" begin
    e = @knob tv5loss.energy = TurnProgram([2.5e9,2.6e9])
    ref = ReferenceParticle(:proton;E0=e)
    for T in (Float32,Float64), device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for accelerating ring loss masks"
            continue
        end
        policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
        mktempdir() do dir
            path = joinpath(dir,"ring.h5")
            acc = ThinAcceleratingCavitySpec{T}(1e9;voltage=1e8,L=.5)
            probe = ScheduledObserver(MomentObserver(name="after",orders=1))
            ap = ApertureSpec{T}(x_limit=.001,name="limit")
            t = TrackingTask((DriftSpec{T}(L=1.),acc,probe,ap);reference_program=ref,policy,
                             artifact=RunArtifact(path))
            b = Beam(17,policy,T;reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-4),rng_id=61142)
            foreach(a->fill!(a,zero(T)),coordinate_arrays(b))
            copyto!(first(coordinate_arrays(b)),T[.002;zeros(16)])
            execute!(t,b)
            out = TaskOutput(path)
            @test read(out,:moments;name="after").s == 1.5
            @test Octopus.HDF5.h5open(f->read(f["losses/aperture_s"]),path,"r") == [1.5]
            @test read(out,:losses).summary.dead == 1
            saved = read(out,:beam_references)
            @test saved.completed == [1] && saved.current_value == [b.reference.E0] == [2.6e9]
        end
    end
end

@testset "Programmed ring RF losses reject the negative energy branch" begin
    # At opposite phase the particle's final energy is -2 GeV, whose
    # square gives a positive radicand. The design exits at +6 GeV.
    for T in (Float32,Float64), device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for negative-energy RF losses"
            continue
        end
        e = @knob tv5loss.branch = TurnProgram([2e9,6e9])
        r = ReferenceParticle(;charge=1.,mc2=1e9,E0=e)
        policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
        acc = ThinAcceleratingCavitySpec{T}(1e8;voltage=4e9)
        rf = ThinRFCavitySpec{T}(1e8;voltage=4e9,phase=-pi/2)
        for (spec,ref,z) in ((acc,r,sqrt(.75)*299792458/2e8),(rf,nothing,0.))
            b = Beam(2,policy,T;reference=r,npart=1e10,emit=(1e-8,1e-8,1e-4),rng_id=61143)
            foreach(a->fill!(a,zero(T)),coordinate_arrays(b))
            copyto!(coordinate_arrays(b)[5],T[z,sqrt(.75)*299792458/2e8-z])
            t = TrackingTask((spec,);policy,reference_program=ref,loss_report=false)
            execute!(t,b)
            data = _rp_arrays(b)
            @test isnan(data[6][1])
            @test all(a->isfinite(a[2]),data)
        end
    end
end

@testset "Programmed ring luminosity cannot reuse a previous beam on an empty turn" begin
    e = @knob tv5empty.e = TurnProgram([2.5e9,2.6e9,2.7e9])
    ref = ReferenceParticle(:proton;E0=e)
    g = GaussianStrongBeamSpec(kbb=1e-9,klum=1.,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1)
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for the empty-turn luminosity check"
            continue
        end
        rep(n) = Phase6DRep(ntuple(i->device ? Octopus.CUDA.zeros(Float64,n) : zeros(n),6)...)
        art = RunArtifact(;storage=:memory,append=true)
        policy = device ? CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32)) : _RP_CPU
        task = TrackingTask((ThinAcceleratingCavitySpec(1e9;voltage=1e8),g);
                            reference_program=ref,artifact=art,policy,loss_report=false)
        execute!(task,rep(1))
        execute!(task,rep(0))
        w = read(TaskOutput(art),:luminosity;name="strong_beam_1")
        @test w.turn == [0] && only(w.value) > 0
        @test task.next_turn[] == 2
        close(art.image)
    end
end

@testset "A programmed boundary checks the ratio in coordinate precision before tracking" begin
    for values in ([2.5e9,1e60], [1e60,2.5e9])
        e = Octopus._knob_define!(gensym(:momentum),TurnProgram(values))
        ref = ReferenceParticle(:proton;p0c=e)
        for device in (false,true)
            if device && !CUDA_TESTS_ACTIVE
                @test_skip "CUDA unavailable for the external boundary ratio"
                continue
            end
            policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=1)
            # Use bare coordinates so an overflowing construction reference
            # cannot mask the unrepresentable boundary step.
            coords = ntuple(i -> Float32[i*1e-5],6)
            rep = Phase6DRep(map(a -> device ? Octopus.CUDA.CuArray(a) : copy(a),coords)...)
            task = TrackingTask((DriftSpec{Float32}(L=1.),);reference_program=ref,policy)
            @test_throws "momentum ratio" execute!(task,rep)
            @test task.next_turn[] == 0
            @test map(Array,coordinate_arrays(rep)) == coords
        end
    end
end

@testset "Paired programs check both entrances before either beam moves" begin
    e = @knob tv7check.energy = TurnProgram([2.5e9,2.6e9,2.7e9])
    other = @knob tv7check.fixed = 2.5e9
    ref = ReferenceParticle(:proton;E0=e)
    static = ReferenceParticle(:proton;E0=2.5e9)
    d = DriftSpec(L=1.)
    for bad in (ref, (ref,), (ref,ref,ref), [ref,ref], (ref,static),
                (ReferenceParticle(:proton;E0=other),ref), (nothing,0))
        @test_throws "reference_programs" StrongStrongTask((d,),(d,);reference_programs=bad)
    end
    @test_throws "reference_programs" StrongStrongTask((d,),(d,);reference_program=ref)
    @test strong_strong_task_option_schema().reference_programs.default === (nothing,nothing)
    task(line;opts...) = StrongStrongTask((d,),line;reference_programs=(nothing,ref),policy=_RP_CPU,opts...)
    a,b = _rp_beam(Float64,ref),_rp_beam(Float64,ref;rng_id=61002)
    initial = map(_rp_arrays,(a,b))
    wrong = _rp_beam(Float64,ReferenceParticle(:electron;E0=2.5e9))
    @test_throws "reference_programs[2]" execute!(task((d,)),a,wrong)
    @test_throws "reference_programs[2]" execute!(task((d,)),a,Beam(b.rep,CPUThreadsBackend))
    @test_throws "plain number" execute!(task((ThinRFCavitySpec(4.e8;voltage=2.e4,reference=static),)),a,b)
    @test_throws "reference_programs[2]" execute!(task((d,)),a,b;start_turn=1,turns=0)
    first = Lattice(BeamLine("tv7_first",d))
    second = Lattice(BeamLine("tv7_second",d))
    machine = Machine("tv7";lattices=(first,second),data=Dict(:design_references => Dict(:tv7_second=>static)))
    mismatch = StrongStrongTask(first,second;machine,reference_programs=(nothing,ref))
    @test_throws "tv7_second" execute!(mismatch,a,b)
    @test map(_rp_arrays,(a,b)) == initial
    art = RunArtifact(;storage=:memory,record_turn_values=true)
    ramp = task((d,);artifact=art)
    execute!(ramp,a,b;turns=0)
    record = only(turn_value_provenance(art))
    @test record.rows == 0 && only(record.placements).beam == 2 && only(record.placements).index == 0
    @test map(_rp_arrays,(a,b)) == initial && ramp.next_turn[] == 0
    execute!(ramp,a,b)
    @test a.reference == static && b.reference.E0 == 2.6e9
    before = map(_rp_arrays,(a,b))
    @knob tv7check.energy = 2.6e9
    @test_throws "program knob" execute!(ramp,a,b)
    @test before == map(_rp_arrays,(a,b)) && ramp.next_turn[] == 1
    close(art.image)
end

@testset "Paired programs carry shared generator rows through a retune, split and retry" begin
    p = @knob tv7history.p = TurnProgram(2.5e9 .+ 1.e6 .* (0:12))
    e = @knob tv7history.e = TurnProgram(3.5e9 .- 2.e6 .* (0:12))
    refs = (ReferenceParticle(:proton;E0=p),ReferenceParticle(:electron;E0=e))
    scale = @knob tv7history.scale = 1.
    fresh() = ntuple(i -> _rp_beam(Float64,refs[i];n=32+i,rng_id=61010+i),2)
    baseline = nothing
    for k in (0,1,7,:auto)
        set_knob!("tv7history.scale",1.)
        policy = CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=k)
        art = RunArtifact(;storage=:memory,append=true,record_turn_values=true,capacity=3)
        calls = Int[]
        draw = TurnValue((begin push!(calls,n); n*1.e-7 end for n in 0:11);name="steering",nominal=0.)
        hook = _RecompileNoise(()->set_knob!("tv7history.scale",2.))
        steer = CorrectorSpec(hkick=scale*draw)
        ip = StrongStrongCollision(:ip)
        station = ThinAcceleratingCavitySpec(4.e8;voltage=2.e6)
        task = StrongStrongTask((steer,ip,hook),(station,steer,ip);policy,artifact=art,reference_programs=refs)
        beams = fresh()
        audit = with_execution_audit(()->execute!(task,beams...;turns=9))
        plans = [r.values for r in execution_receipts(audit) if r.consumer === :turn_values]
        @test [r.beam for r in plans] == [1,2]
        @test all(r -> r.recompiles == 1 && r.fills == cld(9,k===:auto ? 9 : max(1,k)),plans)
        @test calls == collect(0:8) && only(values(task.turn_streams.committed)).next == 9
        snap = deepcopy(beams)
        execute!(task,beams...;turns=0)
        @test map(_rp_arrays,beams) == map(_rp_arrays,snap)
        @test task.next_turn[] == only(values(task.turn_streams.committed)).next == 9
        @test_throws "iterator exhausted" execute!(task,beams...;turns=4)
        @test task.next_turn[] == only(values(task.turn_streams.committed)).next == 9
        @test map(b->b.reference,beams) == map(b->b.reference,snap)
        failed = read(TaskOutput(art),:beam_references)
        profiles = [String(r.reference_program.profile) for r in plans]
        @test profiles == ["boundary", "per_cavity"]
        @test failed.profile == repeat(profiles, 3)
        @test failed.completed[end-1:end] == [0,0]
        @test last(turn_value_provenance(art)).rows == 3
        execute!(task,snap...;turns=3)
        @test map(_rp_arrays,beams) == map(_rp_arrays,snap)
        @test task.next_turn[] == only(values(task.turn_streams.committed)).next == 12
        @test read(TaskOutput(art), :beam_references).profile == repeat(profiles, 4)
        @test snap[1].reference.E0 == 2.512e9 && snap[2].reference.E0 == 3.476e9
        rows = turn_value_provenance(art)
        @test [r.rows for r in rows] == [9,0,3,3]
        @test rows[3].fields == rows[4].fields && rows[3].values == rows[4].values
        @test [s.name for s in rows[1].sources if s.name == "steering"] == ["steering"]
        @test [x.beam for x in rows[1].placements] == [1,1,2,2]
        ns = collect(0:8)
        kicks = ifelse.(ns .< 2,1.,2.) .* (ns .* 1.e-7)
        @test rows[1].fields == hcat(2.5e9 .+ ns .* 1.e6,kicks,3.5e9 .- ns .* 2.e6,kicks)
        final = map(_rp_arrays,snap)
        k == 0 && (baseline = final)
        @test final == baseline
        close(art.image)
    end
end

@testset "A report inside a collision window cannot replace the admitted reference" begin
    p = @knob tv7report.p = TurnProgram([2.5e9,2.6e9,2.7e9])
    r = ReferenceParticle(:proton;E0=p)
    a,b = _rp_beam(Float64,r),_rp_beam(Float64,r;rng_id=61002)
    holder = Ref{StrongStrongTask}()
    hook = _RecompileNoise(() -> begin
        @knob tv7report.p = TurnProgram([2.5e9,2.6e9,3.7e9])
        configuration_report(holder[],a,b)
    end)
    task = holder[] = StrongStrongTask((hook,),(DriftSpec(L=1.),);policy=_RP_CPU,
                                        reference_programs=(r,nothing))
    audit = with_execution_audit(() -> execute!(task,a,b;turns=2))
    @test _rp_receipt(audit,:turn_values).reference_program.E0_last == a.reference.E0 == 2.7e9
    @test_throws "reference_programs[1]" execute!(task,a,b)
    @knob tv7report.p = TurnProgram([2.5e9,2.6e9,2.7e9,2.8e9])
    s = @knob tv7report.s = 1.e-4
    move = _RecompileNoise(()->set_knob!("tv7report.s",2.e-4))
    mixed = StrongStrongTask((move,),(CorrectorSpec(hkick=s),);policy=_RP_CPU,
                             reference_programs=(r,nothing))
    c,d = _rp_beam(Float64,r),_rp_beam(Float64,r;rng_id=61003)
    before = copy(d.rep.px)
    execute!(mixed,c,d;turns=3)
    @test d.rep.px == ((before .+ 1.e-4) .+ 1.e-4) .+ 1.e-4
    frozen = copy(d.rep.px)
    execute!(mixed,c,d)
    @test d.rep.px == frozen .+ 2.e-4
end

@testset "Paired rebind failure releases the replacement spectral plan" begin
    p = @knob tv8retry.p = TurnProgram(2.5e9 .+ 1.e6 .* (0:5))
    e = @knob tv8retry.e = TurnProgram(3.5e9 .- 2.e6 .* (0:5))
    refs = (ReferenceParticle(:proton;E0=p),ReferenceParticle(:electron;E0=e))
    fresh() = ntuple(i -> _rp_beam(Float64,refs[i];n=32+i,rng_id=69010+i),2)
    policy = CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=1)
    noise = SpectralNoise(1.e-7,(0.,.5),:flat;turns=128,rng_id=61030)
    walk = RandomWalk(1.e-8;rng_id=61031)
    steer = CorrectorSpec(hkick=noise+walk)
    hook = _RecompileNoise(()->(@knob tv8retry.e = TurnProgram(3.5e9 .+ 2.e6 .* (0:5))))
    task = StrongStrongTask((steer,hook),(steer,);policy,reference_programs=refs)
    @test_throws "reference_programs[2]" execute!(task,fresh()...;turns=3)
    a = task.runtime_entries_cache1[][1].turn_plan
    @test isempty(a.buffer.data) && isempty(a.row.generators)
    @test task.next_turn[] == 0 && isempty(task.turn_streams.committed)
    execute!(task,fresh()...;turns=1)
    @test task.next_turn[] == 1 && task.turn_streams.spectra.syntheses == 1
end

@testset "Ramp phases focus the bunch on the documented side of transition" begin
    # The linear slip of _rp_ring's matrix, alpha_c C, against the ring's own
    # drift. The sign of the bucket is judged by tracking, never by the phase.
    turns = 1500
    energies(m) = [m + 1.6e9 + 1e5*i for i in 0:turns]
    slip(a) = Linear6DSpec{Float64}(matrix=[1. 0 0 0 0 0; 0 1. 0 0 0 0; 0 0 1. 0 0 0; 0 0 0 1. 0 0;
                                          0 0 0 0 1. -100a; 0 0 0 0 0 1.])
    function reach(particle,a,V,phase;station=false,start=0,z=0.05,n=turns,table=energies)
        q, m = particle === :proton ? (1,PMASS_EV) : (-1,EMASS_EV)
        E = table(m)
        e = @knob rpphase.E = TurnProgram(E;start_turn=start)
        ref = ReferenceParticle(particle;E0=e)
        phi = TurnProgram(phase(synchronous_phase_program(E,V;charge=q));start_turn=start,name="phase")
        # One wavelength in 100 m at the entrance speed. A phase error of the
        # fixed frequency over this small ramp is beside the point here.
        f = 299792458.0/100
        rf = station ? ThinAcceleratingCavitySpec(f;voltage=V,phase=phi) :
                       ThinRFCavitySpec(;frequency=f,voltage=V,phase=phi,reference=ref)
        r = Phase6DRep((zeros(1) for _ in 1:4)...,[z],[0.])
        t = TrackingTask((DriftSpec(L=100.),slip(a),rf);reference_program=ref,policy=_RP_CPU,loss_report=false)
        worst = 0.
        for _ in 1:15
            execute!(t,r;turns=div(n,15))
            worst = max(worst,abs(only(r.z)))
        end
        return worst
    end
    stable, lost = <(0.06), >(1.)
    # gamma = 2.7. Above transition for a = 0.2, below for a = 0.05. An
    # electron at 1.6 GeV is far above in both.
    @test stable(reach(:proton,0.2,2e5,identity))
    @test lost(reach(:proton,0.2,2e5,p->pi .- p))
    @test stable(reach(:proton,0.05,2e5,p->pi .- p))
    @test lost(reach(:proton,0.05,2e5,identity))
    @test stable(reach(:electron,0.2,-2e5,identity))
    @test stable(reach(:electron,0.2,2e5,p->pi .- p))
    @test lost(reach(:electron,0.2,2e5,identity))
    # The accelerating station's cosine. Both phases give the design gain.
    @test stable(reach(:proton,0.2,2e5,p->p .- pi/2;station=true))
    @test lost(reach(:proton,0.2,2e5,p->pi/2 .- p;station=true))
    @test stable(reach(:proton,0.05,2e5,p->pi/2 .- p;station=true))
    # A late start with its first energy repeated leaves the design
    # particle in place on the flat turns. Without it the first step's
    # phase already acts.
    repeated(m) = [m+1.6e9; energies(m)]
    @test reach(:proton,0.2,2e5,identity;start=299,z=0.,n=300,table=repeated) < 1e-9
    @test reach(:proton,0.2,2e5,identity;start=300,z=0.,n=300) > 0.1
end

@testset "A Float32 ring closes on its gains and follows a slow reference program" begin
    p0(E) = sqrt((E-PMASS_EV)*(E+PMASS_EV))
    rep(T) = Phase6DRep(zeros(T,1),T[1e-3],(zeros(T,1) for _ in 1:4)...)
    ring(T,V,phi=0.) = (ThinAcceleratingCavitySpec{T}(4e8;voltage=V,phase=phi),)
    function run(T,E,line;n=length(E)-1)
        e = @knob rpclose.E = TurnProgram(E)
        r = rep(T)
        t = TrackingTask(line;reference_program=ReferenceParticle(:proton;E0=e),policy=_RP_CPU,loss_report=false)
        execute!(t,r;turns=n)
        return Float64(only(r.px))/Float64(T(1e-3))
    end
    slow = [1e12+4.7e5*i for i in 0:20]
    for T in (Float32,Float64)
        @test_throws "do not close" run(T,slow,ring(T,0.))
        @test_throws "do not close" run(T,slow,ring(T,4.6e5))
    end
    @test isapprox(run(Float64,slow,ring(Float64,4.7e5)),p0(slow[1])/p0(slow[end]);rtol=1e-12)
    # The stored Float32 voltage and phase still close, large gains included.
    for (V,phi) in ((1.234567e8,0.3),(1.234567e8,-6.1),(9.87654e5,1.2)), E1 in (1.2e9,2.5e10)
        E = [E1+V*cos(phi)*i for i in 0:3]
        @test isapprox(run(Float32,E,ring(Float32,V,phi)),p0(E[1])/p0(E[end]);rtol=1e-5)
    end
    quiet(T,E) = @test_logs min_level=Logging.Warn run(T,E,(DriftSpec{T}(L=0),))
    # LHC-like: 485 keV per turn at 7 TeV. Read the change, not just the
    # final value: the original per-turn rounding error was coherent.
    lhc = [7e12+4.85e5*i for i in 0:2000]
    @test isapprox(1-quiet(Float32,lhc),1-p0(lhc[1])/p0(lhc[end]);rtol=5e-4)
    quiet(Float64,[7e12+4.85e5*i for i in 0:50])
    quiet(Float32,[2.5e9+1e5*i for i in 0:50])
    # The verdict is the program's. A smooth ramp cut into short windows
    # starts and ends in ones that hold only small steps.
    smooth = [2.5e9+2.5e10*sinpi(i/4000)^2 for i in 0:2000]
    function windows(E,line,n)
        e = @knob rpclose.E = TurnProgram(E)
        r = rep(Float32)
        t = TrackingTask(line;reference_program=ReferenceParticle(:proton;E0=e),policy=_RP_CPU,loss_report=false)
        @test_logs min_level=Logging.Warn foreach(_ -> execute!(t,r;turns=n),1:div(length(E)-1,n))
        return Float64(only(r.px))/Float64(1f-3)
    end
    flat = (DriftSpec{Float32}(L=0),)
    @test windows(smooth,flat,10) == windows(smooth,flat,2000)
    # Stations without a voltage scale nothing.
    steady = [1e12+2e6*i for i in 0:100]
    idle = Tuple(ThinAcceleratingCavitySpec{Float32}(4e8;voltage=0.) for _ in 1:7)
    @test windows(steady,(ring(Float32,2e6)...,idle...),100) == windows(steady,ring(Float32,2e6),100)
    # The larger steps of a staircase still use the ordinary map.
    held = [7e12+4.85e7*div(i,100) for i in 0:2000]
    @test isapprox(1-quiet(Float32,held),1-p0(held[1])/p0(held[end]);rtol=0.02)
end

@testset "Slow Float32 ramps preserve per-particle damping across windows" begin
    # U6-5. A single correction to the multiplier still leaves different
    # relative errors at different mantissas, even in the same binade.
    initial = Float32[0, 1e-3, 1.3e-3, 1.9e-3]
    point() = (zeros(Float32,4), copy(initial), zeros(Float32,4),
               -initial, zeros(Float32,4), copy(initial))
    p(e) = sqrt((e-PMASS_EV)*(e+PMASS_EV))
    n = 2000
    E = 1e12
    for voltage in (2.9e4,3.1e4,7e4,-2.9e4)
        program = @knob rampslow.E = TurnProgram([E+voltage*i for i in 0:n])
        ref = ReferenceParticle(:proton;E0=program)
        ratio = p(E)/p(E+voltage*n)
        for station in (false,true)
            line = station ? (ThinAcceleratingCavitySpec{Float32}(4e8;voltage),) :
                             (DriftSpec{Float32}(L=0.),)
            baseline = nothing
            for device in (false,true)
                if device && !CUDA_TESTS_ACTIVE
                    @test_skip "CUDA unavailable for slow reference programs"
                    continue
                end
                policy = device ? CUDAExecutionPolicy(turn_value_buffer=7) :
                                  CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=7)
                fresh() = Phase6DRep(map(a->device ? Octopus.CUDA.CuArray(a) : a,point())...)
                task = TrackingTask(line;policy,reference_program=ref,loss_report=false)
                rep = fresh()
                audit = with_execution_audit(()->execute!(task,rep;turns=n))
                receipt = _rp_receipt(audit,:turn_values).reference_program
                @test receipt.profile === (station ? :per_cavity : :boundary)
                @test receipt.steps == n && receipt.E0_last == E+n*voltage
                coords = map(Array,coordinate_arrays(rep))
                baseline === nothing && (baseline = coords)
                @test coords == baseline
                # One final coordinate ulp for the accumulated damping.
                for i in (2,4)
                    want = (i == 2 ? ratio : -ratio).*initial
                    @test all(abs.(coords[i].-want) .<= eps.(Float32.(want)))
                end
                # With zero z and on-crest acceleration each particle gains
                # the same physical energy. A boundary changes only the units.
                want = map(initial) do u
                    momentum = (1+Float64(u))*p(E)
                    after = station ? p(hypot(momentum,PMASS_EV)+voltage*n) : momentum
                    after/p(E+voltage*n)-1
                end
                @test all(abs.(coords[6].-want) .<= 2eps(maximum(initial)))
                @test !station || iszero(first(coords[6]))
                split = fresh()
                execute!(task,split;start_turn=0,turns=533)
                execute!(task,split;turns=n-533)
                @test map(Array,coordinate_arrays(split)) == coords
                # Same task, different storage at an otherwise contiguous turn.
                prior = fresh()
                execute!(task,prior;start_turn=0,turns=1)
                newrep, control = fresh(), fresh()
                execute!(task,newrep;turns=3)
                independent = TrackingTask(line;policy,reference_program=ref,loss_report=false)
                execute!(independent,control;start_turn=1,turns=3)
                @test map(Array,coordinate_arrays(newrep)) == map(Array,coordinate_arrays(control))
            end
        end
    end
end

@testset "Execution measurement continues the live Float32 ramp on private coordinates" begin
    O = Octopus
    source = @knob rampmeasure.E = TurnProgram([1e12 + 2.9e4*n for n in 0:2])
    ref = ReferenceParticle(:proton; E0=source)
    task = TrackingTask((DriftSpec{Float32}(L=0.),); reference_program=ref,loss_report=false)
    rep = Phase6DRep(ntuple(i -> Float32[i == 2 ? 1.3e-3 : 0], 6)...)
    execute!(task,rep;turns=1)
    first_row = map(copy,coordinate_arrays(rep))
    saved = copy(task.turn_streams.ramps[1].data)
    @test any(!iszero, only(saved))
    preview(p,r) = only(O._measure_call(task,(r,),"ramp",p,backend_type(p),1,
                                         task.next_turn[],O._measure_knob_state()).host)
    cpu = CPUThreadsExecutionPolicy(threads=1)
    live = preview(cpu,rep)
    # A second storage with identical coordinates starts without the old
    # residual. At this step size only the live particle moves on turn two.
    independent = preview(cpu,Phase6DRep(map(copy,first_row)...))
    @test independent[2] == first_row[2] != live[2]
    if CUDA_TESTS_ACTIVE
        @test preview(CUDAExecutionPolicy(),rep) == live
    else
        @test_skip "CUDA unavailable for the Float32 ramp preview"
    end
    @test task.next_turn[] == 1 && coordinate_arrays(rep) == first_row
    @test task.turn_streams.ramps[1].data == saved
    execute!(task,rep;turns=1)
    @test live == coordinate_arrays(rep)
end

@testset "A larger reference step clears the preceding small-step errors" begin
    small, large = 2.9e4, 1e8
    E = 1e12
    for gains in ([large,large], [small,large,small]), station in (false,true)
        energy = @knob rampreset.E = TurnProgram([E; E .+ cumsum(gains)])
        ref = ReferenceParticle(:proton;E0=energy)
        line = station ? (ThinAcceleratingCavitySpec{Float32}(4e8;
                            voltage=TurnValue(gains;name="ramp gains",nominal=first(gains))),) :
                         (DriftSpec{Float32}(L=0.),)
        rep = Phase6DRep(zeros(Float32,1),Float32[1e-3],(zeros(Float32,1) for _ in 1:4)...)
        task = TrackingTask(line;reference_program=ref,policy=_RP_CPU,loss_report=false)
        execute!(task,rep;turns=2)
        saved = task.turn_streams.ramps[1]
        if first(gains) == small
            @test length(saved.data) == length(rep)
            @test all(iszero,only(saved.data))
            execute!(task,rep;turns=1)
            @test !iszero(first(only(task.turn_streams.ramps[1].data)))
        else
            @test isempty(saved.data)
        end
    end
end

@testset "Replacing a beam discards only its own Float32 ramp corrections" begin
    k = @knob rampswap.E = TurnProgram([1e12 + 2.9e4*n for n in 0:2])
    ref = ReferenceParticle(:proton; E0=k)
    line = (DriftSpec{Float32}(L=0.),)
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for ramped beam replacements"
            continue
        end
        policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=1)
        fresh() = Phase6DRep(ntuple(6) do i
            x = Float32[i == 2 ? 1.3e-3 : 0]
            device ? Octopus.CUDA.CuArray(x) : x
        end...)
        expected = fresh()
        execute!(TrackingTask(line;policy,reference_program=ref),expected;start_turn=1)
        @test Array(expected.px) == Float32[1.3e-3]
        t = TrackingTask(line; policy,reference_program=ref,loss_report=false)
        execute!(t,fresh())
        next = fresh()
        execute!(t,next)
        @test t.next_turn[] == 2 && map(Array,coordinate_arrays(next)) == map(Array,coordinate_arrays(expected))
        beams = ntuple(i -> Beam(5,policy,Float32;reference=ref,npart=1e9,
                                  emit=(1e-8,1e-8,1e-7),rng_id=66270+i),2)
        for b in beams
            foreach(a -> fill!(a,0f0),coordinate_arrays(b))
            fill!(b.rep.px,1.3f-3)
        end
        pair = StrongStrongTask(line,line; policy,reference_programs=(ref,ref),loss_report=false)
        execute!(pair,beams...)
        replacement = Beam(deepcopy(beams[1].rep),backend_type(policy);
                           reference=beams[1].reference,npart=1e9)
        before = map(Array,coordinate_arrays(beams[1]))
        execute!(pair,replacement,beams[2])
        @test before == map(Array,coordinate_arrays(beams[1]))
        @test all(==(1.3f-3),Array(replacement.rep.px))
        @test all(==(prevfloat(1.3f-3)),Array(beams[2].rep.px))
    end
end

@testset "A refused ramp continuation releases its uncommitted particle corrections" begin
    k = @knob rampretry.E = TurnProgram([1e12 + 2.9e4*n for n in 0:2])
    ref = ReferenceParticle(:proton; E0=k)
    line = (DriftSpec{Float32}(L=0.),)
    rep = Phase6DRep(ntuple(i -> Float32[i == 2 ? 1.3e-3 : 0], 6)...)
    failing = _CountingTurnAction(Ref(0), true)
    failure = ScheduledAction(failing,AtTurns([1]))
    task = TrackingTask(line;reference_program=ref,policy=CPUThreadsExecutionPolicy(threads=1),
                        hooks=(failure,), loss_report=false)
    execute!(task,rep)
    prior = task.turn_streams.ramps[1]
    @test any(!iszero,only(prior.data))
    @test_throws "deliberate action failure" execute!(task,rep)
    @test failing.calls[] == 1
    @test task.next_turn[] == 1 && task.turn_streams.ramps[1] === prior
    @test all(isnothing,task.turn_streams.ramp_pending)
    @test Octopus._turn_plan(task).rounding.data === nothing
end

struct _RpNestedBare <: Octopus.AbstractBeamAction
    task::TrackingTask
    rep::Phase6DRep
end
Octopus.apply_action!(a::_RpNestedBare, ctx, rep) = (execute!(a.task, a.rep); nothing)

@testset "An independent bare window inside a callback owns its provenance" begin
    ref = ReferenceParticle(:proton; E0=100e9)
    mktempdir() do dir
        path = joinpath(dir, "nested.h5")
        inner = TrackingTask((DriftSpec(L=1.),); artifact=RunArtifact(path; append=true))
        action = _RpNestedBare(inner, Phase6DRep(ntuple(_ -> zeros(3),6)...))
        b = _rp_beam(Float64,ref; n=8)
        execute!(TrackingTask((MarkerSpec(),); hooks=(action,)), b)
        execute!(StrongStrongTask((action, MarkerSpec()),(MarkerSpec(),)), b, deepcopy(b))
        out = TaskOutput(path)
        recipes = read(out,:beam_recipes)
        @test recipes.turn == [0,1]
        @test all(r -> r.form == :adopted && r.n_macro == 3, recipes.recipe)
        @test read(out,:beam_references).source == ["none","none"]
    end
end

@testset "The artifact records the prepared program profile across replacement windows" begin
    k = @knob windowprofile.E = TurnProgram([2.5e9, 2.6e9, 2.7e9])
    ref = ReferenceParticle(:proton; E0=k)
    mktempdir() do dir
        for (profile, op) in ((:boundary, DriftSpec(L=1.)),
                              (:per_cavity, ThinAcceleratingCavitySpec(4e8; voltage=1e8)))
            path = joinpath(dir, "$profile.h5")
            b = _rp_beam(Float64,ref)
            task = TrackingTask((op,); reference_program=ref,artifact=RunArtifact(path; append=true))
            first = with_execution_audit(() -> execute!(task,b))
            bad = _rp_beam(Float64,ref)
            before = read(path)
            @test_throws "turn 1" execute!(task,bad)
            @test read(path) == before && task.next_turn[] == 1
            other = _rp_beam(Float64,b.reference)
            second = with_execution_audit(() -> execute!(task,other))
            out = TaskOutput(path)
            rows = read(out,:beam_references)
            actual = [_rp_receipt(a,:turn_values).reference_program.profile for a in (first,second)]
            @test actual == [profile,profile] && rows.profile == String.(actual)
            @test rows.slot == [1,2] && rows.completed == [1,1]
            @test rows.initial_value == [2.5e9,2.6e9] && rows.current_value == [2.6e9,2.7e9]
            @test b.reference.E0 == 2.6e9 && other.reference.E0 == 2.7e9
        end
    end
end

@testset "Reference profile upgrades preserve historical uncertainty and reject a torn column" begin
    H = Octopus.HDF5
    mktempdir() do dir
        path = joinpath(dir, "continued.h5")
        out = TaskOutput(path)
        task = TrackingTask((DriftSpec(L=1.),); artifact=RunArtifact(path; append=true))
        b = _rp_beam(Float64,ReferenceParticle(:proton; E0=100e9))
        execute!(task,b)
        H.h5open(path,"r+") do f
            H.delete_attribute(f["beam_references"], "has_profile")
        end
        @test read(out,:beam_references).profile == ["none"]
        execute!(task,b)
        @test read(out,:beam_references).profile == ["none","none"]
        H.h5open(path,"r+") do f
            g = f["beam_references"]
            H.delete_attribute(g,"has_profile")
            H.delete_object(g,"profile")
        end
        legacy = read(out,:beam_references)
        @test legacy.profile == ["unknown","unknown"]
        execute!(task,b)
        rows = read(out,:beam_references)
        @test keys(legacy) == keys(rows) && rows.profile == ["unknown","unknown","none"]
        H.h5open(path,"r+") do f
            H.set_extent_dims(f["beam_references/profile"],(2,))
        end
        before = read(path)
        @test_throws "profile" execute!(task,b)
        @test read(path) == before && task.next_turn[] == 3
    end
end

mutable struct _GaussianReadout <: AbstractBeamObserver
    beam::Any
    readings::Vector{Float64}
    windows::Int
    bindings::Int
end
_GaussianReadout() = _GaussianReadout(nothing, Float64[], 0, 0)
function Octopus.prepare_observer!(obs::_GaussianReadout, elems)
    obs.beam = only(Octopus._strong_beams_of(elems))
    obs.bindings += 1
    return nothing
end
function Octopus.prepare_observer!(obs::_GaussianReadout, elems, schedule, turns, first_turn)
    empty!(obs.readings)
    obs.windows += 1
    Octopus.prepare_observer!(obs, elems)
end
Octopus.observe!(obs::_GaussianReadout, ctx, rep) = (push!(obs.readings, obs.beam.last_luminosity); nothing)

@testset "A program rebinds Gaussian readouts without restarting the observer window" begin
    energy = @knob gread.energy = TurnProgram(fill(2.5e9, 9))
    ref = ReferenceParticle(:proton; E0=energy)
    k = @knob gread.strength = 1.e-9
    for move in (false, true), method in (:standard, :quadrature)
        set_knob!("gread.strength", 1.e-9)
        readout, inline = _GaussianReadout(), _GaussianReadout()
        mover = _RpKnobMove(3, "gread.strength", 2.e-9)
        g = GaussianStrongBeamSpec(; ns=3, sigz=.01, kbb=k, klum=1., beta=(1.,1.),
                                   sigma=(1.e-4,1.e-4), field_evaluator=method)
        art = RunArtifact(; storage=:memory)
        task = TrackingTask((g,inline); policy=_RP_CPU, reference_program=ref, artifact=art,
                            hooks=move ? (mover,readout) : (readout,), loss_report=false)
        b = _rp_beam(Float64,ref; n=32, rng_id=61092)
        try
            audit = with_execution_audit(() -> execute!(task,b;turns=8))
            @test _rp_receipt(audit,:turn_values).recompiles == Int(move)
            recorded = read(TaskOutput(art), :luminosity; name="strong_beam_1")
            @test recorded.turn == collect(0:7)
            @test length(unique(recorded.value[4:end])) > 1
            @test inline.readings == recorded.value
            @test readout.readings == recorded.value
            @test readout.beam === inline.beam
            @test readout.windows == 1 && readout.bindings == 1 + Int(move)
            @test _rp_receipt(audit,:gaussian_field).field_evaluator === method
            rows = read(TaskOutput(art), :gaussian_fields)
            @test rows.requested == rows.actual == [String(method)]
        finally
            close(art.image)
        end
    end
    set_knob!("gread.strength", 1.e-9)
end

struct _RetuneGaussianField{S} <: AbstractBeamAction
    element::S
    turn::Int
end
function Octopus.apply_action!(action::_RetuneGaussianField, ctx::TrackingContext, rep)
    ctx.turn == action.turn && set_param!(action.element, :field_evaluator, :quadrature)
    return nothing
end

@testset "Gaussian receipts follow first admission and require a new window for later changes" begin
    energy = @knob gbind.energy = TurnProgram(fill(2.5e9,6))
    ref = ReferenceParticle(:proton; E0=energy)
    beam(i) = _rp_beam(Float64,ref; n=32, rng_id=61130+i)
    lens() = GaussianStrongBeamSpec(; ns=1, kbb=1.e-9, beta=(1.,1.), sigma=(.001,.001))
    for saved in (false,true), at in (0,1)
        g = lens()
        art = saved ? RunArtifact(; storage=:memory) : nothing
        readout = _GaussianReadout()
        task = TrackingTask((g,); policy=_RP_CPU, reference_program=ref, artifact=art,
                            hooks=(_RetuneGaussianField(g,at),readout))
        audit = ExecutionAudit()
        run() = with_execution_audit(() -> execute!(task,beam(1); turns=3), audit)
        try
            if at == 0
                run()
                @test readout.beam.field_evaluator === Val(:quadrature)
                @test _rp_receipt(audit,:gaussian_field).field_evaluator === :quadrature
                if saved
                    rows = read(TaskOutput(art),:gaussian_fields)
                    @test rows.requested == rows.actual == ["quadrature"]
                end
            else
                @test_throws "field_evaluator changed" run()
                @test length(readout.readings) == 1
                @test _rp_receipt(audit,:gaussian_field).field_evaluator === :standard
            end
        finally
            saved && art.image !== nothing && close(art.image)
        end
    end
    g = lens()
    task = StrongStrongTask((g,_RetuneGaussianField(g,1)),(DriftSpec(L=.1),);
                            policy=_RP_CPU, reference_programs=(ref,nothing))
    @test_throws "field_evaluator changed" execute!(task,beam(1),beam(2);turns=4)
    for method in (:standard,:quadrature,nothing)
        element = method === nothing ? DriftSpec(L=.1) : lens()
        method === nothing || set_param!(element,:field_evaluator,method)
        fast = TrackingTask((element,); policy=_RP_CPU, loss_report=false)
        audit = with_execution_audit(() -> execute!(fast,beam(1);turns=1))
        @test _rp_receipt(audit,:tracking_turn_timing).fast_path
        methods = [r.values.field_evaluator for r in execution_receipts(audit) if r.consumer === :gaussian_field]
        @test methods == (method === nothing ? Symbol[] : [method])
    end
end

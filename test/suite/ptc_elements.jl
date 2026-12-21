@testset "PTC finite-length element constructors exist" begin
    @test isdefined(Octopus, :CorrectorSpec)
    @test isdefined(Octopus, :RFCavitySpec)
    @test isdefined(Octopus, :CrabCavitySpec)
end

function _ptc_element_complex_jacobian(op, u)
    return hcat((imag.(collect(op(ntuple(j -> complex(u[j], j == k ? 1.0e-28 : 0.0), 6)...))) ./ 1.0e-28
                 for k in 1:6)...)
end

_ptc_element_with(spec; kwargs...) = ElementSpec{kind(spec)}(merge(copy(params(spec)), Dict(kwargs)))

@testset "Distributed corrector uses integrated kicks and the exact magnetic drift" begin
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    h, v, L = 0.03, -0.017, 1.2
    @test compile_runtime(CorrectorSpec(hkick=h, vkick=v))(u...) ==
          compile_runtime(KickerSpec(hkick=h, vkick=v))(u...)
    for nst in (1, 3, 8), order in (2, 4)
        corrector = compile_runtime(CorrectorSpec(L=L, hkick=h, vkick=v,
                                                  nst=nst, integrator_order=order))
        multipole = compile_runtime(MultipoleSpec(L=L, k0=-h/L, k0s=v/L,
                                                  nst=nst, integrator_order=order))
        @test collect(corrector(u...)) ≈ collect(multipole(u...)) atol=3.0e-16 rtol=0
        @test corrector(u...)[6] === u[6]
    end
    # An active finite magnet is more than a central impulse: its changing
    # trajectory accumulates a different length through the distributed field.
    central = compile_runtime(CorrectorSpec(L=L, hkick=h, vkick=v, nst=1))
    distributed = compile_runtime(CorrectorSpec(L=L, hkick=h, vkick=v, nst=16))
    @test maximum(abs.(collect(central(u...)) - collect(distributed(u...)))) > 1.0e-6
end

@testset "Distributed RF and crab zero-length kicks have canonical signs" begin
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    # The reference is gamma0 (hygiene batch); the kick's k is formed from
    # the beta0 the compile derives, by the same expression.
    f, gamma0, phase, a = 197.0e6, 3.2, 0.21, 0.003
    beta0 = sqrt((gamma0 - 1) * (gamma0 + 1)) / gamma0
    k = 2pi*f/(CLIGHT*beta0)
    theta = k*u[5]+phase
    rf = compile_runtime(RFCavitySpec(frequency=f, strength=a,
                                      gamma0=gamma0, phase=phase))
    @test rf.beta0 === beta0
    @test collect(rf(u...)) ≈ [u[1:5]..., u[6]+a*sin(theta)] atol=2.0e-18 rtol=0
    ax, ay = a, -0.4a
    crab = compile_runtime(CrabCavitySpec(frequency=f, strengthX=ax, strengthY=ay,
                                         gamma0=gamma0, phase=phase))
    @test collect(crab(u...)) ≈ [u[1], u[2]+ax*sin(theta), u[3],
        u[4]+ay*sin(theta), u[5], u[6]+k*(ax*u[1]+ay*u[3])*cos(theta)] atol=2.0e-18 rtol=0
    J = _ptc_element_complex_jacobian(crab, u)
    @test J[2,5] ≈ J[6,1] atol=2.0e-16 rtol=0
    @test J[4,5] ≈ J[6,3] atol=2.0e-16 rtol=0
    @test J[2,5] ≈ k*ax*cos(theta) atol=2.0e-16 rtol=0
    # Frequency zero is a defined DC field; the kernel contains no 1/k.
    dc = compile_runtime(CrabCavitySpec(frequency=0, strengthX=ax, phase=phase, gamma0=gamma0))
    @test dc(u...)[2] ≈ u[2]+ax*sin(phase)
    @test dc(u...)[6] === u[6]
end

@testset "Distributed finite-length field maps retain geometry and are symplectic" begin
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    f, L, gamma0 = 197.0e6, 1.2, 3.2
    S = zeros(6,6)
    for j in (1,3,5)
        S[j,j+1] = 1
        S[j+1,j] = -1
    end
    specs = (CorrectorSpec(L=L, hkick=0.03, vkick=-0.017, nst=3),
             RFCavitySpec(L=L, frequency=f, strength=0.003, phase=0.21,
                           gamma0=gamma0, nst=3),
             CrabCavitySpec(L=L, frequency=f, strengthX=0.003, strengthY=-0.001,
                             phase=0.21, gamma0=gamma0, nst=3))
    for spec in specs, order in (2,4)
        op = compile_runtime(_ptc_element_with(spec; integrator_order=order))
        J = _ptc_element_complex_jacobian(op, u)
        @test norm(transpose(J)*S*J-S, Inf) <= 2.0e-12
        @test all(isfinite, op(u...))
    end
    drift = compile_runtime(DriftSpec(L=L))
    for nst in (1,8), order in (2,4), spec in (
            CorrectorSpec(L=L),
            RFCavitySpec(L=L, frequency=f, strength=0, gamma0=gamma0),
            CrabCavitySpec(L=L, frequency=f, gamma0=gamma0))
        op = compile_runtime(_ptc_element_with(spec; nst=nst, integrator_order=order))
        @test collect(op(u...)) ≈ collect(drift(u...)) atol=3.0e-16 rtol=0
    end
    frames = survey(specs)
    @test length(frames) == 3
    @test [frame.s for frame in frames] ≈ [L, 2L, 3L]
    @test collect(frames[end].position) ≈ [0,0,3L]
end

@testset "Distributed element numerical controls reach tracking" begin
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    for spec in (RFCavitySpec(L=1.2, frequency=197.0e6, strength=0.003,
                              phase=0.21, gamma0=3.2, nst=2),
                 CrabCavitySpec(L=1.2, frequency=197.0e6, strengthX=0.003,
                                strengthY=-0.001, phase=0.21, gamma0=3.2, nst=2))
        baseline = collect(compile_runtime(spec)(u...))
        for change in ((nst=8,), (integrator_order=4,), (cavity_totalpath=false,),
                       (gamma0=1.7,))
            changed = collect(compile_runtime(_ptc_element_with(spec; change...))(u...))
            @test maximum(abs.(changed-baseline)) > 1.0e-10
        end
    end
end

@testset "Distributed RF roll controls respect the placement convention" begin
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    spec = RFCavitySpec(L=0.6, frequency=197.0e6, strength=0.003,
        gamma0=3.2, phase=0.2, nst=2, x_offset=0.001, y_offset=-0.002,
        z_offset=0.003, x_pitch=0.0008, y_pitch=-0.0006, tilt=0.031)
    baseline = collect(compile_runtime(spec)(u...))
    # The axisymmetric body commutes with its own roll in Bmad's placement
    # order, while a design roll turns the nonzero pitch axes around it.
    body_rolled = collect(compile_runtime(_ptc_element_with(spec; tilt=0.161))(u...))
    design_rolled = collect(compile_runtime(_ptc_element_with(spec; ref_tilt=0.13))(u...))
    @test maximum(abs.(body_rolled-baseline)) <= 2.0e-16
    @test maximum(abs.(design_rolled-baseline)) > 1.0e-10
    # In MAD-X's placement order the body roll instead turns those axes;
    # this is the setting the generic parameter-effectiveness probe uses.
    madx = _ptc_element_with(spec; misalign_convention=:madx)
    madx_baseline = collect(compile_runtime(madx)(u...))
    madx_rolled = collect(compile_runtime(_ptc_element_with(madx; tilt=0.161))(u...))
    @test maximum(abs.(madx_rolled-madx_baseline)) > 1.0e-10
end

@testset "Distributed element compile validates requests and preserves numeric type" begin
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    for constructor in (CorrectorSpec, RFCavitySpec, CrabCavitySpec)
        params = constructor === CorrectorSpec ? (;L=0.6, hkick=0.002) :
                 constructor === RFCavitySpec ? (;L=0.6, frequency=197.0e6, strength=0.003, gamma0=3.2) :
                 (;L=0.6, frequency=197.0e6, strengthX=0.003, gamma0=3.2)
        for bad in ((L=-1,), (L=Inf,), (nst=0,), (nst=true,), (nst=1.2,),
                    (integrator_order=3,), (integrator_order=true,))
            @test_throws ArgumentError compile_runtime(constructor(; merge(params,bad)...))
        end
        op = compile_runtime(constructor(; params..., numeric_type=Float32))
        @test typeof(op.L) === Float32
        @test all(x -> x isa Float32, op(Float32.(u)...))
        @test typeof(compile_runtime(constructor(; params...)).L) === Float64
        @test Octopus._required_beam_eltype(op) === Float32
    end
    for constructor in (RFCavitySpec, CrabCavitySpec), bad in (
            (frequency=-1,), (frequency=NaN,), (gamma0=1,), (gamma0=0.5,), (gamma0=Inf,),
            (gamma0=NaN,), (phase=Inf,), (cavity_totalpath=1,))
        params = constructor === RFCavitySpec ? (;frequency=197.0e6, strength=0.003, gamma0=3.2) :
                 (;frequency=197.0e6, strengthX=0.003, gamma0=3.2)
        @test_throws ArgumentError compile_runtime(constructor(; merge(params,bad)...))
    end
    @test_throws ArgumentError compile_runtime(RFCavitySpec(frequency=197.0e6, strength=Inf, gamma0=3.2))
    @test_throws ArgumentError compile_runtime(CrabCavitySpec(frequency=197.0e6, strengthX=NaN, gamma0=3.2))
    @test_throws ArgumentError compile_runtime(CorrectorSpec(hkick=Inf))
end

@testset "The PTC finite-length cavities take gamma0 as their one reference input: beta0 refused by name on every route, derived at compile" begin
    # The owner's decision of 2026-12-05 (docs/todo.md, "The PTC finite-length
    # cavities take `beta0` alone"): owner decision 4's rule for the thin
    # cavities applies here too. `gamma0` (or `reference = ReferenceParticle`)
    # is the ONE reference input, `beta0` is derived at compile, `beta0` given
    # alone -- or beside `gamma0`, or stored by any route -- is refused by name
    # with the replacement written out, and a reference at rest or non-finite
    # is refused as the thin cavities and `ReferenceParticle` refuse it.
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    removed(m) = occursin("`beta0`", m) && occursin(Octopus._REMOVED_IN_HYGIENE_BATCH, m) && occursin("gamma0 = ", m)
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    rf(; kw...) = RFCavitySpec(; L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, nst=2, kw...)
    cc(; kw...) = CrabCavitySpec(; L=0.6, frequency=197.0e6, strengthX=0.002, strengthY=-0.001, phase=0.2, nst=2, kw...)
    for (ctor, build, k) in ((RFCavitySpec, rf, :rf_cavity), (CrabCavitySpec, cc, :crab_cavity))
        # (1) The friendly constructors, untyped and typed: beta0 alone, beside
        # gamma0, the old default 1, `nothing` (presence is read).
        m = msg(() -> build(beta0=0.95))
        @test removed(m) && occursin("beta0 = 0.95", m) && occursin("3.2025630761017", m)
        @test removed(msg(() -> build(beta0=0.95, gamma0=3.2)))
        @test occursin("plus `gamma0` spelling", msg(() -> build(beta0=0.95, gamma0=3.2)))
        @test occursin("ultra-relativistic limit", msg(() -> build(beta0=1)))
        @test removed(msg(() -> build(beta0=nothing)))
        @test removed(msg(() -> ctor{Float32}(; L=0.6f0, frequency=197.0f6, beta0=0.95f0)))
        # (2) The remedy written out builds, and its derived beta0 is the 0.95
        # it replaces to rounding (relative 2.3e-16 measured; bound 1e-15).
        g = parse(Float64, match(r"gamma0 = ([0-9.eE+-]+)", m).captures[1])
        op = compile_runtime(build(gamma0=g))
        @test isapprox(op.beta0, 0.95; rtol=1e-15)
        # (3) No reference at all is the physical-input form since plan step 5b
        # (its own testset below): it builds, and a bare compile is refused by
        # name. The degenerate references, by name, at construction (numbers)
        # and at compile (a knob, a raw dictionary).
        @test occursin("no reference is in scope", msg(() -> compile_runtime(build())))
        for bad in (1, 1.0, 0.5, 0.0, Inf, NaN, -3.0)
            @test occursin("gamma0", msg(() -> build(gamma0=bad)))
        end
        @test occursin("must be a number", msg(() -> build(gamma0="3.2")))
        @knob b1ptc.g = 3.2
        try
            live = build(gamma0=@knob_expr(b1ptc.g))
            @test compile_runtime(live).k == compile_runtime(build(gamma0=3.2)).k
            set_knob!("b1ptc.g", 1.0)
            @test occursin("moving", msg(() -> compile_runtime(live)))
            set_knob!("b1ptc.g", Inf)
            @test occursin("moving", msg(() -> compile_runtime(live)))
        finally
            reset_knobs!()
        end
        # (4) `reference = ReferenceParticle(...)` is the energy spelling: its
        # gamma0 is stored, and the cavity is the gamma0-built one bit for bit.
        ref = ReferenceParticle(; charge=1, mc2=Octopus.PMASS_EV, E0=3.2 * Octopus.PMASS_EV)
        byref = build(reference=ref)
        @test getparam(byref, :gamma0) === Octopus.reference_gamma(ref)
        @test collect(compile_runtime(byref)(u...)) == collect(compile_runtime(build(gamma0=Octopus.reference_gamma(ref)))(u...))
        @test occursin("beside `reference`", msg(() -> build(reference=ref, gamma0=3.2)))
        @test occursin("ReferenceParticle", msg(() -> build(reference=3.2)))
        # (5) The flexible form, a spec assignment, a placement override in
        # place and through the derived lattice: refused by name, nothing stored.
        base = Dict{Symbol,Any}(Octopus.params(build(gamma0=3.2)))
        @test removed(msg(() -> ElementSpec{k}(merge(base, Dict{Symbol,Any}(:beta0 => 0.95)))))
        spec = build(gamma0=3.2)
        @test removed(msg(() -> (spec.beta0 = 0.95)))
        @test !Octopus.hasparam(spec, :beta0)
        line = BeamLine("B1PTC", spec, DriftSpec(L=0.5))
        @test removed(msg(() -> (line[1].beta0 = 0.95)))
        @test isempty(getfield(line[1], :overrides))
        @test removed(msg(() -> with_overrides(Lattice(line), ctor => (beta0=0.95,))))
        # (6) `set_param!` is a door too (the one table of removed stored keys,
        # `_REMOVED_STORED_KEYS`, which holds these kinds' `beta0` since the
        # integration folded them in); the compile, for a dictionary mutated
        # past every door (the raw parameter dictionary).
        raw = build(gamma0=3.2)
        @test removed(msg(() -> set_param!(raw, :beta0, 0.95))) && !Octopus.hasparam(raw, :beta0)
        Octopus.params(raw)[:beta0] = 0.95
        @test removed(msg(() -> compile_runtime(raw)))
        # ...and the runtime constructor called directly reads the same table
        # (plan step 4's review, lead R1-10: after the fold-in it ignored a
        # stored `beta0` silently on that route, while the thin twin kept a
        # table-free copy of the check).
        rt = k === :rf_cavity ? Octopus.RFCavity : Octopus.CrabCavity
        @test removed(msg(() -> rt(raw)))
        # (7) The snapshot: an element table and a placement override.
        named = build(gamma0=3.2, name="CAV")
        tline = BeamLine("B1PTCT", named)
        tline[1].x_offset = 1e-3
        text = machine_toml(Machine(Lattice(tline)))
        @test occursin("gamma0 = 3.2", text) && !occursin("beta0", text)
        @test parse_machine(text) isa Machine
        etab = replace(text, "gamma0 = 3.2\n" => "gamma0 = 3.2\nbeta0 = 0.95\n"; count=1)
        @test etab != text && removed(msg(() -> parse_machine(etab)))
        otab = replace(text, "overrides = { x_offset = 0.001 }" => "overrides = { beta0 = 0.95, x_offset = 0.001 }")
        @test otab != text && removed(msg(() -> parse_machine(otab)))
        # (8) gamma0 reaches the map: k is 2*pi*f/(beta0*c) with the derived beta0.
        op32 = compile_runtime(build(gamma0=3.2))
        b = sqrt((3.2 - 1) * (3.2 + 1)) / 3.2
        @test op32.beta0 === b && op32.k === 2 * Float64(pi) * 197.0e6 / (CLIGHT * b)
        @test collect(op32(u...)) != collect(compile_runtime(build(gamma0=1.7))(u...))
        # (9) The typed form compiles in T from a gamma0 stored in T.
        t32 = ctor{Float32}(; L=0.6f0, frequency=197.0f6, gamma0=3.2f0,
                            (k === :rf_cavity ? (strength=0.003f0,) : (strengthX=0.002f0,))...)
        @test getparam(t32, :gamma0) === 3.2f0 && compile_runtime(t32).beta0 isa Float32
    end
    # (10) The schema says it: gamma0 declared (optional since plan step 5b: absent is the physical-input
    # form, its meaning says so), beta0 undeclared on both kinds.
    for ctor in (RFCavitySpec, CrabCavitySpec)
        pm = Octopus.parameter_schema(ctor)
        @test haskey(pm, :gamma0) && !pm.gamma0.required && occursin("physical-input form", pm.gamma0.meaning) &&
              !haskey(pm, :beta0)
        @test occursin("gamma0", Octopus.construction_help(ctor)) && !occursin("beta0=1", Octopus.construction_help(ctor))
    end
end
@testset "The PTC finite-length cavities' omitted gamma0 is the executing beam's reference, as the thin cavities' physical-input form (plan step 5b)" begin
    # The owner's answer 4 of 2026-12-06: `gamma0` omitted (no `reference` either) is taken from the executing
    # beam's reference, as the thin cavities' `voltage` alone is; until plan step 5b it was refused ("needs its
    # reference"). The thin twin (src/elements/rf_cavity.jl) is the model: `_takes_reference_context`, the
    # compile context `_REFERENCE_CONTEXT`, the bare compile refused by name.
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    ref = ReferenceParticle(:proton; E0=3.2 * Octopus.PMASS_EV)
    ref2 = ReferenceParticle(:proton; E0=2.0 * Octopus.PMASS_EV)
    fields(op) = map(f -> getfield(op, f), fieldnames(typeof(op)))
    coords() = Phase6DRep([2.0e-3, -1.0e-3, 5.0e-4], [4.0e-4, 1.0e-4, -2.0e-4], [-3.0e-3, 1.0e-3, 2.0e-4],
                          [2.0e-4, -1.0e-4, 3.0e-5], [4.0e-3, -2.0e-3, 1.0e-2], [1.0e-3, -5.0e-4, 2.0e-4])
    function run(cav, r)
        beam = Beam(coords(), CPUThreadsBackend; reference=r, npart=1.0e10)
        execute!(TrackingTask((DriftSpec(L=0.5), cav, DriftSpec(L=0.5)); policy=cpu, loss_report=false), beam; turns=3)
        return map(a -> copy(Array(a)), coordinate_arrays(beam))
    end
    for (ctor, kw) in ((RFCavitySpec, (L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, nst=2)),
                       (CrabCavitySpec, (L=0.6, frequency=197.0e6, strengthX=0.002, strengthY=-0.001, phase=0.2, nst=2)))
        @testset let ctor = ctor
            # (1) The spec stores no gamma0 and takes the compile context; one that stores it does not.
            s = ctor(; kw...)
            @test !hasparam(s, :gamma0) && Octopus._takes_reference_context(s)
            @test !Octopus._takes_reference_context(ctor(; kw..., gamma0=3.2))
            # (2) A bare compile is refused by name; under a context it is the `reference = ref` cavity bit for bit
            #     (both read the same Float64 `ref.gamma0` into the same `_beta_from_gamma` and round it to the
            #     element's type once: the same operations on the same operands, hence a bitwise pin), untyped
            #     and Float32; a cavity that declares its reference refuses the context.
            @test occursin("physical-input form (no `gamma0` and no `reference`)", msg(() -> compile_runtime(s)))
            @test fields(compile_runtime(s; reference=ref)) == fields(compile_runtime(ctor(; kw..., reference=ref)))
            kw32 = map(v -> v isa Float64 ? Float32(v) : v, kw)
            @test fields(compile_runtime(ctor{Float32}(; kw32...); reference=ref)) ==
                  fields(compile_runtime(ctor{Float32}(; kw32..., reference=ref)))
            @test occursin("declares its own reference", msg(() -> compile_runtime(ctor(; kw..., gamma0=3.2); reference=ref)))
            # (3) Effectiveness at the consumer, `execute!(task, beam)`: the omitted form tracks exactly as the
            #     explicit `gamma0 = reference_gamma(beam.reference)` (the same compiled cavity, (2)); a beam at
            #     another reference moves the coordinates (the reference is read, not a default), and one task
            #     re-executed on that beam recompiles against it.
            omitted = run(s, ref)
            @test omitted == run(ctor(; kw..., gamma0=Octopus.reference_gamma(ref)), ref)
            @test run(s, ref2) == run(ctor(; kw..., gamma0=Octopus.reference_gamma(ref2)), ref2) && run(s, ref2) != omitted
            task = TrackingTask((DriftSpec(L=0.5), s, DriftSpec(L=0.5)); policy=cpu, loss_report=false)
            for (r, expected) in ((ref, omitted), (ref2, run(s, ref2)))
                b = Beam(coords(), CPUThreadsBackend; reference=r, npart=1.0e10)
                execute!(task, b; turns=3)
                @test map(a -> copy(Array(a)), coordinate_arrays(b)) == expected
            end
            # (4) The class form derives one from a template storing gamma0 by `reference`, and a physical-input
            #     template takes one; the snapshot round-trips the form (no gamma0 written or read).
            @test getparam(ctor(ctor(; kw..., gamma0=5.0); name="D", reference=ref), :gamma0) === Octopus.reference_gamma(ref)
            @test getparam(ctor(s; name="D", reference=ref), :gamma0) === Octopus.reference_gamma(ref)
            lat = Lattice(BeamLine("PTCPI", DriftSpec(; name="D", L=0.5), ctor(; kw..., name="C")))
            back = parse_machine(machine_toml(Machine(lat)))[:PTCPI]
            @test back == lat && !hasparam(getfield(line_entries(back.line)[2], :spec), :gamma0)
            # (5) Where the beam's reference is not the local one, refused by name with the spelling that
            #     declares it: downstream of an accelerating cavity (the thin cavities' ordered walk covers the
            #     thin kinds alone), and beside a reference_program (no route prepares this kind).
            acc = ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ref)
            m = msg(() -> execute!(TrackingTask((acc, DriftSpec(L=1.0), s); policy=cpu, loss_report=false),
                                   Beam(coords(), CPUThreadsBackend; reference=ref, npart=1.0e10); turns=1))
            @test occursin("downstream of a ThinAcceleratingCavitySpec", m) && occursin("physical-input form", m)
            @test msg(() -> execute!(TrackingTask((s, DriftSpec(L=1.0), acc); policy=cpu, loss_report=false),
                                     Beam(coords(), CPUThreadsBackend; reference=ref, npart=1.0e10); turns=1)) == "ACCEPTED"
            @knob ptc5b.E0 = 3.0e9
            try
                @knob ptc5b.E0 = TurnProgram([3.2 * Octopus.PMASS_EV + 1.0e6 * n for n in 0:9])
                rref = ReferenceParticle(:proton; E0=@knob_expr(ptc5b.E0))
                go(c) = msg(() -> execute!(TrackingTask((DriftSpec(L=0.5), c); reference_program=rref,
                                                        policy=cpu, loss_report=false),
                                           Beam(coords(), CPUThreadsBackend; reference=ref, npart=1.0e10); turns=2))
                mr = go(s)
                @test occursin("beside a reference_program", mr) && occursin("reference = ref", mr)
                # the remedy as written: the voltage route on the ramp's reference (plan step 7); the strength route
                # on it keeps a plain strength, refused by name since the owner's answer 12 of 2026-12-07
                vkw = ctor === RFCavitySpec ? (L=0.6, frequency=197.0e6, voltage=2.0e5, phase=0.2, nst=2) :
                                              (L=0.6, frequency=197.0e6, voltageX=2.0e5, voltageY=-1.0e5, phase=0.2, nst=2)
                @test occursin("voltage", mr) && occursin("plain number", go(ctor(; kw..., reference=rref)))
                @test go(ctor(; vkw..., reference=rref)) == "ACCEPTED"
            finally
                reset_knobs!()
            end
        end
    end
end
# Replay the public numeric construction, including the line's real survey bind.
# Bound length and distance differ to expose a swapped circumference/ds_turn.
function _turn_cavity_oracle(spec, ref, circumference; dynamic=false)
    op = Octopus._takes_reference_context(spec) ? compile_runtime(spec; reference=ref) : compile_runtime(spec)
    if dynamic
        @test op isa TurnModulated && op.inner === op.base
        op = op.base
    end
    op isa Octopus.ThinRFCavity || return op
    return Octopus._survey_rebind(op, [2.0], [21.0], [spec], circumference, Ref(0), Ref(0))
end
_turn_cavity_bytes(f, base, ref) = least_allocated(() -> f(base, ref))

@testset "Turn values: thin and finite RF and crab realisers match numeric construction and survey" begin
    O = Octopus
    circumference = 100.4
    # A non-representable voltage and energy distinguish the precision of the
    # voltage route's derivation from the precision of the tracking elements.
    first_ref = ReferenceParticle(:proton; E0=2.5e9)
    second_ref = ReferenceParticle(:proton; E0=2.530000037e9)
    function check(make; context=nothing, live=nothing)
        spec = make(TurnValue([0.0, 1.0]; name="cavity scan"))
        base = _turn_cavity_oracle(spec, context, circumference; dynamic=true)
        @test base === _turn_cavity_oracle(make(0.0), context, circumference)
        row = O._TurnRow()
        f = Base.ScopedValues.with(O._REFERENCE_CONTEXT => context) do
            O._turn_realiser(row, spec, base, live === nothing ? nothing : first_ref, circumference)
        end
        for (turn, ref) in ((1, live), (0, live === nothing ? nothing : first_ref))
            O._fill_turn_row!(row, turn)
            want = _turn_cavity_oracle(make(Float64(turn)), ref === nothing ? context : ref, circumference)
            @test f(base, ref) === want
            @test _turn_cavity_bytes(f, base, ref) == 0
            turn == 1 && @test want !== base
        end
    end
    for T in (Float32, Float64)
        check(t -> ThinCrabCavitySpec{3,T}(394e6 + 1e3*t; strengthX=(0.012, 0.04*t, -0.01),
                                             strengthY=(t*0.001, 0, -t), phase=(0.71, t, 0.39*t)))
        check(t -> ThinCrabCavitySpec{40,T}(394e6; strengthX=ntuple(i -> isodd(i) ? i*t : 0.0, 40)))
        check(t -> ThinRFCavitySpec{T}(197e6 + 101*t; strength=0.03*t, phase=t - 0.1, gamma0=3.2+t))
        check(t -> ThinRFCavitySpec{T}(; harmon=11, voltage=234567.89 + 17*t, phase=t);
              context=first_ref, live=second_ref)
        check(t -> ThinRFCavitySpec{T}(; frequency=197e6, voltage=234567.89 + 17*t, phase=t);
              context=first_ref)
        check(t -> ThinRFCavitySpec{T}(; harmon=7, voltage=234567.89, e0=first_ref.E0 +
                t*(second_ref.E0-first_ref.E0), mc2=PMASS_EV, charge=1);
              context=first_ref, live=second_ref)
        for ctor in (RFCavitySpec{T}, CrabCavitySpec{T})
            volts(t) = ctor === RFCavitySpec{T} ? (; voltage=234567.89 + 17*t) :
                                                  (; voltageX=234567.89 + 17*t, voltageY=0.07 - t)
            kicks(t) = ctor === RFCavitySpec{T} ? (; strength=0.003*t) : (; strengthY=0.003*t)
            opts(t) = (; L=0.6, nst=5, integrator_order=4, cavity_totalpath=false,
                        frequency=197e6*(1 - t), phase=0.12 - t)
            check(t -> ctor(; opts(t)..., volts(t)...); context=first_ref, live=second_ref)
            check(t -> ctor(; opts(t)..., volts(t)..., e0=2.5e9 + 137*t, mc2=PMASS_EV, charge=-1))
            # The typed constructor rounds gamma0 before deriving beta.
            # A raw spec keeps its value as given. At 1.001 the two differ
            # in Float32, including at the nominal turn.
            check(t -> ctor(; opts(t)..., kicks(t)..., gamma0=1.001 + 0.1*t))
            k = ctor === RFCavitySpec{T} ? :rf_cavity : :crab_cavity
            check(t -> ElementSpec{k}(; opts(t)..., kicks(t)..., gamma0=1.001 + 0.1*t, numeric_type=T))
            check(t -> ctor(; opts(t)..., kicks(t)...); context=first_ref)
        end
    end
end

@testset "Turn values: RF and crab checks see the realised numbers" begin
    O = Octopus
    ref = ReferenceParticle(:proton; E0=2.5e9)
    function fails(make, needle)
        row = O._TurnRow()
        base = _turn_cavity_oracle(make(0.0), ref, 100.0)
        spec = make(TurnValue([0.0, 1.0]; name="invalid cavity"))
        f = Base.ScopedValues.with(O._REFERENCE_CONTEXT => ref) do
            O._turn_realiser(row, spec, base, nothing, 100.0)
        end
        O._fill_turn_row!(row, 0)
        @test f(base, nothing) === base
        O._fill_turn_row!(row, 1)
        @test_throws needle f(base, nothing)
    end
    fails(t -> ThinCrabCavitySpec(394e6*(1 - t); strengthX=(1e-3,)), "frequency")
    fails(t -> ThinRFCavitySpec(197e6*(1 - t); voltage=1e6), "frequency")
    fails(t -> RFCavitySpec(frequency=197e6, strength=1e-3, gamma0=ref.gamma0 - 2*t), "gamma0")
    fails(t -> CrabCavitySpec(frequency=197e6, voltageX=2e5, e0=ref.E0 + 1e6*t, mc2=ref.mc2), "gamma0")
    fails(t -> ThinRFCavitySpec(197e6; voltage=2e5, e0=ref.E0, mc2=ref.mc2, charge=1 - 2*t), "charge")
    fails(t -> ThinCrabCavitySpec{1,Float32}(394e6; strengthX=(1e100*t,)), "strengthX")
end

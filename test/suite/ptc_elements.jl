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
    f, beta0, phase, a = 197.0e6, 0.95, 0.21, 0.003
    k = 2pi*f/(CLIGHT*beta0)
    theta = k*u[5]+phase
    rf = compile_runtime(RFCavitySpec(frequency=f, strength=a,
                                      beta0=beta0, phase=phase))
    @test collect(rf(u...)) ≈ [u[1:5]..., u[6]+a*sin(theta)] atol=2.0e-18 rtol=0
    ax, ay = a, -0.4a
    crab = compile_runtime(CrabCavitySpec(frequency=f, strengthX=ax, strengthY=ay,
                                         beta0=beta0, phase=phase))
    @test collect(crab(u...)) ≈ [u[1], u[2]+ax*sin(theta), u[3],
        u[4]+ay*sin(theta), u[5], u[6]+k*(ax*u[1]+ay*u[3])*cos(theta)] atol=2.0e-18 rtol=0
    J = _ptc_element_complex_jacobian(crab, u)
    @test J[2,5] ≈ J[6,1] atol=2.0e-16 rtol=0
    @test J[4,5] ≈ J[6,3] atol=2.0e-16 rtol=0
    @test J[2,5] ≈ k*ax*cos(theta) atol=2.0e-16 rtol=0
    # Frequency zero is a defined DC field; the kernel contains no 1/k.
    dc = compile_runtime(CrabCavitySpec(frequency=0, strengthX=ax, phase=phase))
    @test dc(u...)[2] ≈ u[2]+ax*sin(phase)
    @test dc(u...)[6] === u[6]
end

@testset "Distributed finite-length field maps retain geometry and are symplectic" begin
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    f, L, beta0 = 197.0e6, 1.2, 0.95
    S = zeros(6,6)
    for j in (1,3,5)
        S[j,j+1] = 1
        S[j+1,j] = -1
    end
    specs = (CorrectorSpec(L=L, hkick=0.03, vkick=-0.017, nst=3),
             RFCavitySpec(L=L, frequency=f, strength=0.003, phase=0.21,
                           beta0=beta0, nst=3),
             CrabCavitySpec(L=L, frequency=f, strengthX=0.003, strengthY=-0.001,
                             phase=0.21, beta0=beta0, nst=3))
    for spec in specs, order in (2,4)
        op = compile_runtime(_ptc_element_with(spec; integrator_order=order))
        J = _ptc_element_complex_jacobian(op, u)
        @test norm(transpose(J)*S*J-S, Inf) <= 2.0e-12
        @test all(isfinite, op(u...))
    end
    drift = compile_runtime(DriftSpec(L=L))
    for nst in (1,8), order in (2,4), spec in (
            CorrectorSpec(L=L),
            RFCavitySpec(L=L, frequency=f, strength=0),
            CrabCavitySpec(L=L, frequency=f))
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
                              phase=0.21, beta0=0.95, nst=2),
                 CrabCavitySpec(L=1.2, frequency=197.0e6, strengthX=0.003,
                                strengthY=-0.001, phase=0.21, beta0=0.95, nst=2))
        baseline = collect(compile_runtime(spec)(u...))
        for change in ((nst=8,), (integrator_order=4,), (cavity_totalpath=false,),
                       (beta0=0.8,))
            changed = collect(compile_runtime(_ptc_element_with(spec; change...))(u...))
            @test maximum(abs.(changed-baseline)) > 1.0e-10
        end
    end
end

@testset "Distributed RF roll controls respect the placement convention" begin
    u = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    spec = RFCavitySpec(L=0.6, frequency=197.0e6, strength=0.003,
        beta0=0.95, phase=0.2, nst=2, x_offset=0.001, y_offset=-0.002,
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
                 constructor === RFCavitySpec ? (;L=0.6, frequency=197.0e6, strength=0.003) :
                 (;L=0.6, frequency=197.0e6, strengthX=0.003)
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
            (frequency=-1,), (frequency=NaN,), (beta0=0,), (beta0=1.01,),
            (phase=Inf,), (cavity_totalpath=1,))
        params = constructor === RFCavitySpec ? (;frequency=197.0e6, strength=0.003) :
                 (;frequency=197.0e6, strengthX=0.003)
        @test_throws ArgumentError compile_runtime(constructor(; merge(params,bad)...))
    end
    @test_throws ArgumentError compile_runtime(RFCavitySpec(frequency=197.0e6, strength=Inf))
    @test_throws ArgumentError compile_runtime(CrabCavitySpec(frequency=197.0e6, strengthX=NaN))
    @test_throws ArgumentError compile_runtime(CorrectorSpec(hkick=Inf))
end

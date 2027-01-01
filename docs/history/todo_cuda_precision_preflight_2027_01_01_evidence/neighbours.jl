# Exercise the public keyword entry for every registry example on device.
using Octopus, Test
import CUDA

const O = Octopus
@assert CUDA.functional()
println(VERSION, " threads=", Threads.nthreads(), " CUDA.jl=", pkgversion(CUDA),
        " runtime=", CUDA.runtime_version(), " device=", CUDA.name(CUDA.device()))
function refused(f)
    err = try
        f()
        nothing
    catch e
        e
    end
    err isa ArgumentError || error("Expected ArgumentError, got ", typeof(err))
    return err.msg
end

@testset "Precision admission on CUDA" begin
    policy = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=64))
    set_global_rng!(seed=0x5eed, method=:philox)
    device(T) = Phase6DRep(ntuple(d -> CUDA.CuArray(T[1e-4*d*i for i in 1:3]), 6)...)
    saved(r) = map(Array, coordinate_arrays(r))
    r = device(Float32)
    before = saved(r)
    println("resolved=", O._resolve_execution_policy(policy,r))
    kinds = sort!(collect(keys(O.ELEMENT_META_BY_KIND)))
    @test !isempty(kinds)
    audit = with_execution_audit() do
        for kind in kinds
            op = compile_runtime(example_spec(ElementSpec{kind}))
            @test O._required_beam_eltype(op) === Float64
            msg = refused(() -> track!(r, op, 1; policy))
            if O._requires_tracking_task(op)
                @test occursin("requires TrackingTask", msg)
                println(kind, " task-only")
            else
                @test msg == refused(() -> O._check_beam_eltype((op,), Float32))
                @test occursin("Float32", msg) && occursin("Float64", msg)
                println(kind, " ", first(split(msg, ':')))
            end
            @test isequal(saved(r), before)
        end

        # An earlier lifted kernel would publish luminosity before a late mismatch.
        strong = compile_runtime(GaussianStrongBeamSpec{Float32}(kbb=1f-8,
            beta=(1f0,1f0), sigma=(1f-3,1f-3), ns=1))
        strong.last_luminosity = 7
        wrapped = compile_runtime(ThinCrabCavitySpec{1}(394e6; strengthX=(1e-3,),
            phase=(WhiteNoise(1e-3; rng_id=O._unheld_rng_id(6804)),), x_offset=1e-4, ref_tilt=0.01))
        @test wrapped isa O.RefTilted{<:O.MisalignedElement{<:TurnModulated}}
        late = (strong, O.CompositeLine((wrapped,)))
        msg = refused(() -> track!(r, late, 1; policy))
        @test occursin("ThinCrabCavity", msg) && occursin("ThinCrabCavitySpec{1,Float32}", msg)
        @test strong.last_luminosity == 7 && isequal(saved(r), before)
        @test endswith(refused(() -> O._check_strong_strong_beam_eltype(late, 2, r)), msg)
    end
    launches = filter(x -> x.consumer in (:cuda_fused_launch,:cuda_weak_strong_launch),
                      execution_receipts(audit))
    @test isempty(launches)
    println("registry entries=", length(kinds), " launches on refusal=", length(launches))

    # Execute the corrected line in the precision of the existing coordinates.
    nominal = compile_runtime(ThinCrabCavitySpec{1,Float32}(394e6; strengthX=(1e-3,),
        phase=(WhiteNoise(1e-3; rng_id=O._unheld_rng_id(6804)),), x_offset=1e-4, ref_tilt=0.01))
    live = with_execution_audit() do
        track!(r, nominal, 1; policy)
    end
    receipt = only(filter(x -> x.consumer === :cuda_fused_launch, execution_receipts(live)))
    println("matched ", receipt.values)
    @test receipt.values.threads == 64 && receipt.values.particles == 3
    @test all(x -> all(isfinite,x), saved(r)) && !isequal(saved(r), before)
end

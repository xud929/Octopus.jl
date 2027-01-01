# julia --startup-file=no --project=. --threads=4 neighbours.jl
# Exact one-turn Float16 damping with identity optics. A zero emittance
# requests a draw and must be refused before the first map can move a beam.
using Octopus, Test
import CUDA
@assert CUDA.functional()
println("Julia ", VERSION, " threads=", Threads.nthreads(), " CUDA.jl ", pkgversion(CUDA),
        " runtime=", CUDA.runtime_version(), " ", CUDA.name(CUDA.device()))

function run_case(policy, storage, method)
    T = Float16
    turns = (4, 8, 16)
    spec = LumpedRadSpec{T}(; damping_turns=turns, tracking_method=method)
    op = compile_runtime(spec)
    q = T.((1, -1, 0.5, -0.5, 0.25, -0.25))
    input = map(x -> T[x, -x, x/2], q)
    rep() = Phase6DRep(map(v -> storage(copy(v)), input)...)
    snapshot(r) = map(Array, coordinate_arrays(r))
    target = ntuple(i -> T.(Float64.(input[i]) .* exp(-1.0 / turns[cld(i, 2)])), 6)
    @test target != input
    for task in (false, true)
        r = rep()
        @test snapshot(r) == input
        println(typeof(method), " task=", task, " ", Octopus._resolve_execution_policy(policy, r))
        audit = with_execution_audit() do
            if task
                execute!(TrackingTask((spec,); policy), r)
            else
                track!(r, op, 1; policy)
            end
        end
        @test snapshot(r) == target
        launches = filter(x -> x.consumer === :cuda_fused_launch, execution_receipts(audit))
        if policy isa CUDAExecutionPolicy
            launch = only(launches)
            @test launch.values.threads == 64 && launch.values.particles == 3
            println("  launch ", launch.values)
        else
            @test isempty(launches)
        end
    end
    zero_emit = LumpedRadSpec{T}(; damping_turns=turns, emit=(0, 0, 0))
    r = rep()
    audit = with_execution_audit() do
        @test_throws "counter RNG" track!(r, (op, compile_runtime(zero_emit)), 1; policy)
        @test_throws "counter RNG" execute!(TrackingTask((spec, zero_emit); policy), r)
    end
    @test snapshot(r) == input
    @test !any(x -> x.consumer === :cuda_fused_launch, execution_receipts(audit))
end

@testset "Damping on matched Float16 coordinates" begin
    for (policy, storage) in ((CPUThreadsExecutionPolicy(threads=4), identity),
                              (CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=64)), CUDA.CuArray))
        for method in (Damping6DMap(), Radiation6DMap())
            @testset "$(typeof(policy)) $(typeof(method))" begin
                run_case(policy, storage, method)
            end
        end
    end
end

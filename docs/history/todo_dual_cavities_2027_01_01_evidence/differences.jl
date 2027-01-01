# Check each backend against fresh numeric tasks on the same backend.
using Octopus, ForwardDiff
import CUDA
@assert CUDA.functional() && Threads.nthreads() == 4
@assert Base.get_extension(Octopus, :OctopusForwardDiffExt) !== nothing
println("Julia ", VERSION, ", threads ", Threads.nthreads(), ", ForwardDiff ",
        pkgversion(ForwardDiff), ", CUDA ", pkgversion(CUDA), ", ", CUDA.name(CUDA.device()))

function exit_coordinates(ctor, L, strength, phase, gpu)
    s = ctor(394e6; strength, gamma0=3., L, phase)
    T = numeric_type(s)
    u = (0.003,0.002,-0.0001,-0.0003,0.035,0.002)
    r = Phase6DRep(map(x -> gpu ? CUDA.CuArray(T[x]) : T[x], u)...)
    policy = gpu ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    task = TrackingTask((s,); policy)
    audit = with_execution_audit(() -> execute!(task,r; turns=1))
    binding = only(a for a in execution_receipts(audit) if a.consumer === :tracking_line_binding)
    @assert binding.backend === (gpu ? CUDABackend : CPUThreadsBackend)
    @assert binding.values.circumference === L && task.next_turn[] == 1
    if phase isa TurnValue
        tv = only(a for a in execution_receipts(audit) if a.consumer === :turn_values)
        @assert tv.backend === binding.backend && tv.values.first_turn == 0
        @assert tv.values.turns == tv.values.fills == 1 && only(tv.values.placements).field == "phase"
    end
    return map(a -> only(Array(a)), coordinate_arrays(r))
end

for gpu in (false,true), ctor in (ThinRFCavitySpec, ThinAcceleratingCavitySpec), L in (0.0,0.625)
    s, h = 0.01, 2.0^-18
    plain(a) = exit_coordinates(ctor,L,a,0.31,gpu)
    dx = (plain(s+h) .- plain(s-h)) ./ (2h)
    x = plain(s)
    for phase in (0.31, TurnValue([0.31];nominal=0.19,name="phase"))
        actual = exit_coordinates(ctor,L,ForwardDiff.Dual(s,1.0),phase,gpu)
        d = map(y -> only(ForwardDiff.partials(y)),actual)
        err = maximum(abs, ForwardDiff.value.(actual) .- x)
        derr = maximum(abs, d .- dx)
        println(ctor, " gpu=",gpu," L=",L," live=",phase isa TurnValue,
                " dpz=",d[6]," finite_difference=",dx[6]," max_value=",err," max_derivative=",derr)
        flush(stdout)
        @assert abs(dx[6]) > 0.1 && err <= 16eps(Float64) && derr <= 1e-10
    end
end

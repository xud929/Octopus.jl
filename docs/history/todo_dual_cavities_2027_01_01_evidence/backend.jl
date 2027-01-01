# Exercise the script-mode inclusion of the same extension rules before
# running the project's tracking consistency script at its CUDA gate size.
include(abspath("src/Octopus.jl"))
using .Octopus, ForwardDiff
@assert Octopus._HAS_FORWARDDIFF_SCRIPT_MODE && Octopus.CUDA.functional()
@assert Threads.nthreads() == 4
for ctor in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
    spec = ctor(394e6; strength=ForwardDiff.Dual(0.01,1.0), gamma0=3., L=0.625)
    @assert Octopus.total_length(BeamLine("R",spec)) === Octopus._runtime_arc_length(compile_runtime(spec)) === 0.625
end
println("Script-mode ForwardDiff length controls passed")
flush(stdout)
include(abspath("validation/tracking_backend_consistency.jl"))
@assert gpu_arm && _cuda_visible() && N == Octopus._cross_backend_particles("gate")
println((;N,turns,atol,rtol,seed,gpu_arm))

# Host-built lattice tables reach the single-plane and stacked CUDA routes.
using Octopus, CUDA

CUDA.functional() || error("The lattice backend comparison requires CUDA")
println(CUDA.name(CUDA.device()))
for T in (Float32, Float64), mode in (:wavefront, :sequential), cache in (true, false)
    tol = T === Float32 ? (; atol=2.e-8, rtol=2.e-4, luminosity_rtol=2.e-6) : NamedTuple()
    c = StrongStrongPICBackendConsistencyContract(; n_particles=4000,
        green_type=:lattice, batch_mode=mode, green_cache=cache, beam_precision=T, tol...)
    r = validate(c)
    println((T, mode, cache), " ", r.passed, " ", r.message)
    println([(k, r.metrics[k]) for k in (:precision_passed, :gpu_solver_numeric_type,
        :beam_precision, :cuda_route, :global_rel_error, :max_abs_error, :luminosity_rel_error)])
    r.passed || error(r.message)
end

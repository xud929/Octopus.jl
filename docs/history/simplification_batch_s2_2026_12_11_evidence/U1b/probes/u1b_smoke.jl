# Unit U1b: a smoke run of the tree after the removal: the package loads, the metadata validates, both
# `element_help` forms print, the instance set builds in both precisions, the contract's G on CPU against CPU and
# (where a device is visible) CPU against CUDA, `_rounding_g` on a synthetic CUDA arm, the split's own beam check.
#   jl-U1b --project=. --threads=4 u1b_smoke.jl
using Octopus, Logging, Test
const O = Octopus
t0 = time()
@show validate_element_metadata()
println(first(sprint(io -> element_help(io, QuadrupoleSpec)), 200))
println(first(sprint(io -> element_help(io, :quadrupole)), 200))
for T in (Float64, Float32)
    rows = with_logger(() -> O._rounding_instances(T), NullLogger())
    println("instances $(T): ", length(rows), " (", count(r -> r.arms === :cpu, rows), " on the CPU arm alone); turns 2: ",
            [r.label for r in rows if r.turns == 2])
end
r = validate(ElementTrackingBackendConsistencyContract(; line=(QuadrupoleSpec(L=0.3, k1=1.2),), n_particles=64, turns=2))
println("CPU/CPU: ", r.status, " ", [k => r.metrics[k] for k in sort!(collect(keys(r.metrics)); by=string) if startswith(string(k), "rounding")])
if O._HAS_CUDA && O.CUDA.functional()
    for line in ((QuadrupoleSpec(L=0.3, k1=1.2),), (SBendSpec(L=1.0, h=2.5, b0=2.5),), (DriftSpec(L=0.5), SBendSpec(L=1.0, h=2.5, b0=2.5)))
        rc = validate(ElementTrackingBackendConsistencyContract(; line=line, n_particles=400, turns=3, backend_b=CUDABackend))
        println("CPU/CUDA ", line, ": ", rc.status, " judged=", rc.metrics[:rounding_judged], " ", rc.metrics[:rounding_note],
                " | ", rc.metrics[:rounding_summary])
    end
end
@show O._cuda_split_point_beam_holds(O._cuda_split_point_beam(Float64))
@show O._LATTICE_SURVIVAL_THRESHOLD
println("smoke done in ", round(time() - t0; digits=1), " s")

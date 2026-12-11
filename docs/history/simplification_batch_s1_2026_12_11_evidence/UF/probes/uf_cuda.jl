# UF probe: the CUDA arm of the twins on the contract's 2000-particle Float64 beam, 3 turns: CPU :exact against
# CPU :drift_kick (the integration), CUDA :exact against CPU :exact (the backends), CUDA :exact against CPU
# :drift_kick (the test's comparison); the max |a - b| and ulps of scale per coordinate.
# run: jl-UF --project=<tree> --threads=4 uf_cuda.jl
using Octopus
const O = Octopus
println("pathof(Octopus) = ", pathof(Octopus))
kw = (e1=0.05, e2=-0.03, fint1=0.5, fint2=0.4, hgap1=0.02, hgap2=0.025)
ex, dk = map(m -> compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_model=m, kw...)),
             (:exact, :drift_kick))
base = O._contract_default_initial_rep(2000, Float64)
run(op, B, P) = (r = O._contract_rep_for_backend(base, B); track!(r, (op,), 3; policy=P()); r)
cex = run(ex, CPUThreadsBackend, CPUThreadsExecutionPolicy)
cdk = run(dk, CPUThreadsBackend, CPUThreadsExecutionPolicy)
gex = run(ex, CUDABackend, CUDAExecutionPolicy)
gdk = run(dk, CUDABackend, CUDAExecutionPolicy)
show(label, a, b) = (ag = O._cross_backend_agreement(a, b);
    println(rpad(label, 34), join(("$(k) $(round(r.max_abs; sigdigits=3)) ($(round(r.ulps_of_scale; sigdigits=4)) u, scale $(round(r.scale; sigdigits=3)))" for (k, r) in pairs(ag)), "  ")))
show("CPU exact vs CPU dk", cex, cdk)
show("CUDA exact vs CPU exact", gex, cex)
show("CUDA dk vs CPU dk", gdk, cdk)
show("CUDA exact vs CPU dk", gex, cdk)

# jl-U1a --project=. --threads=4 u1a_smoke.jl (unit U1a, 2026-12-11): the reader on a few instances, CPU and CUDA, N 400
using Octopus, Printf
const O = Octopus
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
println("CUDA arm: ", cuda === nothing ? "none" : "yes")
labels = isempty(ARGS) ? ["drift L=0.35", "sbend quarter turn (F-162)", "thin lens k1l 100 then a 1 cm drift (R1-1)", "radiation damping in maps",
                          "strong beam elliptic", "solenoid at the 3.14 rad per step edge", "aperture killing"] : ARGS
for T in (Float64, Float32)
    rows = O._cross_backend_regime_instances(T)
    for lab in labels
        r = only(x for x in rows if x.label == lab)
        t0 = time()
        res = O._rounding_read(lab, r.element, T; turns=3, cuda=cuda,
                               runtime_label=r.element isa O.AbstractTrackOp ? lab : nothing)
        @printf("%-60s %s %6.1f s  verified=%s violations=%d named=%d notes=%d decl=%s\n", lab, T, time() - t0, res.verified,
                length(res.violations), length(res.named), length(res.notes), res.declared === nothing ? "-" : res.declared.regime)
        foreach(v -> println("   RED ", v), res.violations)
        foreach(v -> println("   NAMED ", v), res.named)
        isempty(res.notes) || println("   NOTE ", first(res.notes))
        w = Dict{Symbol,Float64}()
        for row in res.rows
            q = max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda) / row.C_A
            q > get(w, row.c, 0.0) && (w[row.c] = q)
        end
        println("   worst d / C_A per coordinate: ", join(("$(c)=$(@sprintf("%.3g", v))" for (c, v) in sort!(collect(w); by=first)), " "))
    end
end

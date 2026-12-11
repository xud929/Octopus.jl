# FX1: every regime-table row whose element compiles to a drift-kick body or lies in the drift-kick window, in
# both precisions: its class (measured, bound, regime head), edge tag, departure, CPU survival at 10000 over 3
# turns, and (GPU=1) CPU against CUDA worst over every count and turn count with the official readers.
include("lib.jl")
const GPU = get(ENV, "GPU", "0") == "1"
for T in (Float64, Float32)
    for r in O._cross_backend_regime_instances(T)
        r.element isa O.AbstractElementSpec || continue
        op = quiet(() -> compile_runtime(r.element))
        op isa O.LatticeMagnet || continue
        (route(op) === :drift_kick || O._dk_design_dies(op) || occursin("drift-kick", r.label)) || continue
        cls = O._tracked_rounding_class(r.element)
        alive = survival(op, 10000, T, 3)[end]
        s = rpad(r.label, 100) * " " * rpad(string(T), 8) * " edge " * rpad(string(r.edge), 48) * " measured " * string(cls.measured) *
            " bound " * string(O._cross_backend_bound(cls, T)) * " dep " * string(round(O._dk_design_departure(op, 3); sigdigits=4)) *
            " alive " * string(alive) * " | " * first(cls.regime, 60)
        if GPU
            worst = 0.0; wk = ""
            for n in (400, 1024, 2000, 10000)
                c = crossbackend(op, cls, n, T)
                c.worst > worst && (worst = c.worst; wk = "$(c.wk) t$(c.wt) n$(n)")
                c.viol && (s *= " VIOLATION(n=$n)")
            end
            s *= " | worst $(worst) $(wk)"
        end
        println(s); flush(stdout)
    end
end

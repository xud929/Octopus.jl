# Where a BigFloat turn table fails (tree 634d7d3): the regime row "rf modulated" widened to BigFloat with its table
# converted by the inner constructor; the stack of the error.
include(joinpath(@__DIR__, "m_common.jl"))
install_draw_seam()
el = regime_row(Float64, "rf modulated").element
t = getfield(el, :params)[:phase_noise]
println("table: ", typeof(t), " fields ", fieldnames(typeof(t)))
try
    Octopus.TurnTable(BigFloat.(t.offsets); name=t.name)
catch err
    println("TurnTable(::Vector{BigFloat}; name) -> ", sprint(showerror, err)[1:min(end, 200)])
end
bt = Octopus.TurnTable{BigFloat}(BigFloat.(t.offsets), t.digest, t.name, t.resolved_seed)
p = Dict{Symbol,Any}(k => v for (k, v) in getfield(el, :params)); p[:phase_noise] = bt
big = O._cross_backend_in_precision(ElementSpec{:thin_rf_cavity}(p), BigFloat)
DRAW_SHADOW[] = Float64
try
    op = compile_runtime(big)
    println("compiled: ", typeof(op).name.name)
    r = tracked(big, CPU, widen_rep(O._contract_default_initial_rep(8, Float64), BigFloat), 3)
    println("tracked ok")
catch err
    println("ERROR: ", sprint(showerror, err)[1:min(end, 300)])
    for (i, fr) in enumerate(stacktrace(catch_backtrace()))
        i > 14 && break
        println("   ", fr)
    end
end

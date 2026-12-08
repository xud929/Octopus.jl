using Octopus; const O = Octopus
setprecision(BigFloat, 256)
row = only(r for r in O._cross_backend_regime_instances() if r.label == "radiation exciting")
el = O._cross_backend_in_precision(row.element, BigFloat)
base = O._contract_default_initial_rep(4, Float64)
rep = Phase6DRep((BigFloat.(a) for a in coordinate_arrays(base))...)
try
    O._cross_backend_track!(rep, el, O._contract_policy(CPUThreadsBackend), 1)
catch e
    bt = catch_backtrace()
    st = stacktrace(bt)
    println(typeof(e)); for f in st[1:min(end, 12)]; println("  ", f); end
    println("  ... ", length(st), " frames; distinct: ")
    for f in unique(string.(st))[1:min(end, 25)]; println("    ", first(f, 200)); end
end

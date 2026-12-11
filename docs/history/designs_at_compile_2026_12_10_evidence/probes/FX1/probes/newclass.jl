# FX1: the tree's class (measured, bound) of every instance of FX1's survival grids, both precisions (host only)
include("lib.jl")
println(join(["order", "angle", "nst", "k1", "kfac", "T", "route", "measured", "bound", "regime"], "\t"))
for f in ("surv_o2", "surv_o4", "survm_o2", "survm_o4")
    for (i, line) in enumerate(eachline("/tmp/claude-octopus-s9d/FX1/out/$(f).tsv"))
        i == 1 && continue
        c = split(line, '\t')
        order = parse(Int, c[1]); angle = parse(Float64, c[2]); nst = parse(Int, c[3]); k1 = parse(Float64, c[4]); kfac = parse(Float64, c[5])
        spec = dkspec(angle=angle, nst=nst, k1=k1, kfac=kfac, order=order)
        for T in (Float64, Float32)
            op = try compile(spec, T) catch; continue end
            cls = O._cross_backend_rounding(op)
            println(join(Any[order, c[2], c[3], c[4], c[5], T, route(op), cls.measured, O._cross_backend_bound(cls, T), first(cls.regime, 50)], "\t"))
        end
    end
end

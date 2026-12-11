# O4 phase 2: every regime-table row and rounding-triage instance whose class reads `_dk_design_dies` (the new
# UNMEASURED guard for a magnet in the drift-kick window whose full-kick design does not exist), and every
# element of the rows whose route is :drift_kick or in the window; prints label, route, measured, regime.
using Octopus
const O = Octopus
function walk(x, f)
    x isa O.LatticeMagnet && return f(x)
    (x isa AbstractDict || x isa Memory || x isa O.AbstractElementSpec) && return
    if x isa Tuple || x isa AbstractVector
        foreach(y -> walk(y, f), x)
    elseif isstructtype(typeof(x)) && !(x isa AbstractString) && !(x isa Number) && !(x isa Symbol) && !(x isa Module)
        for fn in fieldnames(typeof(x)); isdefined(x, fn) && walk(getfield(x, fn), f); end
    end
end
n = 0
for T in (Float64, Float32)
    for r in O._cross_backend_regime_instances(T)
        el = r.element
        op = try el isa O.AbstractElementSpec ? compile_runtime(el) : el isa Tuple ? map(e -> e isa O.AbstractElementSpec ? compile_runtime(e) : e, el) : el catch; continue end
        walk(op, m -> begin
            global n += 1
            if O._dk_design_dies(m)
                println("DIES row ", r.label, " ", T, " measured ", O._cross_backend_rounding(m).measured)
            end
        end)
    end
end
println("ROWS walked magnets: ", n)

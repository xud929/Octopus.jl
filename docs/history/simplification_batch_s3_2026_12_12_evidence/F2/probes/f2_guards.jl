# numactl --cpunodebind=0 --membind=0 jl-F2 --project=. --threads=4 f2_guards.jl (unit F2, 2026-12-12): every declaration's
# witness rows (test/suite/common.jl's ROUNDING_DECLARATION_WITNESSES) on each side of its guard, in both precisions,
# without a read: the regimes each row's ops declare in T (`_rounding_declared_members`, through `_declared_for`), and
# the beyond rows. A static check of the guards' edges, seconds.
using Octopus, Logging, Test
const O = Octopus
# the witness table and the causes helper, read out of test/suite/common.jl (which needs the suite's driver to include)
let text = read(joinpath(pkgdir(Octopus), "test", "suite", "common.jl"), String)
    a = findfirst("const ROUNDING_DECLARATION_WITNESSES", text).start
    b = findfirst("\n# Every regime literal", text).start
    c = findfirst("function rounding_declared_causes", text).start
    d = findnext("\nend\n", text, c).stop
    include_string(Main, text[a:b] * "\n" * text[c:d])
end
for T in (Float64, Float32)
    labels = String[]
    for (_, w) in ROUNDING_DECLARATION_WITNESSES
        push!(labels, w.outside)
        push!(labels, w.inside isa AbstractString ? w.inside : getfield(w.inside, Symbol(T)))
    end
    rows = Dict(r.label => r for r in with_logger(() -> O._rounding_instances(T; labels=unique(labels)), NullLogger()))
    decl(r) = join((d.regime for (_, d) in O._rounding_declared_members(O._rounding_compiled_ops(r.element), T)), " || ")
    for regime in sort!(collect(keys(ROUNDING_DECLARATION_WITNESSES)))
        w = ROUNDING_DECLARATION_WITNESSES[regime]
        inside = rows[w.inside isa AbstractString ? w.inside : getfield(w.inside, Symbol(T))]
        cause = findfirst(c -> c.regime == regime, rounding_declared_causes(inside.element))
        declared_here = cause !== nothing && O._declared_in(rounding_declared_causes(inside.element)[cause], T)
        ok_in = occursin(regime, decl(inside)); ok_out = !occursin(regime, decl(rows[w.outside]))
        println(T, " | ", regime[1:min(end, 70)], " | in T: ", declared_here, " | inside ", ok_in, " (", inside.label, ", ",
                inside.turns, " turns) | outside ", ok_out, " (", w.outside, ")")
        for b in (haskey(w, :beyond) ? O._rounding_declaration_beyond_rows(T) : [])
            println("    beyond ", b.label, ": declared \"", decl(b), "\", turns ", b.turns)
        end
    end
end

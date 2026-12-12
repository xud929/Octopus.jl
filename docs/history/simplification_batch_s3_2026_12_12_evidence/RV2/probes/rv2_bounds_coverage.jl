# rv2_bounds_coverage.jl (reviewer RV2, 2026-12-12): the coverage of unit F2's declared-bounds tripwire
# (`rounding_suite_declared_bounds`, test/suite/common.jl on 2818aee / 1782a0b). The tripwire reads the set's declared
# instances (a line of one op whose declaration the reader reads, `r.declared`) and checks each cause's stated bound
# against the rule from the worst reading of the coordinates it bounds; a cause reached only as a member of a longer
# line, or bounding nothing on the coordinates its instances name, is skipped without a word. Static (no reading): per
# precision, every cause the set's ops declare (`_rounding_declared_members`, through `_declared_for`) with each bound
# it states in that precision, and whether a declared instance of the set carries it (one op, that op declared), i.e.
# whether the tripwire can read it. Usage: julia --project=<tree> rv2_bounds_coverage.jl
using Octopus, Logging
const O = Octopus
for T in (Float64, Float32)
    rows = with_logger(() -> O._rounding_instances(T), NullLogger())
    seen = Dict{String,Set{String}}()      # cause regime => labels where it is a member
    single = Dict{String,Set{String}}()    # cause regime => labels where it is the instance's own declaration
    bounds = Dict{String,Any}()
    for r in rows
        ops = collect(O._rounding_compiled_ops(r.element))
        members = O._rounding_declared_members(ops, T)
        own = length(ops) == 1 && length(members) == 1 && members[1][1] === ops[1]
        for (op, d) in members, k in O._declared_causes(d)
            push!(get!(seen, k.regime, Set{String}()), r.label)
            own && push!(get!(single, k.regime, Set{String}()), r.label)
            bounds[k.regime] = (exact=O._declared_exact(k, T), cpu_cuda=O._declared_cpu_cuda(k, T), coordinates=k.coordinates)
        end
    end
    println("# ", T, ": ", length(rows), " rows; ", length(seen), " causes declared on some op of the set")
    for regime in sort!(collect(keys(seen)))
        b = bounds[regime]
        n1 = length(get(single, regime, Set{String}()))
        println(n1 == 0 ? "  MEMBER ONLY  " : "  tripwire     ", first(regime, 110), " | exact ", b.exact, ", cpu_cuda ", b.cpu_cuda,
                " on ", b.coordinates, " | declared instances ", n1, ", rows holding it ", length(seen[regime]))
        n1 == 0 && println("      rows: ", join(first(sort!(collect(seen[regime])), 4), "; "))
    end
end

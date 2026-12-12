# jl-U1a --project=. --threads=4 u1a_instances.jl (unit U1a, 2026-12-11): the instance set per precision, its turns and
# its declarations (no tracking but the survival probes)
using Octopus, Printf
const O = Octopus
for T in (Float64, Float32)
    t0 = time()
    inst = O._rounding_instances(T)
    println("== $(T): $(length(inst)) instances in $(round(time() - t0; digits=1)) s; arms :cpu on ",
            join([r.label for r in inst if r.arms === :cpu], ", "))
    for r in inst
        r.turns < 3 && println("   turns $(r.turns): $(r.label)", r.aperture ? " (holds an aperture)" : "")
    end
    for r in inst
        ops = O._rounding_compiled_ops(r.element)
        m = O._rounding_declared_members(ops, T)
        isempty(m) && continue
        P1 = O._rounding_spec_count(r.element)
        println("   declared ", P1 == 1 ? "instance" : "member of a line ($(P1) specs)", ": ", r.label, " -> ",
                join(unique(d.regime for (_, d) in m), " || "))
    end
end

# Unit U1b: the instance set's rows by value, so the move of the kept regime-table rows into `_rounding_instances`
# is shown to keep every instance (docs/design/rounding_simplification.md, section 4.3; the brief's item 1).
# Run on the base tree (82f9806) and on the unit's tree; the two outputs must be equal but for the rows the unit
# changes on purpose (named in its report). Usage:
#   jl-U1b --project=<tree> --threads=4 u1b_instance_keys.jl > out
using Octopus, Logging
const O = Octopus
with_logger(NullLogger()) do
    for T in (Float64, Float32)
        rows = O._rounding_instances(T)
        println("== $(T): $(length(rows)) rows")
        for r in rows
            ops = O._rounding_compiled_ops(r.element)
            # by value: the printed key (a type prints by its name; `hash` of a type is per process)
            k = hash(sprint(show, O._line_key(Tuple(ops)); context=:limit => false))
            println(rpad(r.label, 110), " turns=", r.turns, " arms=", r.arms, " runtime=", r.runtime_label !== nothing,
                    " aperture=", r.aperture, " ops=", length(ops), " key=", string(k; base=16))
        end
    end
end

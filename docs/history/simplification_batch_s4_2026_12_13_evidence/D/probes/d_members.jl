# numactl --cpunodebind=1 --membind=1 jl-D --project=<tree> --threads=4 d_members.jl (unit D, 2026-12-13): per precision,
# every row of the instance set whose ops hold a declared op, as the member rule reads it at the row's turns
# (`_rounding_declared_of`): a declared instance (its causes) or a line's declared members (each member's causes and
# whether it bounds CPU against CUDA in T, which makes the line's G NOT JUDGED); and, per cause, whether it is the
# bounding cause of some coordinate on some declared instance (the static half of the declared bounds' tripwire).
using Octopus, Logging
const O = Octopus
tree = try readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) catch; "?" end
println("# tree $(tree) at $(pkgdir(Octopus))")
for T in (Float64, Float32)
    set = with_logger(() -> O._rounding_instances(T), NullLogger())
    seen = Set{String}(); bounding = Set{String}()
    for r in set
        ops = O._rounding_compiled_ops(r.element)
        # at the row's turns where the tree's member rule takes them (unit D's), else as the base reads (3 turns)
        dec = try
            O._rounding_declared_of(ops, T, O._rounding_spec_count(r.element); turns=max(r.turns, 1))
        catch err
            err isa MethodError || rethrow()
            O._rounding_declared_of(ops, T, O._rounding_spec_count(r.element))
        end
        if dec.declared !== nothing
            d = dec.declared
            for k in O._declared_causes(d)
                push!(seen, k.regime)
            end
            for (bound, c) in ((f, c) for f in (O._declared_exact, O._declared_cpu_cuda) for c in d.coordinates)
                b = bound(d, T, c)
                b === nothing && continue
                for k in O._declared_causes(d)
                    (c in k.coordinates && bound(k, T) == b) && push!(bounding, k.regime)
                end
            end
        end
        for (op, d) in dec.members
            println("$(T) MEMBER $(r.label) | $(nameof(typeof(op))) | cpu_cuda bound in T: $(O._declared_cpu_cuda(d, T) !== nothing) | ",
                    join((k.regime for k in O._declared_causes(d)), " || "))
        end
    end
    for k in sort!(collect(seen))
        println("$(T) CAUSE $(k in bounding ? "bounds    " : "BOUNDS NONE") $(k)")
    end
end

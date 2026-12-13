# rv3_line_members.jl (reviewer RV3, 2026-12-13): which rows of the instance set lose G to a declared member (the
# reader's member rule: a line holding a member whose declared class bounds CPU against CUDA in T has G NOT JUDGED,
# `_rounding_g`), on the tree it runs on: per row holding more than one compiled op or a wrapped line, the declared
# members (`_rounding_declared_members`, at the row's turns where the tree's reader takes them) and the causes among them
# bounding CPU against CUDA in T; and the same for a few lines built here with a pitched magnet among plain ones (a
# misaligned lattice, as a user's). Usage: julia --project=. rv3_line_members.jl <Float64|Float32>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
P(s) = O._cross_backend_in_precision(s, T)
println("# ", T, ", tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end))
members(ops, turns) = try
    O._rounding_declared_members(ops, T; turns=turns)
catch
    O._rounding_declared_members(ops, T)
end
function report(label, el, turns)
    ops = O._rounding_compiled_ops(el)
    dec = try
        O._rounding_declared_of(ops, T, O._rounding_spec_count(el); turns=turns)
    catch
        O._rounding_declared_of(ops, T, O._rounding_spec_count(el))
    end
    isempty(dec.members) && return
    blocking = [(op, d) for (op, d) in dec.members if O._declared_cpu_cuda(d, T) !== nothing]
    @printf("%-80s %d ops, %d declared members, G %s\n", first(label, 80), length(ops), length(dec.members),
            isempty(blocking) ? "judged" : "NOT JUDGED")
    for (op, d) in blocking
        println("    blocking: ", nameof(typeof(op)), " in \"", join((c.regime for c in O._declared_causes(d) if O._declared_cpu_cuda(c, T) !== nothing), "\" || \""), "\"")
    end
end
set = with_logger(() -> O._rounding_instances(T), NullLogger())
for r in set
    report(r.label, r.element, max(r.turns, 1))
end
println("# lines built here: a FODO-like line, its quadrupoles misaligned")
q(k, p) = QuadrupoleSpec(L=0.5, k1=k, nst=2, x_pitch=p, y_offset=2.0e-5)
for p in (1.0e-5, 1.0e-4, 1.0e-3)
    line = map(P, (q(0.36, p), DriftSpec(L=1.0), q(-0.36, -p), DriftSpec(L=1.0)))
    report("FODO, quadrupoles pitched $(p), offset 20 um", line, 3)
end

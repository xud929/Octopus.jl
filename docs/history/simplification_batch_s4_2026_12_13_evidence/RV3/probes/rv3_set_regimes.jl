# rv3_set_regimes.jl (reviewer RV3, 2026-12-13): which rows of the instance set (`_rounding_instances(T)`, the tree's)
# sit in a regime a unit's change moves: (1) a curved lattice magnet with kicks (N > 0 or NC > 0) turning 1.56 rad or
# more per body step (unit D's narrowing of the quarter turn to bodies without kicks); (2) a misaligned element whose
# frame is pitched (`_frame_pitch_sine` > 0), its pitch sine (unit D's CPU-against-CUDA bound on the pitched frame);
# (3) a translated element (unit D's scaled bound); (4) a magnet whose row is read at fewer than 3 turns (RV2-10's
# gate); (5) a faced curved body in a rolled frame (the removed face cause). Per row: its label, turns, the declaration
# the reader reads at the row's turns in T (the tree's `_declared_class(op, turns)` where it has the two-argument form).
# Usage: julia --project=. rv3_set_regimes.jl <Float64|Float32>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
set = with_logger(() -> O._rounding_instances(T), NullLogger())
println("# ", T, ", tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end), ": ", length(set), " rows")
two_arg = hasmethod(O._declared_class, Tuple{Any,Integer}) && length(methods(O._declared_class)) > 2
decl(op, t) = two_arg ? O._declared_class(op, t) : O._declared_class(op)
unwrap(op) = (x = op; while x isa Union{O.MisalignedElement,O.RefTilted,O.TurnModulated}; x = getfield(x, :inner); end; x)
for r in set
    ops = O._rounding_compiled_ops(r.element)
    tags = String[]
    for op in ops
        m = unwrap(op)
        if m isa O.LatticeMagnet
            N = typeof(m).parameters[3]; NC = typeof(m).parameters[7]
            curved = !iszero(m.h) || !iszero(m.b0)
            turn = curved ? abs(Float64(real(m.h))) * Float64(O._max_body_step(m)) : 0.0
            curved && (N > 0 || NC > 0) && turn >= 1.56 && push!(tags, @sprintf("kicked body %.4g rad/step", turn))
            if op isa O.MisalignedElement && curved
                roll = !iszero(op.qin[2]) || !iszero(op.qin[4]) || !iszero(op.qout[2]) || !iszero(op.qout[4])
                (roll && (!iszero(m.e1) || !iszero(m.e2))) && push!(tags, "faced curved body in a rolled frame")
            end
        end
        if op isa O.MisalignedElement
            p = Float64(O._frame_pitch_sine(op)); p > 0 && push!(tags, @sprintf("pitch sine %.3g", p))
            off = maximum(abs(Float64(real(v))) for v in (op.oin[1], op.oin[2], op.oout[1], op.oout[2]))
            off > 1.0e-4 && push!(tags, @sprintf("offset %.3g", off))
        end
    end
    r.turns < 3 && push!(tags, "turns $(r.turns)")
    isempty(tags) && continue
    d = O._declared_for(length(ops) == 1 ? decl(only(ops), max(r.turns, 1)) : nothing, T)
    @printf("%-100s %d turns [%s] declared: %s\n", first(r.label, 100), r.turns, join(tags, "; "),
            d === nothing ? (length(ops) == 1 ? "none" : "a line ($(length(ops)) ops)") : join((c.regime for c in O._declared_causes(d)), " || "))
end

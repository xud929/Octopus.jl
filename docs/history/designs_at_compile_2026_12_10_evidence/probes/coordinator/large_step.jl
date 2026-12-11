# Plan step 9d, the coordinator: the order-4 drift-kick body's large-step regime on the current tree:
# the design term q, the on-axis particle after 1 and 3 passes, and whether nst' = ceil(nst cbrt(q/0.25)) keeps it.
using Octopus
const O = Octopus
mk(; angle, k1 = 0.0, nst, order = 4, model = :drift_kick) =
    SBendSpec(L = 1.0, angle = angle, k1 = k1, nst = nst, integrator_order = order, bend_model = model, bend_fringe = false)
function passes(op, n)
    v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
    for _ in 1:n; v = op(v...); end
    return v
end
nstp(q, nst) = (n = ceil(Int, nst * cbrt(q / 0.25)); n)
for (angle, k1, nst) in ((0.8, 0.0, 1), (0.9, 0.0, 1), (1.0, 0.0, 1), (0.6, 0.0, 1), (0.6, 0.3, 1), (1.2, 0.3, 2),
                         (1.2, 1.0, 2), (0.5, 0.3, 1), (0.3, 1.0, 1))
    op = compile_runtime(mk(; angle, k1, nst))
    q = O._dk_design_term(op)
    ex = compile_runtime(mk(; angle, k1, nst, model = :exact))
    n2 = nstp(q, nst); op2 = compile_runtime(mk(; angle, k1, nst = n2))
    println("angle $angle k1 $k1 nst $nst BEND $(typeof(op).parameters[9]) q $(round(q; sigdigits = 3)) ",
            "dk 1/3 passes px ", round.((passes(op, 1)[2], passes(op, 3)[2]); sigdigits = 3),
            " exact ", round.((passes(ex, 1)[2], passes(ex, 3)[2]); sigdigits = 3),
            " | nst' $n2 q' $(round(O._dk_design_term(op2); sigdigits = 3)) dk px ", round.((passes(op2, 1)[2], passes(op2, 3)[2]); sigdigits = 3))
end

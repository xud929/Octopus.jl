# R2 addendum probe: the design memo (fix unit FX2, `_DESIGN_MEMO`) is keyed on (T, the formation, the argument values),
# not on the formation's METHOD: a formation redefined in the session (an `@eval` variant, the project's A/B technique,
# docs/experiences.md:286; a Revise edit) keeps returning the old definition's designs for every value seen before,
# while new values form with the new definition. Compile a bend, redefine `_form_curv_sin(::_ExactForms, ...)` to a
# visibly different (wrong by 1e-6 relative) form, compile the same bend and a new one, compare with fresh formations.
using Octopus
const O = Octopus
spec(a) = SBendSpec(L=1.0, angle=a, nst=3, integrator_order=4, bend_model=:drift_kick)
d_before = compile_runtime(spec(0.2)).design
fresh(a) = (op = compile_runtime(spec(a)); O._formed_design_wide(Float64, O._DKDesignForm{0,4}(), (op.h, op.kn, op.ks, op.L / op.nst)))
@eval O function _form_curv_sin(::_ExactForms, h, L)
    u = h * L
    return (sin(u) / h) * (1 + big(1.0e-6))       # a deliberately different formation
end
d_same = compile_runtime(spec(0.2)).design          # the same value: a memo hit, the OLD definition's design
d_new = compile_runtime(spec(0.2000001)).design     # a new value: formed with the NEW definition
f_same = fresh(0.2)                                  # what the formation returns now for the same value
println("same value after the redefinition: memo returns the pre-redefinition design ", d_same === d_before,
        "; equals what the formation forms now ", d_same === f_same, "; P_end memo ", d_same[2], " formation now ", f_same[2])
println("new value: formed with the new definition (P_end relative change vs the old definition's neighbour) ",
        (d_new[2] - d_before[2]) / d_before[2])
println("memo stats ", O._design_memo_stats())
O._design_memo_reset!()
println("after _design_memo_reset!(): same value forms anew ", compile_runtime(spec(0.2)).design === f_same)

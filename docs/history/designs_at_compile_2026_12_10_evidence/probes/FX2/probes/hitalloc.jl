# FX2 probe: the time and allocation of one compile of a bend whose design the memo holds (a hit), against a quad
using Octopus, Printf
const O = Octopus
ang = 2pi / 32
B = SBendSpec(L=2.0, angle=ang, k1=-0.05, k2=0.3, nst=4, integrator_order=4, e1=ang / 2, e2=ang / 2, fint1=0.5,
              fint2=0.5, hgap1=0.02, hgap2=0.02)
Q = QuadrupoleSpec(L=0.5, k1=0.9, nst=4, integrator_order=4)
for s in (B, Q)
    compile_runtime(s); compile_runtime(s)
    a = minimum(@allocated(compile_runtime(s)) for _ in 1:5)
    t = minimum(@elapsed(compile_runtime(s)) for _ in 1:50)
    @printf("%s compile %.1f us, %d bytes\n", typeof(s).parameters[1], t * 1e6, a)
end
if isdefined(O, :_DESIGN_MEMO)
    op = compile_runtime(B)
    hs = op.L / op.nst
    args = (op.h, op.b0, O._FR_D1 * hs)
    O._formed_design(Float64, O._bend_step_design, args)
    @printf("hit alone: %d bytes, %.2f us\n", minimum(@allocated(O._formed_design(Float64, O._bend_step_design, args)) for _ in 1:5),
            minimum(@elapsed(O._formed_design(Float64, O._bend_step_design, args)) for _ in 1:50) * 1e6)
end

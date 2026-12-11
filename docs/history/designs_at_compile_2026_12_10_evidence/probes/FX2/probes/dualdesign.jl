# FX2 probe: a dual element's stored design on this tree against the 256-bit dual formation (2f4c92c's route,
# `_formed_design_wide`), design number by design number: the value bitwise the Float64 element's, the partials'
# largest difference in units of the design's largest partial (first derivatives; for a nested dual, the inner and
# the outer partials and the second-order part), every bend route.
using Octopus, ForwardDiff, Printf
const O = Octopus
const FD = ForwardDiff
flat(x::Union{Tuple,NamedTuple}) = reduce(vcat, map(flat, Tuple(x)); init=Any[])
flat(x) = Any[x]
specs = (("exact o2 k1, angle", p -> SBendSpec(L=1.0, angle=p, k1=0.3, nst=3), 0.1),
         ("exact o4 k1, angle", p -> SBendSpec(L=1.0, angle=p, k1=0.3, nst=3, integrator_order=4), 0.1),
         ("exact single step, b0", p -> SBendSpec(L=0.5, h=0.3, b0=p, bend_fringe=false), 0.1),
         ("exact b0 = 2h band, b0", p -> SBendSpec(L=2.0, h=0.3, b0=p, bend_fringe=false), 0.6),
         ("exact straight frame, b0", p -> SBendSpec(L=1.0, h=0.0, b0=p, k1=0.2, nst=2, integrator_order=4), 0.1),
         ("exact o4, h with b0 = h", p -> SBendSpec(L=1.1, h=p, b0=p, k1=0.3, nst=4, integrator_order=4), 0.18),
         ("dk o2, angle", p -> SBendSpec(L=1.0, angle=p, nst=4, bend_model=:drift_kick), 0.1),
         ("dk o4, angle", p -> SBendSpec(L=1.0, angle=p, nst=3, integrator_order=4, bend_model=:drift_kick), 0.1),
         ("dk o4 potential, k2", p -> SBendSpec(L=1.0, angle=0.1, k1=0.3, k2=p, nst=3, integrator_order=4, bend_model=:drift_kick), 2.0),
         ("dk o4 potential, angle", p -> SBendSpec(L=2.0, angle=p, k1=-0.05, k2=0.3, nst=4, integrator_order=4, bend_model=:drift_kick), 2pi / 32),
         ("curved multipole K0", p -> MultipoleSpec(L=0.5, h=0.05, kn=(p, 0.3), nst=4), 0.04))
@printf("%-28s %6s %12s %14s %14s\n", "case", "value", "d1 diff/sc", "nested inner", "nested 2nd")
for (label, f, p0) in specs
    ref = compile_runtime(f(p0)).design
    op1 = compile_runtime(f(FD.Dual(p0, 1.0)))
    D1 = typeof(op1).parameters[2]
    T1 = flat(op1.design)
    vals_ok = all(map((d, v) -> FD.value(d) === v, T1, flat(ref)))
    # the 256-bit dual formation of the same element (2f4c92c's route)
    wide1 = flat(O._lattice_magnet(f(FD.Dual(p0, 1.0)), Symplectic6DMap(), D1).design)   # this tree's (cheap)
    P = typeof(op1).parameters
    args = P[9] === true ? nothing : nothing
    # rebuild the wide design directly through the formation with the element's stored parameters
    wide = if P[9] === true
        hstep = op1.L / op1.nst
        lens = length(op1.design) == 1 && P[3] == 0 && P[7] == 0 ? (op1.L,) :
               P[4] == 2 ? (hstep / 2,) : (D1(O._FR_D1) * hstep, D1(O._FR_D2) * hstep)
        map(d -> O._formed_design_wide(D1, O._bend_step_design, (op1.h, op1.b0, d)), lens)
    else
        M = O._dk_potential_order(op1.psi)
        O._formed_design_wide(D1, O._DKDesignForm{M,P[4]}(), (op1.h, op1.kn, op1.ks, op1.L / op1.nst))
    end
    W = flat(wide)
    sc = maximum(d -> abs(FD.partials(d)[1]), W)
    d1 = maximum(i -> abs(FD.partials(T1[i])[1] - FD.partials(W[i])[1]), eachindex(W)) / sc
    # nested
    op2 = compile_runtime(f(FD.Dual(FD.Dual(p0, 1.0), 1.0)))
    D2 = typeof(op2).parameters[2]
    T2 = flat(op2.design)
    vals_ok &= all(map((d, v) -> FD.value(FD.value(d)) === v, T2, flat(ref)))
    wide2 = if P[9] === true
        hstep = op2.L / op2.nst
        lens = length(op2.design) == 1 && P[3] == 0 && P[7] == 0 ? (op2.L,) :
               P[4] == 2 ? (hstep / 2,) : (D2(O._FR_D1) * hstep, D2(O._FR_D2) * hstep)
        map(d -> O._formed_design_wide(D2, O._bend_step_design, (op2.h, op2.b0, d)), lens)
    else
        M = O._dk_potential_order(op2.psi)
        O._formed_design_wide(D2, O._DKDesignForm{M,P[4]}(), (op2.h, op2.kn, op2.ks, op2.L / op2.nst))
    end
    W2 = flat(wide2)
    inner(d) = FD.partials(FD.value(d))[1]
    second(d) = FD.partials(FD.partials(d)[1])[1]
    sc2 = maximum(d -> abs(second(d)), W2)
    din = maximum(i -> abs(inner(T2[i]) - inner(W2[i])), eachindex(W2)) / sc
    d2 = maximum(i -> abs(second(T2[i]) - second(W2[i])), eachindex(W2)) / max(sc2, 1e-300)
    @printf("%-28s %6s %12.3e %14.3e %14.3e\n", label, vals_ok, d1, din, d2)
end

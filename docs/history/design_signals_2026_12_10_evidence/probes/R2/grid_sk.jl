# R2: order-4 drift-kick instances INSIDE the FXR guard (class measured, bound 32768) that FXR's grid did not
# cover: a skew gradient (the guard's g reads only the normal one), strong sextupoles. 3 turns, 400 particles,
# Float64 CPU from the 256-bit result; alive counts; worst coordinate.
include(joinpath(@__DIR__, "far.jl"))
dk(; L=1.0, angle=0.1, nst=3, order=4, kw...) = SBendSpec(; L=L, angle=angle, nst=nst, integrator_order=order, bend_model=:drift_kick, bend_fringe=false, kw...)
T = get(ENV, "R2_T", "Float64") == "Float32" ? Float32 : Float64
fams = get(ENV, "R2_FAM", "skew,sext")
for fam in split(fams, ","), a in (0.1, 0.3, 0.6, 1.2), nst in (1, 2, 3, 6), s in (fam == "skew" ? (1.0, 3.0, 10.0, 30.0) : (3.0, 10.0, 30.0, 100.0))
    kw = fam == "skew" ? (angle=a, nst=nst, k1s=s) : (angle=a, nst=nst, k2=s)
    sp = dk(; kw...)
    op = compile_runtime(O._cross_backend_in_precision(sp, T))
    typeof(op).parameters[end] === :drift_kick || continue
    c = O._cross_backend_rounding(op)
    c.measured || continue
    d, _, alive, aliveB = far(sp, T; turns=3)
    k = argmax(replace(d, NaN => -1.0))
    println(rpad(string(fam, " a ", a, " nst ", nst, " s ", s), 30), " ", T, " q ", round(O._dk_design_term(op); sigdigits=3),
            " alive ", alive, "/", aliveB, " worst ", NAMES[k], " ", round(d[k]; sigdigits=4), " bound ", c.ulp_bound)
end

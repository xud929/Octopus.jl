# FX1: candidate table rows, their classes and departures in both precisions (host), and the departure's
# shape along a defocusing family (order 2, K0 = h, angle 0.3, nst 4)
include("lib.jl")
for T in (Float64, Float32)
    dep(k1) = O._dk_design_departure(compile(SBendSpec(L=1.0, angle=0.3, k1=k1, nst=4, bend_model=:drift_kick), T), 3)
    println(T, " departure along k1: ", [(k, round(dep(k); sigdigits=3)) for k in (-0.5, -1.0, -2.0, -3.0, -4.0, -5.0, -6.0, -8.0)])
end

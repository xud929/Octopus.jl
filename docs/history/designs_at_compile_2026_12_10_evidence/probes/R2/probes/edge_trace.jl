# R2 probe: the stack of the compile failure at the existence edge (Float64, order 4, nst 3, angle 2.3385353737873706).
using Octopus
const O = Octopus
spec = SBendSpec(L=1.0, angle=2.3385353737873706, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)
h = 2.3385353737873706
println("route-check (Float64, kernel forms) exists: ", O._dk_design_exists(h, (h,), (0.0,), (), 1.0, 3, 4))
des = setprecision(BigFloat, 256) do
    O._dk_design(O._ExactForms(), big(h), (big(h),), (big(0.0),), (), big(1.0 / 3), Val(0), Val(4))
end
println("256-bit full-kick design: ", des === nothing ? "nothing (the design particle dies)" : "exists")
d64 = O._dk_design(O._KernelForms(), h, (h,), (0.0,), (), 1.0 / 3, Val(0), Val(4))
println("Float64 design P after each kick: ", d64 === nothing ? nothing : [s[1] for s in d64[1]])
try
    compile_runtime(spec)
catch e
    bt = catch_backtrace()
    println(sprint(showerror, e)[1:120])
    for fr in stacktrace(bt)[1:8]
        println("   ", fr)
    end
end

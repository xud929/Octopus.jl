# The energy-recovery line in detail, patch as delivered. Injector 5 MV on crest with a fixed phase, two stations +500 MV
# and two stations -500 MV at the same phase phi + 2 pi f t, a dump cavity by voltage with e0 plain. Every particle is
# undone by the second pass, so the loss is not limited to z = 0.
include(joinpath(@__DIR__, "m1_lines.jl"))
p1(x) = Float64(FD.partials(x)[1]); p2(x) = Float64(FD.partials(FD.partials(x)[1])[1])
t2 = D(D(0.0, 1.0), D(1.0, 0.0)); live(x) = TurnValue([x]; name="e0", nominal=x)
function first_order(t, r, phi, follow; w=2pi*FS)      # build2 with a drift instead of the curvature
    TT = typeof(t); e = 1e7 + zero(t); s = Any[]
    add(v, p) = (push!(s, ThinAcceleratingCavitySpec(FS; voltage=v, e0=e, mc2=ME, phase=p, numeric_type=TT)); e = e + v*cos(p))
    add(5e6*(1 + r*t), 0.0); for v in (5e8, 5e8, -5e8, -5e8); add(v, phi + w*t); end
    push!(s, ThinRFCavitySpec(FS; voltage=5e6, e0=follow ? e : O._primal(e), mc2=ME, phase=0.2, numeric_type=TT)); Tuple(s)
end
swaplast(l) = (l[1:end-1]..., ThinRFCavitySpec(FS; voltage=5e6, e0=live(O._primal(O.param(l[end], :e0))), mc2=ME, phase=0.2, numeric_type=numeric_type(l[end])))
err(a, n) = @sprintf("%8.3g %%", 100abs(a/n - 1))
println("second order, injector V (1 + (t/tau)^2/2), phi = 0.35")
for tau in (5e-5, 1e-4, 3e-4, 1e-3), z in (0.0, 1e-3)
    u = (1e-4, 1e-6, -1e-4, -3e-6, z, 1e-3)
    pl, fo, li = go(build2(:erl, Float64, t2, tau, 0.35, 2, false); u), go(build2(:erl, Float64, t2, tau, 0.35, 2, true); u), go(swaplast(build2(:erl, Float64, t2, tau, 0.35, 2, false)); u)
    num(s) = last(go(build2(:erl, Float64, s, tau, 0.35, 2, true; w=0.0); u))[6]; h = tau/16; n = (num(h) - 2num(0.0) + num(-h))/h^2
    println("  tau=$tau z=$z: plain $(short(pl[1])) error ", err(p2(pl[2][6]), n), " | live plain $(short(li[1])) | followed error ", err(p2(fo[2][6]), n), " | numeric pz''=$n")
end
println("first order, injector V (1 + r t), phi = 0.35 and 0.05")
t = D(0.0, 1.0)
for (phi, r) in ((0.35, 1e-2), (0.35, 2.5e-3), (0.35, 1e-3), (0.05, 4e-4)), z in (0.0, 1e-3)
    u = (1e-4, 1e-6, -1e-4, -3e-6, z, 1e-3)
    pl, fo = go(first_order(t, r, phi, false); u), go(first_order(t, r, phi, true); u)
    num(s) = last(go(first_order(s, r, phi, true; w=0.0); u))[6]; h = 1e-3/r; n = (num(h) - num(-h))/2h
    println("  phi=$phi r=$r z=$z: plain $(short(pl[1])) error ", err(p1(pl[2][6]), n), " | followed error ", err(p1(fo[2][6]), n), " | numeric pz'=$n")
end

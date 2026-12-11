# R2 probe: parameter derivatives through unit O4's full-kick design (formed in Dual{BigFloat} / Complex{BigFloat},
# the curved potential re-formed in that type): first derivatives in k1, k2, ks, h, L, K0 against a central difference
# and a complex step; a nested-dual second derivative against a central difference of the first; derivatives AT a
# content tie (k1 = 0, ks[1] = 0 on a pure dipole: the primal has no potential, the perturbation does); the route each
# perturbation takes; Float32 near underflow.
using Octopus, ForwardDiff
const O = Octopus
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
route(el) = typeof(el).parameters[9]
partial(v) = v isa ForwardDiff.Dual ? ForwardDiff.partials(v)[1] : zero(v)
dk(; kw...) = SBendSpec(; integrator_order=4, bend_model=:drift_kick, bend_fringe=false, kw...)
cases = Any[
  ("dk o4 d/dk1 at 1.0", p -> dk(L=1.0, angle=0.3, k1=p, nst=3), 1.0),
  ("dk o4 d/dk2 at 5 (curved potential)", p -> dk(L=1.0, angle=0.3, k1=0.5, k2=p, nst=3), 5.0),
  ("dk o4 d/dk1 at 0 (pure dipole primal)", p -> dk(L=1.0, angle=0.3, k1=p, nst=3), 0.0),
  ("dk o4 d/dks1 at 0 (pure dipole primal)", p -> MultipoleSpec(L=1.0, h=0.3, kn=(0.3,), ks=(p,), nst=3, integrator_order=4), 0.0),
  ("dk o4 d/dks2 at 0.2", p -> MultipoleSpec(L=1.0, h=0.3, kn=(0.3, 0.4), ks=(0.0, p), nst=3, integrator_order=4), 0.2),
  ("dk o4 d/dK0 (kn[1]) at 0.25, h 0.3", p -> MultipoleSpec(L=1.0, h=0.3, kn=(p, 0.4), nst=3, integrator_order=4), 0.25),
  ("dk o4 d/dK0 at the window tie h/2", p -> MultipoleSpec(L=1.0, h=0.4, kn=(p, 0.4), nst=3, integrator_order=4), 0.2),
  ("dk o2 d/dL at -0.8", p -> MultipoleSpec(L=p, h=0.3, kn=(0.3, 0.7), nst=2), -0.8),
  ("dk o4 d/dh at 0.3 (K0 fixed)", p -> MultipoleSpec(L=1.0, h=p, kn=(0.3, 0.7, 3.0), nst=3, integrator_order=4), 0.3),
  ("dk o4 large step d/dangle at 1.0 nst1", p -> dk(L=1.0, angle=p, k1=0.2, nst=1), 0.6),
]
for (label, f, p0) in cases
    g(p) = compile_runtime(f(p))(u0...)
    local plus, zc
    try
        plus = g(ForwardDiff.Dual(p0, 1.0))
    catch e
        println(rpad(label, 42), " DUAL FAILS: ", first(sprint(showerror, e), 220)); continue
    end
    try
        zc = compile_runtime(f(complex(p0, 1.0e-20)))(complex.(u0)...)
    catch e
        println(rpad(label, 42), " COMPLEX STEP FAILS: ", first(sprint(showerror, e), 220)); zc = nothing
    end
    δ = 1.0e-6 * max(abs(p0), 0.1)
    lo, hi = g(p0 - δ), g(p0 + δ)
    dscale = maximum(k -> abs(partial(plus[k])), 1:5)
    fd = maximum(k -> abs((hi[k] - lo[k]) / (2δ) - partial(plus[k])), 1:5) / dscale
    cs = zc === nothing ? NaN : maximum(k -> abs(imag(zc[k]) / 1.0e-20 - partial(plus[k])), 1:5) / dscale
    val = maximum(k -> abs(ForwardDiff.value(plus[k]) - g(p0)[k]), 1:5)
    rts = (route(compile_runtime(f(p0))), route(compile_runtime(f(ForwardDiff.Dual(p0, 1.0)))),
           zc === nothing ? :none : route(compile_runtime(f(complex(p0, 1.0e-20)))))
    NC = (typeof(compile_runtime(f(p0))).parameters[7], typeof(compile_runtime(f(ForwardDiff.Dual(p0, 1.0)))).parameters[7])
    # nested: d2/dp2 against a central difference of the dual's first derivative
    d1(p) = [ForwardDiff.derivative(q -> compile_runtime(f(q))(u0...)[k], p) for k in 1:5]
    h2 = try
        [ForwardDiff.derivative(p -> ForwardDiff.derivative(q -> compile_runtime(f(q))(u0...)[k], p), p0) for k in 1:5]
    catch e
        println("   nested dual fails: ", first(sprint(showerror, e), 200)); fill(NaN, 5)
    end
    fd2 = (d1(p0 + δ) .- d1(p0 - δ)) ./ (2δ)
    s2 = maximum(abs, fd2)
    e2 = s2 == 0 ? maximum(abs, h2) : maximum(abs.(h2 .- fd2)) / s2
    println(rpad(label, 42), " routes ", rts, " NC (primal, dual) ", NC, " |fd-dual| ", round(fd; sigdigits=3), " |cs-dual| ", round(cs; sigdigits=3),
            " value-vs-f64 ", round(val; sigdigits=3), " |d2 nested - fd(d1)| ", round(e2; sigdigits=3))
end
# Float32 near underflow: a dk bend whose h and K0 are 1e-30 / 1e-40 (subnormal) in Float32: compiles? tracks as the
# plain body?
plain(op) = begin
    P = typeof(op).parameters
    O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false,Nothing}(
        (getfield(op, f) for f in fieldnames(typeof(op)) if f !== :design)..., nothing)
end
for hh in (1.0f-20, 1.0f-30, 1.0f-38, 1.0f-40, 1.0f-44)
    for (lab, s) in (("pure dipole o4", MultipoleSpec{Float32}(L=1.0f0, h=hh, kn=(hh,), nst=3, integrator_order=4)),
                     ("k1 o4", MultipoleSpec{Float32}(L=1.0f0, h=hh, kn=(hh, 0.5f0), nst=3, integrator_order=4)))
        try
            op = compile_runtime(s)
            u = Float32.(u0)
            a = op(u...); b = route(op) === :drift_kick ? plain(op)(u...) : a
            println("Float32 h ", hh, " ", lab, " route ", route(op), " design ", route(op) === :drift_kick ? op.design[2:4] : nothing,
                    " max|dk - plain| ", maximum(abs.(a .- b)), " finite ", all(isfinite, a))
        catch e
            println("Float32 h ", hh, " ", lab, " FAILS: ", first(sprint(showerror, e), 200))
        end
    end
end
println("ForwardDiff: Dual(0.0,1.0) != 0 -> ", ForwardDiff.Dual(0.0, 1.0) != 0, "; iszero(Dual(0.0,1.0)) -> ", iszero(ForwardDiff.Dual(0.0, 1.0)))

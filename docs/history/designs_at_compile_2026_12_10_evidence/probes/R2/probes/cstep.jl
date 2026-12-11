# R2 probe: `_design_wide(Complex{Float32/64}) = Complex{BigFloat}` (unit O4) changes the exact bends' design
# formation under a complex step too (unit SD's `_bend_body_design`). Across the bend's regimes: does the
# complex-step element compile, and how does its derivative compare with a ForwardDiff dual (whose design is
# formed in Dual{BigFloat}) and a central difference? Run on both trees (NEW and PREO4) for the before/after.
using Octopus, ForwardDiff
const O = Octopus
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
cases = Any[
  ("exact single step b0=h", p -> SBendSpec(L=1.0, angle=p, bend_fringe=false), 0.3),
  ("exact direct branch 2 rad", p -> SBendSpec(L=1.0, angle=p, bend_fringe=false), 2.0),
  ("exact quarter turn 1.5 rad", p -> SBendSpec(L=1.0, angle=p, bend_fringe=false), 1.5),
  ("exact b0=2h (b0)", p -> SBendSpec(L=0.5, h=0.3, b0=p, bend_fringe=false), 0.6),
  ("exact tie b0=h/2 (b0)", p -> SBendSpec(L=0.5, h=0.3, b0=p, bend_fringe=false), 0.15),
  ("exact L<0 order 4 (L)", p -> SBendSpec(L=p, h=0.1, b0=0.1, k1=0.2, nst=2, integrator_order=4), -0.5),
  ("exact order 4 k1 (h)", p -> SBendSpec(L=1.0, h=p, b0=0.1, kn=(0.0, 0.3), nst=3, integrator_order=4, bend_fringe=false), 0.1),
  ("straight frame b0 order 4 (b0)", p -> SBendSpec(L=1.0, h=0.0, b0=p, k1=0.2, nst=2, integrator_order=4), 0.1),
  ("exact weak b0 << h (b0)", p -> SBendSpec(L=0.5, h=0.3, b0=p, bend_fringe=false), 1.0e-4),
  ("dk order 4 k1 (angle)", p -> SBendSpec(L=1.0, angle=p, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick), 0.1),
  ("dk order 4 k1 (k1)", p -> SBendSpec(L=1.0, angle=0.1, k1=p, nst=3, integrator_order=4, bend_model=:drift_kick), 1.0),
  ("dk order 4 curved pot (k2)", p -> MultipoleSpec(L=1.0, h=0.1, kn=(0.1, 1.0, p), nst=3, integrator_order=4), 5.0),
  ("dk order 2 large step (angle)", p -> SBendSpec(L=1.0, angle=p, nst=1, bend_model=:drift_kick), 1.2),
  ("dk order 4 grid worst (angle)", p -> SBendSpec(L=1.0, angle=p, k1=3.0, nst=6, integrator_order=4, bend_model=:drift_kick), 1.2),
]
route(el) = typeof(el).parameters[9]
partial(v) = v isa ForwardDiff.Dual ? ForwardDiff.partials(v)[1] : zero(v)
for (label, f, p0) in cases
    g(p) = compile_runtime(f(p))(u0...)
    zc = try
        compile_runtime(f(complex(p0, 1.0e-20)))(complex.(u0)...)
    catch e
        println(rpad(label, 34), " complex step FAILS: ", sprint(showerror, e)[1:min(end, 200)]); continue
    end
    plus = g(ForwardDiff.Dual(p0, 1.0))
    δ = 1.0e-6 * max(abs(p0), 0.1)
    lo, hi = g(p0 - δ), g(p0 + δ)
    v = g(p0)
    dscale = maximum(k -> abs(partial(plus[k])), 1:5)
    cs_vs_dual = maximum(k -> abs(imag(zc[k]) / 1.0e-20 - partial(plus[k])), 1:5) / dscale
    fd_vs_dual = maximum(k -> abs((hi[k] - lo[k]) / (2δ) - partial(plus[k])), 1:5) / dscale
    # the complex step's value against the Float64 element (ulps of each coordinate)
    valdiff = maximum(k -> abs(real(zc[k]) - v[k]) / eps(max(abs(v[k]), 1e-300)), 1:5)
    t = @elapsed compile_runtime(f(complex(p0, 1.0e-20)))
    println(rpad(label, 34), " route ", route(compile_runtime(f(p0))), "/", route(compile_runtime(f(complex(p0, 1.0e-20)))),
            "  |cs - dual|/max|d| ", round(cs_vs_dual; sigdigits=3), "  |fd - dual|/max|d| ", round(fd_vs_dual; sigdigits=3),
            "  |Re cs - f64| ulps ", round(valdiff; sigdigits=3), "  cs compile ", round(t * 1e3; sigdigits=3), " ms")
end

# R2 addendum probe: a dual's design since fix unit FX2 (value from the primal's memoized design, partials from
# `_ExactForms` in the dual type for the exact bend, from a 128-bit BigFloat dual for the drift-kick body) against
# 2f4c92c's 256-bit dual formation, at the tracked level: gradient and Hessian (ForwardDiff.hessian: nested duals of
# two tags) of a weighted sum of the five coordinates in two parameters, at the regime ties, the direct branch, the
# quarter turn, b0 through 0, the drift-kick window tie and a large step. Prints the numbers to full precision; run
# on both trees and compare (`dual_hess_cmp.py`); also a central difference of the gradient as an independent check.
using Octopus, ForwardDiff, Printf
const O = Octopus
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
w = (1.0, 10.0, 1.0, 10.0, 1.0)
cases = Any[
  ("exact tie b0=h/2 (h, b0)", p -> SBendSpec(L=0.5, h=p[1], b0=p[2], bend_fringe=false), [0.3, 0.15]),
  ("exact b0=2h (h, b0)", p -> SBendSpec(L=0.5, h=p[1], b0=p[2], bend_fringe=false), [0.3, 0.6]),
  ("exact |2h-b0|=h/16 o4 (h, b0)", p -> SBendSpec(L=0.5, h=p[1], b0=p[2], k1=0.2, nst=2, integrator_order=4, bend_fringe=false), [0.32, 0.62]),
  ("exact direct branch 2 rad (angle, k1)", p -> SBendSpec(L=1.0, angle=p[1], k1=p[2], bend_fringe=false), [2.0, 0.0]),
  ("exact quarter turn (angle, L)", p -> SBendSpec(L=p[2], angle=p[1], bend_fringe=false), [1.5, 1.0]),
  ("straight frame b0 o4 (b0, k1)", p -> SBendSpec(L=1.0, h=0.0, b0=p[1], k1=p[2], nst=2, integrator_order=4), [0.1, 0.2]),
  ("b0 through 0, quadrupole (b0, k1)", p -> QuadrupoleSpec(L=0.5, k1=p[2], b0=p[1], nst=4), [0.0, 0.3]),
  ("b0 through 0, curved frame (b0, h)", p -> SBendSpec(L=1.0, h=p[2], b0=p[1], nst=4), [0.0, 0.1]),
  ("weak bend near b0=2h (h, b0)", p -> SBendSpec(L=0.3, h=p[1], b0=p[2], bend_fringe=false), [-4.7e-3, -9.4e-3]),
  ("dk o4 curved potential (angle, k1)", p -> SBendSpec(L=2.0, angle=p[1], k1=p[2], k2=0.3, nst=4, integrator_order=4, bend_model=:drift_kick), [2pi / 32, -0.05]),
  ("dk o2 (h, K0)", p -> MultipoleSpec(L=1.0, h=p[1], kn=(p[2], 0.7), nst=2), [0.3, 0.3]),
  ("dk window tie K0=h/2 o4 (K0, k1)", p -> MultipoleSpec(L=1.0, h=0.4, kn=(p[1], p[2]), nst=3, integrator_order=4), [0.2, 0.4]),
  ("dk large step o2 nst1 (angle, k1)", p -> SBendSpec(L=1.0, angle=p[1], k1=p[2], nst=1, bend_model=:drift_kick), [1.2, 0.1]),
  ("dk o4 k2 ks (k2, ks2)", p -> MultipoleSpec(L=1.0, h=0.2, kn=(0.2, 0.5, p[1]), ks=(0.0, p[2], 0.0), nst=3, integrator_order=4), [3.0, 0.05]),
]
f(spec, p) = (r = compile_runtime(spec(p))(u0...); sum(w[k] * r[k] for k in 1:5))
for (label, spec, p0) in cases
    g = ForwardDiff.gradient(p -> f(spec, p), p0)
    H = ForwardDiff.hessian(p -> f(spec, p), p0)
    # an independent check: central difference of the gradient (step 1e-5 of the scale)
    δ = 1.0e-5 * max.(abs.(p0), 0.1)
    Hfd = hcat([(ForwardDiff.gradient(p -> f(spec, p), p0 .+ δ[j] .* (1:2 .== j)) .- ForwardDiff.gradient(p -> f(spec, p), p0 .- δ[j] .* (1:2 .== j))) ./ (2δ[j]) for j in 1:2]...)
    efd = maximum(abs.(H .- Hfd)) / max(maximum(abs.(H)), 1e-300)
    @printf("%s | g %s | H %s | |H - fd(g)|/max|H| %.3g\n", label, join([@sprintf("%.17g", x) for x in g], ","),
            join([@sprintf("%.17g", x) for x in vec(H)], ","), efd)
end

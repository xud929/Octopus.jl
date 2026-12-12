# rv2_fr_bends.jl (reviewer RV2, 2026-12-12): rv2_fr_steps.jl's question on single order-4 bends, where a step-sum
# defect turns the frame and shows at the design's scale. Float32 (and Float64), the rounding reader's CPU arm
# (`_rounding_read`, 400 particles, 3 turns, the element-boundary scale), the worst coordinate per turn, for the exact
# bend and the drift-kick body at order 4 with a quadrupole gradient, at step lengths whose products with the
# coefficients are exact (L 1, nst 4: hstep 0.25) and are not (L 1, nst 3; L 1.3, nst 3), under two kernels: the tree,
# and the applied steps formed consistently (d2 = hstep / 2 - d1, k2 = hstep - 2 k1) in the generic order-4 branch, the
# drift-kick body's order-4 branch and the exact bend's step designs (`_bend_body_design`), `@eval` in this process only.
# Usage: julia --project=. --threads=4 rv2_fr_bends.jl
using Octopus, Printf, Logging
const O = Octopus
cases = [("exact bend k1 1, L 1, nst 4", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=4, integrator_order=4)),
         ("exact bend k1 1, L 1, nst 3", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4)),
         ("exact bend k1 1, L 1.3, nst 3", SBendSpec(L=1.3, angle=0.13, k1=1.0, nst=3, integrator_order=4)),
         ("dk body k1 1, L 1, nst 4", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=4, integrator_order=4, bend_model=:drift_kick)),
         ("dk body k1 1, L 1, nst 3", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
         ("dk body k1 1, L 1.3, nst 3", SBendSpec(L=1.3, angle=0.13, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
         ("quadrupole k1 1, L 1.3, nst 3", QuadrupoleSpec(L=1.3, k1=1.0, nst=3, integrator_order=4))]
function readall(tag)
    for T in (Float32, Float64), (label, s) in cases
        el = O._cross_backend_in_precision(s, T)
        r = with_logger(NullLogger()) do
            O._rounding_read(label, el, T; turns=3, arms=:cpu)
        end
        out = String[]
        for t in 1:3
            rows = [x for x in r.rows if x.t == t]
            j = argmax([x.d_cpu for x in rows])
            push!(out, @sprintf("t%d %7.2f (%s)", t, rows[j].d_cpu, rows[j].c))
        end
        @printf("  %-26s %-8s %-34s verified %-5s | %s ulps of scale\n", tag, string(T), label, r.verified, join(out, "  "))
        flush(stdout)
    end
end
readall("tree")
src = read(joinpath(pkgdir(O), "src", "elements", "lattice_magnets.jl"), String)
function patch(head, old, new)
    i = first(findfirst(head, src)); j = last(findnext("\nend\n", src, i))
    body = src[i:j]
    occursin(old, body) || error("not found in $(head): $(old)")
    Core.eval(O, Meta.parse(replace(body, old => new)))
end
step_old = "d1 = c1 * hstep; d2 = c2 * hstep\n            k1 = c3 * hstep; k2 = c4 * hstep"
step_new = "d1 = c1 * hstep; d2 = hstep / 2 - d1\n            k1 = c3 * hstep; k2 = hstep - 2 * k1"
patch("@inline function track_particle(::Symplectic6DMap, elem::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C},", step_old, step_new)
let i = first(findfirst("c1, c2, c3, c4 = _forest_ruth_coefficients(T)\n            d1 = c1 * hstep; d2 = c2 * hstep", src))
    # the drift-kick body's order-4 branch: the enclosing method starts at the last "@inline function track_particle" before it
    starts = [r.start for r in findall("@inline function track_particle(", src) if r.start < i]
    head = src[last(starts):last(starts) + 60]
    patch(head, step_old, step_new)
end
patch("function _bend_body_design(::Type{T}, h, b0, L, nst::Int, order::Int, single::Bool) where {T}",
      "(_forest_ruth_coefficients(T)[1] * hstep, _forest_ruth_coefficients(T)[2] * hstep)",
      "(_forest_ruth_coefficients(T)[1] * hstep, hstep / 2 - _forest_ruth_coefficients(T)[1] * hstep)")
O._design_memo_reset!()
Base.invokelatest(readall, "applied steps consistent")

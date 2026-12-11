# Author N, the simplification note (2026-12-11), section 6, item (3) of the todo row "The `:exact` curved body's class
# off the curvature ...": the instances that held their class of 128 without its four-fold margin (fix unit FX1's
# drift-kick dipole-alone branch, 35 / 60 at order 4 and 22 / 51 at order 2 CPU against CUDA, the tiny-turn Float32 ones
# highest: 46 at angle 0.01, nst 8, order 2; 60 at angle 0.01, nst 6, order 4; the `:exact` sector bend 41 in Float32 at
# angle 1.0). Does the generic rule hold there? CPU only (no GPU here): envT (8 members, each input moved one ulp,
# tracked in the precision against the unperturbed CPU run) at the gate's 2000 particles and 3 turns, in ulps of each
# coordinate's scale, beside the CPU-CUDA readings the records give; and the CPU arm's distance from a 256-bit run, with
# envX (the members in 256 bits) where that distance exceeds C_A = 64.
# Tree 634d7d3. Run from the repository root:
#   result/simplification_note_2026_12_11/bin/jl-N --project=. --threads=8 /tmp/claude-octopus-sn/N/probes/margins.jl \
#       > /tmp/claude-octopus-sn/N/probes/margins.out 2>&1
using Octopus, Printf, Random, Logging
const O = Octopus
setprecision(BigFloat, 256)
quiet(f) = with_logger(f, NullLogger())
coords = O._COORDINATE_NAMES
cpu = CPUThreadsExecutionPolicy()
tracked(el, rep, t) = (r = O.Phase6DRep((copy(a) for a in coordinate_arrays(rep))...); O._cross_backend_track!(r, el, cpu, t); r)
widen(rep, W) = O.Phase6DRep((W.(a) for a in coordinate_arrays(rep))...)
perturbed(rep, m) = (rng = Random.Xoshiro(0x0074726961676500 + UInt64(m));
    O.Phase6DRep((map(v -> rand(rng, Bool) ? nextfloat(v) : prevfloat(v), a) for a in coordinate_arrays(rep))...))
function dist(arm, ref, ::Type{T}; scale_from=ref) where {T}
    out = Float64[]
    for k in 1:6
        a, r, s = coordinate_arrays(arm)[k], coordinate_arrays(ref)[k], coordinate_arrays(scale_from)[k]
        d = 0.0; sc = 0.0
        for i in eachindex(a)
            (isfinite(a[i]) && isfinite(r[i])) || continue
            d = max(d, Float64(abs(big(a[i]) - big(r[i])))); isfinite(s[i]) && (sc = max(sc, abs(Float64(s[i]))))
        end
        push!(out, sc == 0 ? (d == 0 ? 0.0 : Inf) : d / Float64(eps(T(sc))))
    end
    out
end
fmt(v) = join((@sprintf("%s %.3g", coords[i], v[i]) for i in 1:6), " ")
cases = (("dk pure dipole o2 angle 0.01 nst 8 (FX1: 46 in Float32)", SBendSpec(L=1.0, angle=0.01, nst=8, bend_model=:drift_kick)),
         ("dk pure dipole o4 angle 0.01 nst 6 (FX1: 60 in Float32)", SBendSpec(L=1.0, angle=0.01, nst=6, integrator_order=4, bend_model=:drift_kick)),
         ("dk pure dipole o2 angle 0.01 nst 8, K0 0.999 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 0.999,), nst=8)),
         ("dk pure dipole o4 angle 0.01 nst 6, K0 1.001 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 1.001,), nst=6, integrator_order=4)),
         ("exact sector bend angle 1.0 (41 in Float32)", SBendSpec(L=1.0, angle=1.0)),
         ("exact sector bend angle 1.0 nst 3 order 4", SBendSpec(L=1.0, angle=1.0, nst=3, integrator_order=4)))
for T in (Float64, Float32), (label, spec) in cases
    el = O._cross_backend_in_precision(spec, T)
    base = O._contract_default_initial_rep(2000, T)
    c1 = quiet(() -> tracked(el, base, 3))
    ref = quiet(() -> tracked(O._cross_backend_in_precision(el, BigFloat), widen(base, BigFloat), 3))
    envT = maximum(reduce(hcat, [dist(quiet(() -> tracked(el, perturbed(base, m), 3)), c1, T; scale_from=ref) for m in 1:8]); dims=2)[:]
    d = dist(c1, ref, T)
    # envX (the members tracked in 256 bits) only where the CPU arm is more than C_A = 64 ulps of scale from exact
    envX = maximum(d) > 64 ? maximum(reduce(hcat, [dist(quiet(() -> tracked(O._cross_backend_in_precision(el, BigFloat),
                                                                             widen(perturbed(base, m), BigFloat), 3)), ref, T)
                                                   for m in 1:8]); dims=2)[:] : nothing
    println(@sprintf("%-58s %-7s | CPU from exact: %s | envT: %s | 32 max(envT,1): %s | envX: %s", label, T, fmt(d), fmt(envT),
                     join((@sprintf("%s %.0f", coords[i], 32 * max(envT[i], 1)) for i in 1:6), " "),
                     envX === nothing ? "not needed (CPU within 64)" : fmt(envX)))
end

# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_nudge_linearity.jl (reviewer RV, 2026-12-12): the
# direction of lead RV-2 tried. A response test of the 256-bit reference: nudge one input coordinate alone, on 16
# particles, by a relative 2^-180 and by 2^-40, and compare each output coordinate's response with the other's scaled
# by 2^140 (a 256-bit path is linear at both steps to about 2^-40 relative; a term narrowed to Float64 does not answer
# 2^-180 and answers 2^-40 in Float64 steps). Printed per instance: the largest |log2(ratio / 2^140)| over the input and
# output coordinates where both responses are nonzero, and the count of pairs where the small step answered 0 while
# the large one did not. Run on references of the tree (no false alarm wanted) and then on the elliptic beam with the
# BigFloat w(z) narrowed through the Float64 function (`@eval`, as in rv_nudge.jl; the alarm wanted).
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
function linearity(label, el, ::Type{T}; turns=1) where {T}
    base = O._contract_default_initial_rep(16, T)
    cpu = O._contract_policy(CPUThreadsBackend)
    O._with_exact_reference(T) do
        setprecision(BigFloat, 256) do
            bel = O._cross_backend_exact_reference(el, T)
            b16 = O._rounding_widen(base, BigFloat)
            tr(rep) = (r = O._rounding_host(rep); O._cross_backend_track!(r, bel, cpu, turns); r)
            r0 = tr(b16)
            worst = 0.0; silent = 0; pairs = 0
            for k in 1:6
                resp = map((-180, -40)) do e
                    arrays = [copy(a) for a in coordinate_arrays(b16)]
                    arrays[k] = map(v -> v * (1 + big(2.0)^e), arrays[k])
                    r1 = tr(O.Phase6DRep(arrays...))
                    [[coordinate_arrays(r1)[j][i] - coordinate_arrays(r0)[j][i] for i in 1:16] for j in 1:6]
                end
                for j in 1:6, i in 1:16
                    a, b = resp[1][j][i], resp[2][j][i]
                    (isfinite(a) && isfinite(b)) || continue
                    if iszero(a) && !iszero(b) && abs(b) > abs(coordinate_arrays(r0)[j][i]) * big(2.0)^-150
                        silent += 1
                    elseif !iszero(a) && !iszero(b)
                        pairs += 1
                        worst = max(worst, abs(Float64(log2(abs(b / a))) - 140))
                    end
                end
            end
            @printf("%-72s %s: %d response pairs, largest |log2(ratio) - 140| %.3g, %d pairs silent at 2^-180 and not at 2^-40\n",
                    label, T, pairs, worst, silent)
        end
    end
end
q = QuadrupoleSpec(L=0.3, k1=1.2, nst=4, integrator_order=4)
ell = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.5, 0.2), alpha=(0.0, 0.0),
                                                                   sigma=(60.0e-6, 20.0e-6)))
near = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
                              sigma=(100.0e-6 * sqrt((1 + 0.02) / (1 - 0.02)), 100.0e-6)))
for (label, el) in (("quadrupole L 0.3 k1 1.2 nst 4 order 4", q), ("sbend angle 0.1 nst 2, tilt 0.01", SBendSpec(L=1.0, angle=0.1, nst=2, tilt=0.01)),
                    ("solenoid class point", O._example_measurement_point(:solenoid)),
                    ("strong beam elliptic 60 x 20 um", ell), ("strong beam near round eta 0.02", near))
    for T in (Float64, Float32)
        linearity(label, O._cross_backend_in_precision(el, T), T)
    end
end
@eval O function faddeeva_w(z::Complex{BigFloat})
    return Complex{BigFloat}(faddeeva_w(Complex{Float64}(Float64(real(z)), Float64(imag(z)))))
end
Base.invokelatest(linearity, "strong beam elliptic, its BigFloat w(z) narrowed through Float64", ell, Float64)
Base.invokelatest(linearity, "strong beam near round eta 0.02, its BigFloat w(z) narrowed through Float64", near, Float64)

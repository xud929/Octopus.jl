# wide_beam_digits.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13; unit F7's finding 2, the
# todo row "A wide Float64 strong beam reads B outside every declaration"): where a Float64 kick loses its digits near
# the axis of a strong beam. The normalized Bassetti-Erskine kick `gaussian_beambeam_kick(sig1, sig2, x, y)` at
# v = (sig1^2 + sig2^2) / 2 = 1, its roundness eta, at the field point's radius R = r / sqrt(v) (log-spaced 0.003 to 3)
# and 24 angles in (0, pi/2), against the same kick in 256 bits on the same Float64 inputs (the exact Faddeeva difference
# there), per component, in eps of the component's own |K| at the point (pointwise) and of the component's largest |K|
# over the angles at that R (the scale a reader of a beam at radius R sees):
#   - as the tree evaluates it ("tree"); with the Float64 w replaced by the 256-bit w correctly rounded ("w exact",
#     an `@eval` of `faddeeva_w_approx_reim(::Float64, ::Float64)` in this process only), to separate w's share;
#   - the amplification |A w(z1)| / |K| (the difference's two terms against their difference) and the theory note's
#     section 5.1 estimate 1 / (R sqrt(eta));
#   - which branch the point takes: the near-axis radial series (rho^7 <= eps / sqrt(eta)), or the Faddeeva difference.
# Usage: run_logged.sh <log> --threads=8 wide_beam_digits.jl
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
const ETAS = (0.01, 0.05, 0.2, 0.5, 0.8)
const RS = 10.0 .^ range(log10(0.003), log10(3.0); length=31)
const ANGS = range(0.0, pi / 2; length=26)[2:end-1]
sigs(eta) = (sqrt(1 + eta), sqrt(1 - eta))
function kicks(eta)
    s1, s2 = sigs(eta)
    out = Dict{Float64,Vector{NTuple{6,Float64}}}()
    for R in RS
        rows = NTuple{6,Float64}[]
        for t in ANGS
            x, y = R * cos(t), R * sin(t)
            k = gaussian_beambeam_kick(s1, s2, x, y)
            kb = gaussian_beambeam_kick(BigFloat(s1), BigFloat(s2), BigFloat(x), BigFloat(y))
            # the difference's first term, A w(z1), at the 256-bit w
            den = sqrt(2 * (BigFloat(s1)^2 - BigFloat(s2)^2))
            A = 2 * sqrt(BigFloat(pi)) / den
            T1 = A * abs(O.faddeeva_w(Complex{BigFloat}(BigFloat(x) / den, BigFloat(y) / den)))
            push!(rows, (k[1], k[2], Float64(kb[1]), Float64(kb[2]), Float64(T1 / hypot(kb[1], kb[2])),
                         O._use_elliptic_near_axis(s1, s2, x, y, (s1^2 - s2^2) / (s1^2 + s2^2)) ? 1.0 : 0.0))
        end
        out[R] = rows
    end
    return out
end
function report(tag, res)
    for eta in ETAS
        println("$(tag): eta $(eta) (v = 1)")
        @printf("  %8s %10s %10s %10s %10s %12s %12s %8s\n", "R", "Kx point", "Ky point", "Kx scale", "Ky scale",
                "|A w1| / |K|", "1/(R s(eta))", "series")
        for R in RS
            rows = res[eta][R]
            sx = maximum(r -> abs(r[3]), rows); sy = maximum(r -> abs(r[4]), rows)
            px = maximum(r -> abs(r[1] - r[3]) / abs(r[3]), rows) / eps()
            py = maximum(r -> abs(r[2] - r[4]) / abs(r[4]), rows) / eps()
            cx = maximum(r -> abs(r[1] - r[3]), rows) / sx / eps()
            cy = maximum(r -> abs(r[2] - r[4]), rows) / sy / eps()
            amp = maximum(r -> r[5], rows)
            @printf("  %8.4f %10.2f %10.2f %10.2f %10.2f %12.2f %12.2f %8s\n", R, px, py, cx, cy, amp, 1 / (R * sqrt(eta)),
                    all(r -> r[6] == 1, rows) ? "all" : any(r -> r[6] == 1, rows) ? "some" : "none")
        end
    end
    flush(stdout)
end
tree = Dict(eta => kicks(eta) for eta in ETAS)
report("tree", tree)
@eval O @inline function faddeeva_w_approx_reim(zr::Float64, zi::Float64)
    w = setprecision(BigFloat, 256) do
        faddeeva_w(Complex{BigFloat}(BigFloat(zr), BigFloat(zi)))
    end
    return Float64(real(w)), Float64(imag(w))
end
exact = Base.invokelatest(() -> Dict(eta => kicks(eta) for eta in ETAS))
report("w exact (the 256-bit w correctly rounded to Float64)", exact)

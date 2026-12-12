# rv2_ky_axis.jl (reviewer RV2, 2026-12-12): the elliptic kick's vertical component on the horizontal axis (y = 0),
# which vanishes exactly (the two Faddeeva real parts cancel: exp(-x^2/d^2) both), in Float32 on the tree given, the
# host kick `gaussian_beambeam_kick(sig1, sig2, x, 0)`: per eta, the largest |Ky| over x in (0, 12 sigma] and that over
# the grid's largest |Kx| (the reader's per-coordinate scale, in eps of Float32), and the largest |Ky| / |Kx| at one x.
# Usage: julia --project=<tree> rv2_ky_axis.jl
using Octopus, Printf
for eta in (0.05, 0.1, 0.2, 0.5, 0.9)
    s1 = Float32(sqrt(1 + eta)); s2 = Float32(sqrt(1 - eta))
    xs = Float32.(range(1.0e-3, 12 * s1; length=4001))
    K = [gaussian_beambeam_kick(s1, s2, x, 0.0f0) for x in xs]
    kx = maximum(abs(k[1]) for k in K); ky = maximum(abs(k[2]) for k in K)
    rel = maximum(abs(k[2]) / abs(k[1]) for k in K if k[1] != 0)
    nz = count(k -> k[2] != 0, K)
    @printf("  eta %-5s max |Ky| %.3g (%.3g eps of Float32 of max |Kx| %.3g); max |Ky|/|Kx| %.3g; Ky nonzero at %d of %d x\n",
            eta, ky, ky / kx / eps(Float32), kx, rel, nz, length(xs))
end

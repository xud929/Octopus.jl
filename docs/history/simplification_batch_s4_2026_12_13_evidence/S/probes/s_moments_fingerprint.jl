# s_moments_fingerprint.jl (unit S, 2026-12-13; the third session's small observation (6)): `_near_round_moments_0_6`
# on this tree, (1) a fingerprint (hash of every bit) of its seven moments on 20001 q in [0, 2] and of the strong beam's
# kick (`gaussian_beambeam_kick`) and its ForwardDiff Jacobian on a grid (eta 1e-4 to 0.999, the near-round series,
# blend and elliptic routes) in Float32 and Float64 and through a dual of each: equal on the base and here means the
# Float32 and Float64 paths are bitwise unchanged; (2) in BigFloat at 256 and 512 bits, the largest relative error of
# each moment against the closed form in 2048 bits (m0 = -expm1(-q)/q, m_j = (j m_{j-1} - e^-q)/q) on 401 q in (0, 2]
# and at q = 0 (m_j = 1/(j+1)). Usage: julia --project=. s_moments_fingerprint.jl
using Octopus, ForwardDiff, Printf
const O = Octopus
qs = range(0.0, 2.0; length=20001)
h = UInt(0)
for T in (Float32, Float64)
    global h
    for q in qs
        h = hash(O._near_round_moments_0_6(T(q)), h)
        d = O._near_round_moments_0_6(ForwardDiff.Dual{Nothing}(T(q), one(T)))
        h = hash(map(x -> (ForwardDiff.value(x), ForwardDiff.partials(x)[1]), d), h)
    end
end
@printf("(1) moments, Float32 and Float64 and their duals, 20001 q: hash %016x\n", h)
hk = UInt(0)
hj = UInt(0)
for T in (Float32, Float64), eta in (1.0e-4, 1.0e-3, 0.01, 0.03, 0.05, 0.1, 0.5, 0.999)
    global hk, hj
    s1, s2 = T(sqrt(1 + eta)), T(sqrt(1 - eta))
    for r in range(0.0, 8.0; length=41), ph in range(0.0, pi / 2; length=9)
        x, y = T(r * cos(ph)), T(r * sin(ph))
        hk = hash(gaussian_beambeam_kick(s1, s2, x, y), hk)
        hj = hash(ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(s1, s2, u[1], u[2])), [x, y]), hj)
    end
end
@printf("(1) the kick, Float32 and Float64, 8 eta x 369 points: hash %016x\n", hk)
@printf("(1) its ForwardDiff Jacobian (moves with the Faddeeva dual rule, not with the moments): hash %016x\n", hj)
println("(2) BigFloat moments against the closed form in 2048 bits, largest relative error per moment (log2)")
for bits in (256, 512)
    worst = zeros(7)
    for q in vcat(range(big"0.005", big"2.0"; length=401))
        got = setprecision(() -> O._near_round_moments_0_6(BigFloat(q)), BigFloat, bits)
        ex = setprecision(BigFloat, 2048) do
            qq = BigFloat(q)
            eq = exp(-qq)
            m = [-expm1(-qq) / qq]
            for j in 1:6
                push!(m, (j * m[end] - eq) / qq)
            end
            m
        end
        for j in 1:7
            worst[j] = max(worst[j], Float64(abs(got[j] - ex[j]) / abs(ex[j])))
        end
    end
    z = setprecision(() -> O._near_round_moments_0_6(big"0.0"), BigFloat, bits)
    zero_ok = all(j -> z[j] == setprecision(() -> big(1) / (j), BigFloat, bits), 1:7)
    @printf("  %4d bits: %s; q = 0 exact (1/(j+1)): %s\n", bits, join((@sprintf("m%d 2^%.1f", j - 1, w > 0 ? log2(w) : -Inf) for (j, w) in enumerate(worst)), ", "), zero_ok)
end

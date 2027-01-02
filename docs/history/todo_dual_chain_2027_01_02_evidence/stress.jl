# How large is a correct mismatch, in eps of the carried size? Random chains through the helpers of the check.
# The declared energy follows the exit by another route, e0/mc2 with a seeded mc2, or repeats it to the bit.
using Octopus, ForwardDiff, Random, Printf
const O, FD = Octopus, ForwardDiff
seeded(rng, v, ::Val{N}) where {N} = FD.Dual(v, ntuple(_ -> rand(rng) < 0.5 ? 0.0 : v*randn(rng)*10.0^rand(rng, -3:3), N)...)
function worst(rng, stations, n)
    top, refused = 0.0, 0
    for _ in 1:n
        gamma = 1 + 10.0^(3rand(rng) - 0.5)
        mc2 = seeded(rng, 1e9*rand(rng), Val(3))
        exit, carried = seeded(rng, gamma, Val(3)), nothing
        for k in 1:stations
            e0 = exit*mc2
            g, declared = rand(rng) < 0.5 ? (exit, O._chain_size(exit, nothing, nothing)) : (e0/mc2, O._chain_size(exit, e0, mc2))
            if carried !== nothing
                size = something(declared) + carried
                for (d, w) in zip(FD.partials(g - exit), FD.partials(size))
                    iszero(w) || (top = max(top, abs(d)/w/eps()))
                end
                refused += !O._chain_derivatives_agree(g, exit, declared, carried, eps(), eps())
            end
            b = O._beta_from_gamma(g)
            a = seeded(rng, (rand(rng, Bool) ? 1 : -1)*0.2rand(rng)*(1 - 1/O._primal(g)), Val(3))
            p = seeded(rng, rand(rng, (0.0, pi/2, 2pi*rand(rng), 1000rand(rng))), Val(3))
            exit = last(O._accelerating_exit_pair(a, p, b, g))
            carried = O._chain_advance(O._chain_larger(declared, carried), O._chain_gain(a, p, b, g))
        end
    end
    return top, refused
end
for (stations, n) in ((3, 40000), (30, 4000), (300, 400))
    top, refused = worst(MersenneTwister(stations), stations, n)
    @printf("%4d stations, %6d chains  largest mismatch %.3f eps of the size, refused links %d\n", stations, n, top, refused)
end

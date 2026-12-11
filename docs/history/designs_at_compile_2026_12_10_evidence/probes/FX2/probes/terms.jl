# FX2 probe: how many of `_EXACT_SIN_TERMS` (40) and `_EXACT_ASIN_TERMS` (56) terms the converged series sum at
# 256 bits, by |u| (the stop rule of `_series_settled`, replicated with a counter).
using Octopus, Printf
const O = Octopus
function nsin(u)
    u2 = u * u; t = one(u); acc = one(u)
    for k in 1:O._EXACT_SIN_TERMS
        t *= -u2 / ((2k) * (2k + 1)); nxt = acc + t
        O._series_settled(nxt, acc, t) && return k
        acc = nxt
    end
    return O._EXACT_SIN_TERMS
end
function nasin(x)
    t2 = x * x; t = x * t2 / 6; acc = t
    for k in 2:O._EXACT_ASIN_TERMS
        t *= t2 * (2k - 1)^2 / (2k * (2k + 1)); nxt = acc + t
        O._series_settled(nxt, acc, t) && return k
        acc = nxt
    end
    return O._EXACT_ASIN_TERMS
end
setprecision(BigFloat, 256) do
    for u in (0.9, 0.5, 0.2, 0.1, 0.05, 0.02, 0.01, 1e-3, 1e-5)
        @printf("|u| = %-7g sin-type series: %2d of %d terms;  asin series at t = u/8: %2d of %d\n", u, nsin(big(u)),
                O._EXACT_SIN_TERMS, nasin(big(u) / 8), O._EXACT_ASIN_TERMS)
    end
end

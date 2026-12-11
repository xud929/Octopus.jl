# R2 addendum probe: `_ExactForms` series stop at the first term absorbed both ways (fix unit FX2), claimed bitwise the
# full count's sum. Against the full-count recurrence (as the suite's own), at 256 bits, on inputs the suite does not
# use: 20000 random |u| log-uniform in [2^-300, 1) both signs, the exact dyadics 2^-k and (2^k - 1)/2^k, simple
# rationals (1/3, 1/5, ... as BigFloat), values just under each crossover, and the asin series likewise under 1/8;
# also at 128 bits (the dual partials' precision) and 512 bits.
using Octopus, Random
const O = Octopus
Random.seed!(7)
full_sin(u) = (u2 = u * u; t = one(u); acc = one(u); for k in 1:O._EXACT_SIN_TERMS; t *= -u2 / ((2k) * (2k + 1)); acc += t; end; acc)
full_vers(u) = (u2 = u * u; t = one(u) / 2; acc = t; for k in 1:O._EXACT_SIN_TERMS; t *= -u2 / ((2k + 1) * (2k + 2)); acc += t; end; u * acc)
full_exc(u) = (u2 = u * u; t = -u2 / 6; acc = t; for k in 2:O._EXACT_SIN_TERMS; t *= -u2 / ((2k) * (2k + 1)); acc += t; end; acc)
full_smc(u) = (u2 = u * u; b = u2 / 6; acc = 2 * b; for k in 2:O._EXACT_SIN_TERMS; b *= -u2 / ((2k) * (2k + 1)); acc += (2k) * b; end; acc)
full_asin(t) = (t2 = t * t; x = t * t2 / 6; acc = x; for k in 2:O._EXACT_ASIN_TERMS; x *= t2 * (2k - 1)^2 / (2k * (2k + 1)); acc += x; end; acc)
X = O._ExactForms()
for prec in (128, 256, 512)
    setprecision(BigFloat, prec) do
        us = BigFloat[]
        for _ in 1:20000
            push!(us, (rand(Bool) ? 1 : -1) * big(2.0)^(-300 * rand()))
        end
        for k in 1:200
            push!(us, big(2.0)^-k, -big(2.0)^-k, (big(2.0)^k - 1) / big(2.0)^k)
        end
        for q in 2:200
            push!(us, one(BigFloat) / q, -one(BigFloat) / q)
        end
        for k in 1:60
            push!(us, 1 - big(2.0)^-k, -(1 - big(2.0)^-k))
        end
        filter!(u -> abs(u) < 1, us)
        bad = 0; first = nothing
        for u in us
            o = one(u)
            for (name, got, ref) in (("sin", O._form_curv_sin(X, u, o), full_sin(u)), ("vers", O._form_curv_vers(X, u, o), full_vers(u)),
                                     ("exc", O._form_curv_sin_excess(X, u, o), full_exc(u)), ("smc", O._form_sin_minus_ucos(X, u, o), full_smc(u)))
                if !(got == ref && signbit(got) == signbit(ref))
                    bad += 1; first === nothing && (first = (name, u))
                end
            end
            t = u / 8 * (1 - big(2.0)^-30)
            ga, ra = O._form_asin_excess(X, t), full_asin(t)
            (ga == ra && signbit(ga) == signbit(ra)) || (bad += 1; first === nothing && (first = ("asin", t)))
        end
        println("precision ", prec, ": ", length(us), " inputs x 5 series, differing from the full count: ", bad, first === nothing ? "" : " first $(first)")
    end
end

# exact BigFloat forms of the kernels' Float64-grade series (both trees), so a same-map compare is not limited by them
@eval Octopus begin
    _curv_sin(h::BigFloat, L::BigFloat) = iszero(h) ? L : sin(h * L) / h
    _curv_vers(h::BigFloat, L::BigFloat) = iszero(h) ? zero(h) : 2 * sin(h * L / 2)^2 / h
    _curv_sin_excess(h::BigFloat, L::BigFloat) = iszero(h) ? zero(h) : (sin(h * L) - h * L) / h
    _sin_minus_ucos(h::BigFloat, L::BigFloat) = iszero(h) ? zero(h) : (sin(h * L) - h * L * cos(h * L)) / h
    _asin_excess(t::BigFloat) = asin(t) - t
    _atan_over(u::BigFloat) = iszero(u) ? one(u) : atan(u) / u
end
if isdefined(Octopus, :_sin_over_divdiff)
    @eval Octopus function _sin_over_divdiff(a::BigFloat, b::BigFloat)
        α = a * a; β = b * b; Q = one(α); βk = one(α); f = one(α) / 6; acc = -f
        for k in 2:60
            βk *= β; Q = α * Q + βk; f /= (2k) * (2k + 1); acc += isodd(k) ? -f * Q : f * Q
        end
        return (a + b) * acc
    end
end

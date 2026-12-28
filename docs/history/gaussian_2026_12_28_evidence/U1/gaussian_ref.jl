# Independent CPU reference. Run from the Octopus project, e.g. by
# including this helper in gaussian_accuracy.jl. No Octopus field call enters
# the reference. All physical inputs are rounded before widening.
#
# In the original semi-infinite Gaussian potential, use t = v exp(u)
# and integrate the spatial derivatives over the real u axis. B, A are
# principal variances in units of v. Differentiating with respect to λ
# at fixed t before substitution gives 2U_λi=U_ii; L/D=−U_xy.
# N=1400, h=.07 is the fine grid. Every second node gives h=.14.
# Truncation at |u|=98 is checked by both the tail estimate in the
# report and the round-beam / exact axis-gradient comparisons.
struct LogGrid
    a::Vector{BigFloat}
    b::Vector{BigFloat}
    w::Vector{BigFloat}
    v::BigFloat
end
function loggrid(s1, s2; n=1400)
    p, q = BigFloat(s1)^2, BigFloat(s2)^2
    v = (p+q)/2
    h = BigFloat(98)/n
    t = exp.(h .* (-n:n))
    a, b = inv.(p/v .+ t), inv.(q/v .+ t)
    LogGrid(a,b,h .* t .* sqrt.(a .* b),v)
end

function logfield(g::LogGrid, x, y)
    X, Y = BigFloat(x), BigFloat(y)
    v = g.v
    xx, yy = X*X/v, Y*Y/v
    coarse = fine = ntuple(_->zero(BigFloat),5)
    @inbounds for i in eachindex(g.w)
        a, b = g.a[i], g.b[i]
        px, py = xx*a, yy*b
        rho = g.w[i]*exp(-(px+py)/2)
        wa, wb = rho*a, rho*b
        term = wa, wb, wa*(px-1), wb*(py-1), wa*b
        fine = fine .+ term
        if isodd(i)
            coarse = coarse .+ term
        end
    end
    scale = (X/v, Y/v, inv(v), inv(v), -X*Y/v^2)
    return fine .* scale, (2 .* coarse) .* scale
end

function analytic(s1, s2, x, y)
    a, b, u, w = BigFloat.((s1,s2,x,y))
    if iszero(x) && iszero(y)
        return (zero(u),zero(w),-2/(a*(a+b)),-2/(b*(a+b)),zero(u))
    elseif a == b
        v = a^2
        q = (u^2+w^2)/(2v)
        f = -expm1(-q)/q
        g = (f-exp(-q))/q
        return f*u/v, f*w/v,(u^2/v*g-f)/v,(w^2/v*g-f)/v,-u*w*g/v^2
    end
    nothing
end

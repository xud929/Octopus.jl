# A finite sum with a potential in the same covariance-independent gauge as
# the analytical integral. Input s1>=s2>0 and x,y are rounded to T already.
# The rule is generated once. No evaluated field values enter the rule.
function gaussian_rule(::Type{T}, ::Val{N}) where {T,N}
    setprecision(BigFloat, 256) do
        pairs = ntuple(N) do i
            r = cos(big(pi)*(4i-1)/(4N+2))
            dp = zero(r)
            for _ in 1:20
                p, q = r, one(r)
                for k in 2:N
                    p, q = ((2k-1)*r*p-(k-1)*q)/k, p
                end
                dp = N*(r*p-q)/(r*r-1)
                r -= p/dp
                abs(p/dp) <= 8eps(BigFloat) && break
            end
            (T((1-r)/2), T(1/((1-r*r)*dp*dp)))
        end
        z, w = first.(pairs), last.(pairs)
        @assert abs(sum(w)-1) <= 8eps(T) && issorted(z) && all(>(0), w)
        (z,w)
    end
end

# Return force x,y, covariance derivatives 2U_λ1, 2U_λ2 and L/D,
# then the three spatial Hessian components of the same finite potential.
# Units are those of kbb=1. L/D = -U_xy, also at roundness.
@inline function gaussian_gl(nodes::NTuple{N,T}, weights::NTuple{N,T},
                             s1::T,s2::T,x::T,y::T) where {N,T}
    v = (s1*s1+s2*s2)/2
    eta = (s1*s1-s2*s2)/(2v)
    xx, yy = x*x/v, y*y/v
    ix = iy = uv = ue = h1 = h2 = cross = zero(T)
    @inbounds for k in 1:N
        z = nodes[k]
        a, b = one(T)+eta*z, one(T)-eta*z
        ia, ib = inv(a), inv(b)
        px, py = xx*ia, yy*ib
        rho = weights[k]*exp(-z/2*(px+py))/sqrt(a*b)
        ix += rho*ia
        iy += rho*ib
        # U = -log(v) + Σ w(z) (density(z)-1)/z
        uv += rho*(px+py)
        ue += rho*z*(2eta*ia*ib + px*ia-py*ib)
        cross += z*rho*ia*ib
        h1 -= rho*ia*(one(T)-z*px)
        h2 -= rho*ib*(one(T)-z*py)
    end
    uv, ue = uv/2-one(T), ue/2
    hxy = x*y/(v*v)*cross
    return x/v*ix, y/v*iy, (uv+(one(T)-eta)*ue)/v, (uv-(one(T)+eta)*ue)/v,
           -hxy, h1/v, h2/v, hxy
end

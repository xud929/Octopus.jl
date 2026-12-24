# Emittance drift of a plain one-turn linear map, no collision, coordinates and map in T. Correct answer: 0.
using Statistics, Random, Printf
function drift(::Type{T}, beta, tune, turns) where T
    c, s = cospi(2tune), sinpi(2tune)
    m11, m12, m21, m22 = T(c), T(beta*s), T(-s/beta), T(c)
    det = Float64(m11)*Float64(m22) - Float64(m12)*Float64(m21) - 1
    rng = Xoshiro(1); n = 4000; sx = 1e-5
    x, p = T.(sx .* randn(rng,n)), T.(sx/beta .* randn(rng,n))
    J() = mean(Float64.(x).^2 ./ beta .+ beta .* Float64.(p).^2)
    J0 = J()
    for i in eachindex(x)
        a, b = x[i], p[i]
        @inbounds for _ in 1:turns; a, b = muladd(m11,a,m12*b), muladd(m21,a,m22*b); end
        x[i], p[i] = a, b
    end
    return det, (J()/J0 - 1)
end
for (name,b,q) in (("p x",0.8,0.228),("p y",0.072,0.210),("e x",0.55,0.08),("e y",0.056,0.14)), T in (Float32,Float64)
    d, g = drift(T,b,q,10^6)
    @printf("%-4s %-8s det-1 = %9.2e   emittance change after 1e6 turns = %9.2e\n", name, T, d, g)
end

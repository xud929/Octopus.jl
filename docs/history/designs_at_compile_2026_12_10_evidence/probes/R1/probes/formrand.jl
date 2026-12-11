# R1 probe: the stored exact-bend step design against an independent 1024-bit oracle on RANDOM
# instances (the unit's test held 8 chosen ones): (h, b0, d) drawn over both signs of d, |h d| up to 3,
# b0 from -3h to 3h and near the regime ties (b0 = h/2, 2h - h/16, 2h), straight frames; each stored
# Float64 / Float32 number must be the oracle rounded once (or an exact zero within 2^-300). Also the
# Float32 near-underflow end.
# run: jl-R1 --project=<new tree> formrand.jl
using Octopus, Random
const O = Octopus
bend_oracle(h, b0, d) = begin
    u = h * d
    C1 = iszero(h) ? d : sin(u) / h
    C2 = iszero(h) ? zero(d) : (1 - cos(u)) / h
    c, s = cos(u), sin(u)
    kappa = h - b0
    pxd = kappa * C1
    abs(pxd) >= 1 && return nothing
    psd = sqrt(1 - pxd^2)
    xd = ((psd - 1) + kappa * C2) / b0
    DXd, DSd = xd * c - C2, C1 + xd * s
    sgn = d < 0 ? -1 : 1
    (C1=C1, C2=C2, c=c, s=s, opc=1 + c, pxd=pxd, psd=psd, Ed=-(asin(pxd) - kappa * d) / b0,
     Kd=(1 + c) + s * pxd / (1 + psd), dend=psd + c, xd=xd, DXd=DXd, DSd=DSd, cd=sgn * sqrt(DXd^2 + DSd^2),
     cr=sgn * sqrt(C1^2 + C2^2), sr=iszero(u) ? one(u) : sin(u / 2) / (u / 2))
end
once(v, x, ::Type{T}) where {T} = T(x) == v || abs(BigFloat(v) - x) < big(2.0)^-300
rng = MersenneTwister(20261210)
function draw(rng)
    kind = rand(rng, 1:6)
    d = (rand(rng) < 0.3 ? -1 : 1) * 10.0^(rand(rng) * 2 - 1.5)            # |d| in [0.03, 3]
    h = (rand(rng) < 0.5 ? -1 : 1) * 10.0^(rand(rng) * 3 - 2.5) / abs(d)   # |h d| in [0.003, 3]
    abs(h * d) > 3.0 && (h = sign(h) * 3.0 / abs(d))
    b0 = kind == 1 ? h * (rand(rng) * 6 - 3) :
         kind == 2 ? h / 2 * (1 + (rand(rng) - 0.5) * 1e-12) :
         kind == 3 ? (2h - h / 16) * (1 + (rand(rng) - 0.5) * 1e-12) :
         kind == 4 ? 2h * (1 + (rand(rng) - 0.5) * 1e-6) :
         kind == 5 ? h * (1 + (rand(rng) - 0.5) * 1e-3) : 0.0
    if kind == 6; h = 0.0; b0 = (rand(rng) - 0.5) / abs(d); end
    iszero(b0) && (b0 = 0.01 / abs(d))
    return h, b0, d
end
nbad = Dict{Symbol,Int}(); worst = Dict{Symbol,Any}(); n = 0; skipped = 0
for i in 1:3000
    h, b0, d = draw(rng)
    for T in (Float64, Float32)
        hT, bT, dT = T(h), T(b0), T(d)
        ds = O._formed_design(T, O._bend_step_design, (hT, bT, dT))
        ref = setprecision(BigFloat, 1024) do
            bend_oracle(big(hT), big(bT), big(dT))
        end
        if ref === nothing; global skipped += 1; continue; end
        global n += 1
        for name in keys(ref)
            r = getfield(ref, name); v = getfield(ds, name)
            (isnan(r) && isnan(v)) && continue
            if !once(v, r, T)
                nbad[name] = get(nbad, name, 0) + 1
                rel = Float64(abs(BigFloat(v) - r) / max(abs(r), floatmin(T)))
                ulps = Float64(abs(BigFloat(v) - r) / eps(T(r)))
                if ulps > get(worst, name, (0.0,))[1]
                    worst[name] = (ulps, T, h, b0, d, Float64(r), v)
                end
            end
        end
    end
end
println("instances: ", n, " skipped (|pxd| >= 1): ", skipped)
println("fields not equal to the 1024-bit oracle rounded once (count): ", nbad)
for (k, w) in worst
    println("  worst ", k, ": ", w[1], " ulps, T=", w[2], " h=", w[3], " b0=", w[4], " d=", w[5], " exact=", w[6], " stored=", w[7])
end

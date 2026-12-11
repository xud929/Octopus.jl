# R1 probe: is the derivative of the stored design the derivative of the design? A dual element's step design
# (`_formed_design(Dual{..,Float64}, _bend_step_design, ...)`, formed as a dual of 256-bit BigFloat and rounded
# once) against the 1024-bit closed-form oracle differentiated by ForwardDiff in 1024 bits: value bitwise the
# Float64 element's, each first partial (seeded in h, in b0, in d) and the nested second partial (h, h) its
# exact value rounded once (or within a few ulps where the exact partial cancels), on random instances.
using Octopus, ForwardDiff, Random
const O = Octopus
const FD = ForwardDiff
bend_oracle(h, b0, d) = begin
    u = h * d
    C1 = sin(u) / h
    C2 = (1 - cos(u)) / h
    c, s = cos(u), sin(u)
    kappa = h - b0
    pxd = kappa * C1
    psd = sqrt(1 - pxd^2)
    xd = ((psd - 1) + kappa * C2) / b0
    DXd, DSd = xd * c - C2, C1 + xd * s
    sgn = d < 0 ? -1 : 1
    (C1=C1, C2=C2, c=c, s=s, opc=1 + c, pxd=pxd, psd=psd, Ed=-(asin(pxd) - kappa * d) / b0,
     Kd=(1 + c) + s * pxd / (1 + psd), dend=psd + c, xd=xd, DXd=DXd, DSd=DSd, cd=sgn * sqrt(DXd^2 + DSd^2),
     cr=sgn * sqrt(C1^2 + C2^2), sr=sin(u / 2) / (u / 2))
end
struct TagA end; struct TagB end
rng = MersenneTwister(91210)
worst1 = Dict{Symbol,Float64}(); worst2 = Dict{Symbol,Float64}(); valbad = 0; n = 0
ulp(v, x) = Float64(abs(BigFloat(v) - x) / max(eps(Float64(x)), floatmin(Float64)))
for i in 1:400
    d = (rand(rng) < 0.3 ? -1 : 1) * (0.05 + 1.5 * rand(rng))
    h = (rand(rng) < 0.5 ? -1 : 1) * (0.01 + 1.2 * rand(rng)) / abs(d)
    b0 = h * (0.6 + 1.6 * rand(rng))          # the departure regime |b0| > |h|/2, where every field is read
    abs(h * d) < 1.4 || continue
    abs((h - b0) * sin(h * d) / h) < 0.95 || continue
    f64 = O._formed_design(Float64, O._bend_step_design, (h, b0, d))
    for which in 1:3
        args = ntuple(k -> k == which ? FD.Dual{TagA}(( h, b0, d)[k], 1.0) : FD.Dual{TagA}((h, b0, d)[k], 0.0), 3)
        T = typeof(args[1])
        ds = O._formed_design(T, O._bend_step_design, args)
        ref = setprecision(BigFloat, 1024) do
            a = ntuple(k -> FD.Dual{TagA}(big((h, b0, d)[k]), big(k == which ? 1.0 : 0.0)), 3)
            map(v -> (FD.value(v), FD.partials(v)[1]), bend_oracle(a...))
        end
        global n += 1
        for name in keys(ref)
            v = getfield(ds, name)
            FD.value(v) === getfield(f64, name) || (global valbad += 1)
            ex = ref[name][2]
            isfinite(ex) || continue
            worst1[name] = max(get(worst1, name, 0.0), ulp(FD.partials(v)[1], ex))
        end
    end
    # nested: d^2/dh^2 through Dual{TagB, Dual{TagA}}
    hh = FD.Dual{TagB}(FD.Dual{TagA}(h, 1.0), FD.Dual{TagA}(1.0, 0.0))
    z(x) = FD.Dual{TagB}(FD.Dual{TagA}(x, 0.0), FD.Dual{TagA}(0.0, 0.0))
    T2 = typeof(hh)
    ds2 = O._formed_design(T2, O._bend_step_design, (hh, z(b0), z(d)))
    ref2 = setprecision(BigFloat, 1024) do
        bh = FD.Dual{TagB}(FD.Dual{TagA}(big(h), big(1.0)), FD.Dual{TagA}(big(1.0), big(0.0)))
        bz(x) = FD.Dual{TagB}(FD.Dual{TagA}(big(x), big(0.0)), FD.Dual{TagA}(big(0.0), big(0.0)))
        map(v -> FD.partials(FD.partials(v)[1])[1], bend_oracle(bh, bz(b0), bz(d)))
    end
    for name in keys(ref2)
        ex = ref2[name]; isfinite(ex) || continue
        got = FD.partials(FD.partials(getfield(ds2, name))[1])[1]
        worst2[name] = max(get(worst2, name, 0.0), ulp(got, ex))
    end
end
println("first-partial instances ", n, "; values not bitwise the Float64 design: ", valbad)
println("worst first partial, ulps of the exact partial: ", sort(collect(worst1); by=first))
println("worst d2/dh2, ulps of the exact: ", sort(collect(worst2); by=first))

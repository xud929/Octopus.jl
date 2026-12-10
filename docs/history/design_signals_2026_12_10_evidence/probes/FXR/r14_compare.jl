# compare two r14_kernel.jl dumps: worst |a - b| over each instance's coordinate scale
setprecision(BigFloat, 256)
rd(f) = Dict((p = split(l); (p[1], p[2], p[3], p[4]) => parse.(BigFloat, p[5:10])) for l in eachline(f))
a, b = rd(ARGS[1]), rd(ARGS[2])
inst = unique([k[1:3] for k in keys(a)])
worst = 0.0
for I in sort(inst)
    ks = [k for k in keys(a) if k[1:3] == I]
    for c in 1:6
        s = maximum(k -> isfinite(a[k][c]) ? abs(a[k][c]) : big(0), ks)
        d = maximum(k -> isfinite(a[k][c]) ? abs(a[k][c] - b[k][c]) : big(0), ks)
        r = s == 0 ? Float64(d) : Float64(d / s)
        c == 5 && println(join(I, " "), "  z: ", round(r; sigdigits = 2))
        global worst = max(worst, r)
    end
end
println("WORST relative to scale over every coordinate: ", worst)

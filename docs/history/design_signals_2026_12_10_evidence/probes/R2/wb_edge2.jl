# R2: `_lattice_bend` new (f2d68ff) and old (76e8c4a, evaluated beside it) at extreme b0 and particles, each
# against the 256-bit kernel (new; the two agree there, R1-4), ulps of each coordinate's scale over the set.
using Octopus; const O = Octopus
setprecision(BigFloat, 256)
Base.include(O, "/tmp/claude-octopus-s9b/R2/probes/lattice_bend_old.jl")
parts = [(1e-4, 2e-5, 1e-4, -3e-5, 1e-3, 2e-4), (0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (1e-3, 0.5, 0.0, 0.1, 0.0, 0.0),
         (-2e-3, -0.4, 1e-3, 0.3, 0.02, -0.5), (0.0, 0.0, 0.0, 0.0, 0.0, 0.9), (5e-3, 1e-6, 0.0, 0.0, 0.0, -0.3)]
const NM = (:x, :px, :y, :py, :z)
function cmp(f, T, h, b0, L)
    rs = [f(T(h), T(b0), T(L), T.(p)...) for p in parts]
    rb = [O._lattice_bend(big(T(h)), big(T(b0)), big(T(L)), big.(T.(p))...) for p in parts]
    worst = zeros(5)
    for k in 1:5
        s = maximum(abs(Float64(rb[i][k])) for i in eachindex(parts) if all(isfinite, rb[i]); init=0.0)
        s == 0 && continue
        worst[k] = maximum(Float64(abs(big(rs[i][k]) - rb[i][k])) for i in eachindex(parts) if all(isfinite, rb[i])) / eps(T(s))
    end
    worst
end
for T in (Float64, Float32), (h, b0, L) in ((0.0, 1e-30, 0.5), (0.0, 1e-300, 0.5), (1e-30, 1e-30, 0.5), (1e-20, 1e-20, 2.0),
                                           (0.0, 1e-38, 1.0), (0.1, 0.1, 1e-8), (0.1, 0.1, 1e-4), (2e-5, -1e-5, 0.5), (0.3, -0.16, 0.5))
    wn = cmp(O._lattice_bend, T, h, b0, L); wo = cmp(O._lattice_bend_old, T, h, b0, L)
    println(rpad(string(T), 8), " h ", rpad(h, 8), " b0 ", rpad(b0, 9), " L ", rpad(L, 6), " NEW ", join((string(NM[k], " ", round(wn[k]; sigdigits=3)) for k in 1:5), ", "),
            " | OLD ", join((string(NM[k], " ", round(wo[k]; sigdigits=3)) for k in 1:5), ", "))
end

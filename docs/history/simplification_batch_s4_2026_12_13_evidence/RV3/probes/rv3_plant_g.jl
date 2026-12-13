# rv3_plant_g.jl (reviewer RV3, 2026-12-13): does G still see a real CPU-against-CUDA defect on a pitched frame (unit D's
# item 4a, the brief's "plant one")? The rounding reader on a pitched sextupole and quadrupole at several pitches, its
# "CUDA arm" the CPU arm's own series with a planted defect (`_rounding_read(...; cuda_series=...)`): every particle's
# coordinate c moved by k ulps of c's scale (the largest |c| over the input and the turn's CPU output, alternating sign),
# for c in (px, y) and k in (0, 64, 256, 1024, 4096, 16384). For each: G's verdict (the violation sentences naming
# CPU against CUDA), the declared CPU-CUDA bound on c (the tree's), envT, and X on the "CUDA" arm. A planted defect is a
# defect by construction: a reading of "green" at a k well above the pitch's natural CPU-CUDA difference is G blind there.
# Usage: julia --project=. --threads=4 rv3_plant_g.jl <Float64|Float32> <N>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
P(s) = O._cross_backend_in_precision(s, T)
mags = Tuple{String,Any}[("sextupole L 0.25 k2 6 nst 2, x_pitch $(p)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p)) for p in (1.0e-6, 1.0e-4, 1.0e-3, 0.0099)]
push!(mags, ("quadrupole L 3 k1 0.5 nst 8, x and y pitch 1e-5", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=1.0e-5, y_pitch=1.0e-5)))
push!(mags, ("sextupole L 0.25 k2 6 nst 2, unpitched (control)", SextupoleSpec(L=0.25, k2=6.0, nst=2)))
function planted(C1, c, k, base)
    kk = findfirst(==(c), O._COORDINATE_NAMES)
    out = Dict{Int,Any}()
    for (t, rep) in C1
        r = O._rounding_host(rep)
        a = O.coordinate_arrays(r)[kk]
        s = max(O._rounding_maxabs(base)[kk], O._rounding_maxabs(rep)[kk])
        q = eps(T(s))
        for i in eachindex(a)
            isfinite(a[i]) && (a[i] += (isodd(i) ? 1 : -1) * T(k) * q)
        end
        out[t] = r
    end
    return out
end
println("# ", T, " N ", N, ", tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end))
base = O._contract_default_initial_rep(N, T)
for (label, spec) in mags
    el = P(spec)
    turns = O._rounding_survival_turns(el)
    for c in (:px, :y), k in (0, 64, 256, 1024, 4096, 16384)
        r = with_logger(NullLogger()) do
            O._rounding_read(label, el, T; turns=turns, n=N, cuda_series=C1 -> planted(C1, c, k, base))
        end
        g = [v for v in r.violations if occursin("CPU against CUDA", v)]
        x = [v for v in r.violations if occursin("CUDA $(c) ", v) && !occursin("CPU against CUDA", v)]
        cc = maximum((isnan(row.cc) ? -1.0 : row.cc for row in r.rows if row.c == c); init=-1.0)
        envT = maximum((isnan(row.envT) ? -1.0 : row.envT for row in r.rows if row.c == c); init=-1.0)
        d = r.declared
        db = d === nothing ? nothing : O._declared_cpu_cuda(d, T, c)
        @printf("%-52s c %-2s k %6d: cc %8.1f envT %7.1f declared cpu-cuda on c %-6s G %-5s X(CUDA) %-5s %s\n", label, c, k, cc, envT,
                something(db, "-"), isempty(g) ? "green" : "RED", isempty(x) ? "green" : "RED", isempty(g) ? "" : first(first(g), 170))
        flush(stdout)
    end
end

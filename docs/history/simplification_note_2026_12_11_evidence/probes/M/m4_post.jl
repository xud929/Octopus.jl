# M4 post-processing: re-express case L's distances from exact (m4_case_l.jl's serialized results) in ulps of a
# STEADY scale, so a coordinate whose instantaneous scale (max |reference| over the beam at that turn) dips at some
# turn count does not read as accumulation: (io) ulps of max(the turn's scale, the input's scale), the triage's
# zero-crossing rule; (smax) ulps of the coordinate's largest scale over the run's snapshots. Then the per-pass fits
# on each. Usage: jl-M --project=. m4_post.jl <results.jls> (needs no Octopus types).
using Serialization, Printf
include(joinpath(@__DIR__, "m_common.jl"))   # for _contract_default_initial_rep and COORDS
res = deserialize(ARGS[1])
coords = (:x, :px, :y, :py, :z, :pz)
fits(pts) = begin
    pts = [(P, d) for (P, d) in pts if d > 0]
    lin = [d / P for (P, d) in pts]; sq = [d / sqrt(P) for (P, d) in pts]
    xs = log.(first.(pts)); ys = log.(last.(pts)); mx = sum(xs) / length(xs); my = sum(ys) / length(ys)
    alpha = sum((xs .- mx) .* (ys .- my)) / sum((xs .- mx) .^ 2)
    (a=exp(sum(log.(lin)) / length(lin)), b=exp(sum(log.(sq)) / length(sq)), alpha=alpha,
     lin_spread=maximum(lin) / minimum(lin), sq_spread=maximum(sq) / minimum(sq))
end
for T in (Float64, Float32)
    rs = [r for r in res if r[:T] === T]
    isempty(rs) && continue
    base = O._contract_default_initial_rep(rs[1][:N], T)
    inscale = (; (c => maximum(abs, getfield(base, c)) for c in coords)...)
    println("== ", T, " (N = ", rs[1][:N], "): distances from exact, max(CPU, CUDA), the worst coordinate in each normalization ==")
    println(@sprintf("%5s %5s %6s | %-18s | %-18s | %-18s | %8s %8s %8s", "cells", "turns", "passes", "ulps of the turn's scale",
                     "ulps of max(turn, input)", "ulps of the run's max", "io/pass", "smax/pass", "smax/sqrtP"))
    pts_t = Tuple{Int,Float64}[]; pts_io = Tuple{Int,Float64}[]; pts_sm = Tuple{Int,Float64}[]
    for r in sort(rs; by=r -> r[:ncell])
        smax = (; (c => maximum(getfield(r[:rows][t][:scale], c) for t in keys(r[:rows])) for c in coords)...)
        for t in sort!(collect(keys(r[:rows])))
            row = r[:rows][t]; P = r[:elements] * t
            best = Dict{Symbol,Tuple{Float64,Symbol}}()
            for (key, norm) in ((:t, c -> getfield(row[:scale], c)), (:io, c -> max(getfield(row[:scale], c), getfield(inscale, c))),
                                (:sm, c -> getfield(smax, c)))
                vals = map(coords) do c
                    s = getfield(row[:scale], c)
                    u = max(getfield(row[:d_cpu], c), getfield(row[:d_gpu], c))
                    dabs = u * Float64(eps(T(s)))
                    dabs / Float64(eps(T(norm(c))))
                end
                k = argmax(collect(vals)); best[key] = (vals[k], coords[k])
            end
            push!(pts_t, (P, best[:t][1])); push!(pts_io, (P, best[:io][1])); push!(pts_sm, (P, best[:sm][1]))
            println(@sprintf("%5d %5d %6d | %10.4g %-7s | %10.4g %-7s | %10.4g %-7s | %8.3f %8.3f %8.3f", r[:ncell], t, P,
                             best[:t]..., best[:io]..., best[:sm]..., best[:io][1] / P, best[:sm][1] / P, best[:sm][1] / sqrt(P)))
        end
    end
    for (name, pts) in (("the turn's scale", pts_t), ("max(turn, input)", pts_io), ("the run's max scale", pts_sm))
        f = fits(pts)
        println(@sprintf("  fit in ulps of %-20s: linear %.4f/pass (d/P spread x%.2f); sqrt %.3f sqrt(P) (spread x%.2f); power P^%.3f",
                         name, f.a, f.lin_spread, f.b, f.sq_spread, f.alpha))
        for t in sort!(unique(first(p) ÷ 1 for p in pts) .|> identity)
        end
    end
    # by turn count over the lengths (the line-length rule the owner asked for)
    for t in sort!(collect(keys(rs[1][:rows])))
        pts = Tuple{Int,Float64}[]
        for r in rs
            smax = (; (c => maximum(getfield(r[:rows][tt][:scale], c) for tt in keys(r[:rows])) for c in coords)...)
            row = r[:rows][t]
            v = maximum(coords) do c
                s = getfield(row[:scale], c); u = max(getfield(row[:d_cpu], c), getfield(row[:d_gpu], c))
                u * Float64(eps(T(s))) / Float64(eps(T(getfield(smax, c))))
            end
            push!(pts, (r[:elements] * t, v))
        end
        f = fits(pts)
        println(@sprintf("  at %2d turns over the lengths (ulps of the run's max scale): power P^%.3f, d/P %s, d/sqrtP %s", t, f.alpha,
                         join((@sprintf("%.3g", d / P) for (P, d) in sort(pts)), " "), join((@sprintf("%.3g", d / sqrt(P)) for (P, d) in sort(pts)), " ")))
    end
end

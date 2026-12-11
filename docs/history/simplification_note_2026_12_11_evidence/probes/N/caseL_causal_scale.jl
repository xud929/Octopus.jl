# Measures: case L's distances from exact (unit M's m4_case_l.jl results, serialized) re-expressed in a CAUSAL steady
# scale, the one a reader judging at turn t can form: S_c(t) = max(the input's scale, the reference's scale at every
# snapshot up to t) (snapshots 1, 3, 10, 20 only, so S_c is at most the every-turn maximum and the ulps read here are an
# upper bound of what an every-turn reader would read). Prints per point: the worst coordinate's d (max CPU, CUDA), its
# envX in the same scale, the X ratio under C_A(P) = max(64, k sqrt(P)) x max(envX, 1) for k = 8, 16, the k each form
# needs (multiplicative: d / (sqrt(P) max(envX,1)); additive: (d - 64 max(envX,1)) / sqrt(P)), and G's ratio
# CPU-CUDA / max(envT, 1) in the same scale; then the same from unit M's non-causal "run's max" for comparison.
# Run: result/simplification_note_2026_12_11/bin/jl-N --project=/cfs/ad/dxu/Library/Julia/Octopus \
#        /tmp/claude-octopus-sn/N/probes/caseL_causal_scale.jl /tmp/claude-octopus-sn/M/out/m4_n2000_results.jls \
#        /tmp/claude-octopus-sn/M/out/m4_f32params_results.jls
# CPU only, no timing; the input scale from Octopus._contract_default_initial_rep(N, T) as unit M's m4_post.jl forms it.
using Serialization, Printf, Octopus
const O = Octopus
const coords = (:x, :px, :y, :py, :z, :pz)
for file in ARGS
    res = deserialize(file)
    println("#### ", basename(file))
    for T in (Float64, Float32)
        rs = [r for r in res if r[:T] === T]
        isempty(rs) && continue
        base = O._contract_default_initial_rep(rs[1][:N], T)
        inscale = Dict(c => Float64(maximum(abs, getfield(base, c))) for c in coords)
        println("== ", T, " (N = ", rs[1][:N], ") ==")
        println(@sprintf("%5s %5s %6s | %-8s %9s %7s %7s %7s | %9s %9s | %7s || %-8s %9s %7s %9s",
                         "cells", "turns", "P", "causal", "d", "envX", "X k=8", "X k=16", "k mult", "k add", "G",
                         "runmax", "d", "envX", "k mult"))
        worst = Dict{Symbol,Float64}(:kmult => 0.0, :kadd => -Inf, :x16 => 0.0, :x8 => 0.0, :g => 0.0, :kmult_runmax => 0.0)
        for r in sort(rs; by=r -> r[:ncell])
            ts = sort!(collect(keys(r[:rows])))
            runmax = Dict(c => maximum(Float64(getfield(r[:rows][t][:scale], c)) for t in ts) for c in coords)
            for t in ts
                row = r[:rows][t]; P = r[:elements] * t
                causal = Dict(c => max(inscale[c], maximum(Float64(getfield(r[:rows][tt][:scale], c)) for tt in ts if tt <= t))
                              for c in coords)
                # re-express a distance given in ulps of the turn's scale s in ulps of a scale S (both in T)
                conv(u, s, S) = u * Float64(eps(T(s))) / Float64(eps(T(S)))
                function judge(S)
                    best = (c=:x, d=-1.0, envX=0.0, kmult=0.0, kadd=-Inf, x8=0.0, x16=0.0, g=0.0)
                    gworst = 0.0; kaddw = -Inf
                    for c in coords
                        s = Float64(getfield(row[:scale], c))
                        d = conv(max(getfield(row[:d_cpu], c), getfield(row[:d_gpu], c)), s, S[c])
                        eX = conv(getfield(row[:envX], c), s, S[c])
                        cc = conv(getfield(row[:cc], c), s, S[c]); eT = conv(getfield(row[:envT], c), s, S[c])
                        gworst = max(gworst, cc / max(eT, 1.0))
                        m = max(eX, 1.0)
                        km = d / (sqrt(P) * m); ka = (d - 64 * m) / sqrt(P)
                        x8 = d / (max(64, 8 * sqrt(P)) * m); x16 = d / (max(64, 16 * sqrt(P)) * m)
                        kaddw = max(kaddw, ka)
                        if x16 > best.x16 || best.d < 0
                            best = (c=c, d=d, envX=eX, kmult=km, kadd=ka, x8=x8, x16=x16, g=0.0)
                        end
                    end
                    merge(best, (g=gworst, kadd=kaddw))
                end
                bc = judge(causal); br = judge(runmax)
                worst[:kmult] = max(worst[:kmult], bc.kmult); worst[:kadd] = max(worst[:kadd], bc.kadd)
                worst[:x16] = max(worst[:x16], bc.x16); worst[:x8] = max(worst[:x8], bc.x8); worst[:g] = max(worst[:g], bc.g)
                worst[:kmult_runmax] = max(worst[:kmult_runmax], br.kmult)
                println(@sprintf("%5d %5d %6d | %-8s %9.4g %7.3g %7.3f %7.3f | %9.3f %9.3f | %7.3f || %-8s %9.4g %7.3g %9.3f",
                                 r[:ncell], t, P, bc.c, bc.d, bc.envX, bc.x8, bc.x16, bc.kmult, bc.kadd, bc.g,
                                 br.c, br.d, br.envX, br.kmult))
            end
        end
        println(@sprintf("  worst (causal): X ratio k=8 %.3f, k=16 %.3f; k needed multiplicative %.3f, additive %.3f; G ratio %.3f; (run's max: k mult %.3f)",
                         worst[:x8], worst[:x16], worst[:kmult], worst[:kadd], worst[:g], worst[:kmult_runmax]))
    end
end

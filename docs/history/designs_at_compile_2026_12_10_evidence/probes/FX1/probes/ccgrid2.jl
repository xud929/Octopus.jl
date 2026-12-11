# FX1: CPU against CUDA on a list of drift-kick instances (stdin lines: order angle nst k1 kfac), each in Float64
# and Float32 at 400/1024/2000/10000 particles of the contract's beam, every turn count 1..3, with the official
# reader `_cross_backend_agreement`; prints the worst ulps of scale (coordinate, turn), the particles alive on the
# CPU after 3 turns, and lost-on-one-backend counts. CUDA under the caller's flock.
include("lib.jl")

const NS = parse.(Int, split(get(ENV, "CC_N", "400,1024,2000,10000"), ","))
for line in eachline(stdin)
    f = split(line)
    order = parse(Int, f[1]); angle = parse(Float64, f[2]); nst = parse(Int, f[3]); k1 = parse(Float64, f[4]); kfac = parse(Float64, f[5])
    k2 = length(f) >= 6 ? parse(Float64, f[6]) : 0.0
    spec = (get(ENV,"TWIN","")=="exact" ? exactspec : dkspec)(angle=angle, nst=nst, k1=k1, kfac=kfac, order=order, k2=k2)
    for T in (Float64, Float32)
        op = try compile(spec, T) catch e; println("ERR ", line, " ", T); continue end
        cls = O._cross_backend_rounding(op)
        for n in NS
            r = crossbackend(op, merge_turns(cls), n, T)
            println(join(Any[order, angle, nst, k1, kfac, k2, T, n, route(op), round(r.worst; digits=1), r.wk, r.wt, r.lost, r.alive], "\t"))
        end
    end
    flush(stdout)
end

# O4 phase 2: CPU-CUDA tallies of class_cc.jl outputs: per precision the worst over all counts for every instance,
# alive/dead, measured or not, the grid's worst, the pure dipoles' worst by their turn per body step (|h| _FR_D1
# hstep), and the instances above 32 (the curved body's 128 / 4).
using Printf
const D1 = 0.6756035959798288   # _FR_D1 (Forest-Ruth), |h| times it times hstep is the largest body-step turn
for f in ARGS
    rows = Dict{Tuple{String,String},Any}()
    for l in eachline(f)
        m = match(r"^(.*?)\s*(Float64|Float32)\s+n (\d+)\s+worst (\S+) ([0-9.NaN]+)\s+bound (\S+) measured (\S+).*?status (\S+)\s+alive (\S+)", l)
        m === nothing && continue
        key = (strip(m.captures[1]), m.captures[2])
        v = parse(Float64, m.captures[5])
        r = get!(rows, key, (worst = 0.0, coord = "", n = 0, bound = m.captures[6], measured = m.captures[7], alive = true, status = String[]))
        rows[key] = (worst = max(r.worst, v), coord = v > r.worst ? m.captures[4] : r.coord, n = v > r.worst ? parse(Int, m.captures[3]) : r.n,
                     bound = r.bound, measured = r.measured, alive = r.alive && m.captures[9] == "true", status = push!(copy(r.status), m.captures[8]))
    end
    println("== ", basename(f), ": ", length(rows), " instance-precisions, dead ", count(r -> !r.alive, values(rows)))
    for T in ("Float64", "Float32")
        ks = [k for k in keys(rows) if k[2] == T]
        meas = [k for k in ks if rows[k].measured == "true"]
        w = isempty(meas) ? nothing : meas[argmax([rows[k].worst for k in meas])]
        wall = ks[argmax([rows[k].worst for k in ks])]
        println("  $T: ", length(ks), " instances, measured ", length(meas), "; worst measured ",
                w === nothing ? "-" : "$(rows[w].worst) $(rows[w].coord) (n $(rows[w].n)) at $(w[1])",
                "; worst of all $(rows[wall].worst) at $(wall[1]) (measured $(rows[wall].measured))")
        for k in sort(ks; by = k -> -rows[k].worst)
            rows[k].worst > 32 || continue
            println(@sprintf("    >32 %-62s %8.1f %-3s n %-6d bound %-8s measured %s alive %s", k[1], rows[k].worst, rows[k].coord, rows[k].n, rows[k].bound, rows[k].measured, rows[k].alive))
        end
        # pure dipoles of the grid: "a A nst N k1 0.0"
        for k in ks
            m = match(r"^a ([0-9.]+) nst (\d+) k1 0\.0 ", k[1])
            m === nothing && continue
            a, nst = parse(Float64, m.captures[1]), parse(Int, m.captures[2])
            println(@sprintf("    pure dipole angle %-5s nst %d: %.4f rad per body step, worst %.1f %s", m.captures[1], nst, a * D1 / nst, rows[k].worst, rows[k].coord))
        end
    end
end

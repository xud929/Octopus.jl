# compare two dumps (base, new): same map in 256 bits; each tree's CPU distance from the NEW 256-bit result
setprecision(BigFloat, 256)
pf(s, T) = T === BigFloat ? parse(BigFloat, s) :
    (s = replace(s, "NaN32" => "NaN", "Inf32" => "Inf", "f" => "e"); parse(T, s))
function load(file)
    d = Dict{Tuple{String,String,Int},Tuple{Vector{BigFloat},Vector{Float64}}}()
    routes = String[]
    for ln in eachline(file)
        startswith(ln, "#ROUTE") && (push!(routes, ln); continue)
        p = split(ln, "|")
        T = p[2] == "Float32" ? Float32 : Float64
        r = [pf(String(s), BigFloat) for s in split(p[4], ",")]
        f = [Float64(pf(String(s), T)) for s in split(p[5], ",")]
        d[(String(p[1]), String(p[2]), parse(Int, p[3]))] = (r, f)
    end
    return d, routes
end
base, rb = load(ARGS[1]); new, rn = load(ARGS[2])
println("ROUTES base vs new:")
for (a, b) in zip(rb, rn); a == b || println("  ", a, "  ->  ", split(b)[end-2]); end
subsets = (("small", 1:120), ("big", 121:240), ("wild", 241:255))
labels = unique([(k[1], k[2]) for k in keys(new)])
order = Dict(l => i for (i, l) in enumerate(unique(first.(split.(readlines(ARGS[2]), "|")))))
sort!(labels, by = l -> (get(order, l[1], 0), l[2]))
names = ("x", "px", "y", "py", "z", "pz")
worst_same = 0.0
for (lbl, Ts) in labels, (sname, rng) in subsets
    T = Ts == "Float32" ? Float32 : Float64
    same = zeros(6); nanmis = 0; far_b = zeros(6); far_n = zeros(6); scale = zeros(6)
    for i in rng
        haskey(new, (lbl, Ts, i)) || continue
        rn_, fn = new[(lbl, Ts, i)]; rb_, fb = base[(lbl, Ts, i)]
        for k in 1:6
            (isfinite(rn_[k]) && isfinite(rb_[k])) || (isnan(rn_[k]) == isnan(rb_[k]) || (nanmis += 1); continue)
            scale[k] = max(scale[k], Float64(abs(rn_[k])))
        end
    end
    for i in rng
        haskey(new, (lbl, Ts, i)) || continue
        rn_, fn = new[(lbl, Ts, i)]; rb_, fb = base[(lbl, Ts, i)]
        for k in 1:6
            isfinite(rn_[k]) && isfinite(rb_[k]) || continue
            same[k] = max(same[k], scale[k] == 0 ? Float64(abs(rn_[k] - rb_[k])) : Float64(abs(rn_[k] - rb_[k]) / scale[k]))
            e = scale[k] == 0 ? 1.0 : Float64(eps(T(scale[k])))
            isfinite(fb[k]) && (far_b[k] = max(far_b[k], Float64(abs(big(fb[k]) - rn_[k])) / e))
            isfinite(fn[k]) && (far_n[k] = max(far_n[k], Float64(abs(big(fn[k]) - rn_[k])) / e))
            isfinite(fn[k]) || (far_n[k] = Inf)
        end
    end
    ks = argmax(same); kb = argmax(far_b); kn = argmax(far_n)
    global worst_same = max(worst_same, same[ks])
    flag = (same[ks] > 1e-20 ? " SAMEMAP?" : "") * (nanmis > 0 ? " NANMIS" : "") * (far_n[kn] > max(16, 1.5far_b[kb]) ? " WORSE" : "")
    println(rpad(lbl, 44), " ", rpad(Ts, 7), " ", rpad(sname, 5),
            " same ", rpad(string(round(same[ks]; sigdigits=2), "(", names[ks], ")"), 14), " nanmis ", nanmis,
            " | base ", rpad(string(round(far_b[kb]; sigdigits=3), "(", names[kb], ") z ", round(far_b[5]; sigdigits=3)), 22),
            " | new ", rpad(string(round(far_n[kn]; sigdigits=3), "(", names[kn], ") z ", round(far_n[5]; sigdigits=3)), 22), flag)
end
println("WORST same-map relative difference: ", worst_same)

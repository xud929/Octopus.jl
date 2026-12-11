# M2/M3 inventory (tree 634d7d3): every instance of the triage's list (every registered kind's class point, the new
# examples, every regime row, the backlog), both precisions: does it DRAW (its CPU output at the class's turns moves
# with the global RNG's seed: the triage's rule), and does a 256-bit reference build and run (16 particles, the
# class's turns) (a) on Octopus as it stands, (b) with the strong beams' route of m_common.jl, (c) with (b) and the
# drawing kinds' seam (the reference consumes the arm's draws, DRAW_SHADOW = T). The rows that fail (c) are M3's
# rows with no route; each failure's message is printed.
include(joinpath(@__DIR__, "m_common.jl"))

const NI = 64
insts = all_instances()
println("instances: ", length(insts), " (", join(("$(g) $(count(i -> i.group == g, insts))" for g in ("kind", "new example", "regime", "backlog")), ", "), ")")
bases = Dict(T => O._contract_default_initial_rep(NI, T) for T in PRECISIONS)
b16 = Dict(T => prefix(bases[T], 16) for T in PRECISIONS)
res = Dict{Tuple{String,DataType},Dict{Symbol,Any}}()
function try_ref(inst, el, ::Type{T}, ct) where {T}
    try
        big = inst.bigbuild(el, T)
        r = tracked(big, CPU, widen_rep(b16[T], BigFloat), ct)
        lv = float_leaves!(Dict{DataType,String}(), compiled_line(big), "line")
        narrow = [string(t) for (t, _) in lv if t !== BigFloat]
        return isempty(narrow) ? "ok" : "ok, but float leaves not BigFloat: " * join(narrow, ", ")
    catch err
        return "FAIL: " * short(err)
    end
end
for inst in insts, T in PRECISIONS
    d = Dict{Symbol,Any}()
    res[(inst.label, T)] = d
    el = try
        inst.build(T)
    catch err
        d[:build] = "FAIL: " * short(err); continue
    end
    d[:build] = "ok"
    ct = O._tracked_rounding_class(el).turns
    d[:turns] = ct
    try
        c1 = tracked(el, CPU, bases[T], ct)
        c2 = tracked(el, CPU, bases[T], ct; seed=RNG_POINT.seed + 1)
        d[:draws] = !bitwise_all(O._cross_backend_agreement(c1, c2))
    catch err
        d[:draws] = "FAIL: " * short(err)
    end
    d[:a] = try_ref(inst, el, T, ct)
end
install_strong_route()
for inst in insts, T in PRECISIONS
    d = res[(inst.label, T)]
    d[:build] == "ok" || continue
    d[:b] = startswith(d[:a], "ok") ? d[:a] : try_ref(inst, inst.build(T), T, d[:turns])
end
install_draw_seam()
for inst in insts, T in PRECISIONS
    d = res[(inst.label, T)]
    d[:build] == "ok" || continue
    if startswith(d[:b], "ok")
        d[:c] = d[:b]
    else
        DRAW_SHADOW[] = T
        try
            d[:c] = try_ref(inst, inst.build(T), T, d[:turns])
        finally
            DRAW_SHADOW[] = nothing
        end
    end
end
println("\n== every instance: label | T | turns | draws | (a) as it stands | (b) + strong-beam route | (c) + draw seam ==")
for inst in insts, T in PRECISIONS
    d = res[(inst.label, T)]
    if d[:build] != "ok"
        println("INV | ", inst.group, " | ", inst.label, " | ", T, " | BUILD ", d[:build]); continue
    end
    println("INV | ", inst.group, " | ", inst.label, " | ", T, " | ", d[:turns], " | draws=", d[:draws], " | a: ", d[:a], " | b: ", d[:b], " | c: ", d[:c])
end
println("\n== summary ==")
for (k, name) in ((:a, "as it stands"), (:b, "with the strong-beam route"), (:c, "with the strong-beam route and the draw seam"))
    for T in PRECISIONS
        n = count(i -> get(res[(i.label, T)], k, "x") isa String && startswith(get(res[(i.label, T)], k, "x"), "ok"), insts)
        println(@sprintf("%-48s %-7s 256-bit reference runs on %d of %d instances", name, T, n, length(insts)))
    end
end
println("drawing instances (F64 / F32): ", join(unique([i.label for i in insts, T in PRECISIONS if get(res[(i.label, T)], :draws, false) === true]), "; "))
println("\n== M3: the rows with no route after (c) ==")
for inst in insts, T in PRECISIONS
    d = res[(inst.label, T)]
    c = get(d, :c, d[:build])
    startswith(c, "ok") && continue
    println("NOREF | ", inst.label, " | ", T, " | ", c)
end
println("M23 INVENTORY DONE")

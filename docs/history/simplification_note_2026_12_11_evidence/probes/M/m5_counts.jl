# M5 (lazy envelopes, the coordinator's addition): per instance of (a) the registered kinds' class points and (b) the
# regime rows, both precisions, N = 400 and 2000, 1 turn and the class's turns: CPU-CUDA (the worst coordinate, ulps
# of scale, `_cross_backend_agreement`) and each backend's distance from the 256-bit result (the worst coordinate of
# max(CPU, CUDA), the triage's `distance`), so the lazy rule's triggers can be counted: envT (eight perturbed CPU runs
# in T) only where CPU-CUDA > 32, envX (eight perturbed 256-bit runs) only where the distance from exact > C_A = 64.
# The same arms as m5_gate_cost.jl (the triage's `tracked`), the strong beams' route and the draw seam installed.
# No timing is taken here (m5_gate_cost.jl holds the times). Output: out/<M_TAG>.tsv.
include(joinpath(@__DIR__, "m_common.jl"))
install_strong_route()
install_draw_seam()
const MTAG = get(ENV, "M_TAG", "m5_counts")
const NS = (400, 2000)
insts = [i for i in all_instances() if i.group in ("kind", "regime")]
println("M5 counts: ", length(insts), " instances, threads ", Threads.nthreads())
bases = Dict((T, n) => O._contract_default_initial_rep(n, T) for T in PRECISIONS, n in NS)
io = open("/tmp/claude-octopus-sn/M/out/$(MTAG).tsv", "w")
println(io, join(["label", "group", "T", "class_turns", "N", "turns", "cc_worst", "cc_coord", "d_worst", "d_coord", "d_cpu_worst", "d_gpu_worst",
                  "alive_ref", "note"], '\t'))
for inst in insts, T in PRECISIONS
    el = try
        inst.build(T)
    catch err
        println("SKIP | ", inst.label, " | ", T, " | build: ", short(err)); continue
    end
    ct = O._tracked_rounding_class(el).turns
    big_el = try
        inst.bigbuild(el, T)
    catch err
        err
    end
    for n in NS, turns in unique([1, ct])
        base = bases[(T, n)]
        note = ""
        ccw = NaN; ccc = "-"; dw = NaN; dc = "-"; dcw = NaN; dgw = NaN; alive = -1
        try
            c = tracked(el, CPU, base, turns)
            g = with_gpu_lock(() -> tracked(el, GPU, base, turns))
            w = nt_worst(cc_ulps(O._cross_backend_agreement(c, g))); ccw = w.ulps; ccc = string(w.coord)
            if big_el isa Exception
                note = "no 256-bit route: " * short(big_el)
            else
                DRAW_SHADOW[] = T
                ref = try
                    tracked(big_el, CPU, widen_rep(base, BigFloat), turns)
                finally
                    DRAW_SHADOW[] = nothing
                end
                d1 = nt_ulps(distance(c, ref, base, T)); d2 = nt_ulps(distance(g, ref, base, T))
                w2 = nt_worst(nt_max(d1, d2)); dw = w2.ulps; dc = string(w2.coord)
                dcw = nt_worst(d1).ulps; dgw = nt_worst(d2).ulps
                alive = count(i -> all(isfinite(a[i]) for a in coordinate_arrays(ref)), eachindex(ref.x))
            end
        catch err
            note = "error: " * short(err)
        end
        println(io, join([inst.label, inst.group, string(T), string(ct), string(n), string(turns), string(ccw), ccc, string(dw), dc,
                          string(dcw), string(dgw), string(alive), note], '\t'))
        flush(io)
    end
    println(@sprintf("DONE | %-70s | %s", first(inst.label, 70), T)); flush(stdout)
end
close(io)
println("M5 counts DONE")

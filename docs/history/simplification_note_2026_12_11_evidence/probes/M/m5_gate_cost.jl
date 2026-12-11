# M5: the gate cost of the generic rule (tree 634d7d3), per instance and precision, for (a) every registered kind's
# class point and (b) every regime row: the pieces the rule runs, each timed with the triage's own `tracked` (copy
# in, the class protocol `_cross_backend_track!`, copy out):
#   CPU arm in T (first call = with its compile, then warm), the eight perturbed CPU runs (envT, warm), the CUDA arm
#   (first call, then warm; under the GPU lock), one 256-bit run (first call = with the BigFloat compile, then warm),
# at N = 400 (suite) and 2000 (gate), at 1 turn and the class's turns; and the eight 256-bit envX runs at N = 400 and
# the class's turns (their cost at 2000 is about 8 x the warm 256-bit run). The strong beams' route and the drawing
# kinds' seam of m_common.jl are installed (their 256-bit cost is the probe's: the Faddeeva series is not tuned).
# Run pinned (numactl --physcpubind=32-35 --membind=0) at --threads=4, the gate's worker setting.
include(joinpath(@__DIR__, "m_common.jl"))
install_strong_route()
install_draw_seam()

const MONLY = get(ENV, "M_ONLY", "")
const MTAG = get(ENV, "M_TAG", "m5")
const NS = (400, 2000)
insts = [i for i in all_instances() if i.group in ("kind", "regime") && (isempty(MONLY) || occursin(MONLY, i.label))]
println("M5: ", length(insts), " instances (kind ", count(i -> i.group == "kind", insts), ", regime ", count(i -> i.group == "regime", insts),
        "), threads ", Threads.nthreads(), ", gpu ", GPU_OK)
bases = Dict((T, n) => O._contract_default_initial_rep(n, T) for T in PRECISIONS, n in NS)
timed(f) = (t0 = time_ns(); r = f(); (r, (time_ns() - t0) / 1e9))
rows = Any[]
io = open("/tmp/claude-octopus-sn/M/out/$(MTAG).tsv", "w")
println(io, join(["label", "group", "T", "class_turns", "N", "turns", "t_cpu_cold", "t_cpu", "t_envT", "t_gpu_cold", "t_gpu",
                  "t_big_cold", "t_big", "t_envX", "note"], '\t'))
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
    first_cpu = true; first_gpu = true; first_big = true
    for n in NS, turns in unique([1, ct])
        base = bases[(T, n)]
        r = Dict{Symbol,Any}(:label => inst.label, :group => inst.group, :T => T, :ct => ct, :N => n, :turns => turns, :note => "")
        try
            _, t = timed(() -> tracked(el, CPU, base, turns))
            first_cpu ? (r[:t_cpu_cold] = t; first_cpu = false; (_, r[:t_cpu]) = timed(() -> tracked(el, CPU, base, turns))) :
                        (r[:t_cpu_cold] = missing; r[:t_cpu] = t)
            members = [perturbed(base, m) for m in 1:MEMBERS]
            _, r[:t_envT] = timed(() -> foreach(pb -> tracked(el, CPU, pb, turns), members))
            if GPU !== nothing
                with_gpu_lock() do
                    _, t = timed(() -> tracked(el, GPU, base, turns))
                    first_gpu ? (r[:t_gpu_cold] = t; first_gpu = false; (_, r[:t_gpu]) = timed(() -> tracked(el, GPU, base, turns))) :
                                (r[:t_gpu_cold] = missing; r[:t_gpu] = t)
                end
            end
            if big_el isa Exception
                r[:t_big_cold] = missing; r[:t_big] = missing; r[:t_envX] = missing
                r[:note] = "no 256-bit route: " * short(big_el)
            else
                DRAW_SHADOW[] = T
                try
                    bb = widen_rep(base, BigFloat)
                    _, t = timed(() -> tracked(big_el, CPU, bb, turns))
                    first_big ? (r[:t_big_cold] = t; first_big = false; (_, r[:t_big]) = timed(() -> tracked(big_el, CPU, bb, turns))) :
                                (r[:t_big_cold] = missing; r[:t_big] = t)
                    r[:t_envX] = (n == 400 && turns == ct) ?
                        timed(() -> foreach(pb -> tracked(big_el, CPU, widen_rep(pb, BigFloat), turns), members))[2] : missing
                finally
                    DRAW_SHADOW[] = nothing
                end
            end
        catch err
            r[:note] = "error: " * short(err)
        end
        push!(rows, r)
        g(k) = (v = get(r, k, missing); v === missing ? "-" : @sprintf("%.4f", v))
        println(io, join([inst.label, inst.group, string(T), string(ct), string(n), string(turns), g(:t_cpu_cold), g(:t_cpu), g(:t_envT),
                          g(:t_gpu_cold), g(:t_gpu), g(:t_big_cold), g(:t_big), g(:t_envX), r[:note]], '\t'))
        flush(io)
    end
    println(@sprintf("DONE | %-70s | %s | ct %d", first(inst.label, 70), T, ct)); flush(stdout)
end
close(io)
serialize("/tmp/claude-octopus-sn/M/out/$(MTAG)_rows.jls", rows)
println("M5 DONE: ", length(rows), " rows")

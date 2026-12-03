# Stage 6, plan 8.11 (b)-(d): the prepared route's steady cost on this host.
#   julia --project=. --threads=<1|4> result/api_migration_2026_12_01/stage6/perf6.jl <label>
# (b) @allocated execute! over two window lengths (the slope per turn) on the prepared route, the flat
#     program and the forced recompile route, on the 4-entry F16 ring and the 164-entry instrument line;
# (c) Base.cumulative_compile_time_ns() around the first window of each fixture;
# (d) Sys.maxrss() and Base.gc_live_bytes() every 100 turns over 3000 turns on the prepared route.
# Raw numbers printed; nothing is judged here (the record quotes them).
using Octopus, Printf
const O = Octopus
label = isempty(ARGS) ? "run" : ARGS[1]
const CPU = CPUThreadsExecutionPolicy(threads=Threads.nthreads())
println("label: ", label, "  head: ", strip(read(`git rev-parse --short HEAD`, String)), "  threads: ", Threads.nthreads())
@knob p6.E0 = 2.5e9
const REF = ReferenceParticle(:proton; E0=@knob_expr(p6.E0))
const E0_0 = 2.5e9
function ring(program; force=false, long=false)
    M = [1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0; 0 0 0 0 1.0 -20.0; 0 0 0 0 0 1.0]
    cav = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=REF)
    body = long ? ntuple(i -> isodd(i) ? DriftSpec(L=0.625) : ThinQuadrupoleSpec(k1l=1.0e-5), 160) : (DriftSpec(L=100.0),)
    quad = QuadrupoleSpec(; L=0.4, k1=force ? knob_expression("1.0e-3 + 0 * p6.E0") : 1.0e-3)
    return (body..., Linear6DSpec(matrix=M), quad, cav, ReferenceRamp(program; reference=REF, name="p6"))
end
beam(n=32) = (set_global_rng!(seed=123456789, method=:philox);
    Beam(n, CPU, Float64; reference=ReferenceParticle(:proton; E0=E0_0), npart=1.0e10, sigma=(1.0e-4, 5.0e-5, 1.0e-2), rng_id=61099))
linear(n) = [E0_0 + 1.0e5 * i for i in 0:n]
flat(n) = fill(E0_0, n + 1)

function window_alloc(task, turns)
    set_knob!("p6.E0", E0_0)
    b = beam()
    execute!(task, b; turns=2, start_turn=0)              # warm: the compile and the first plans
    set_knob!("p6.E0", E0_0)
    b = beam()
    return @allocated execute!(task, b; turns=turns, start_turn=0)   # a fresh beam at the program's start: the window starts there
end

println("\n(b) allocation slope: bytes per turn = (alloc(200) - alloc(100)) / 100, three repetitions")
for long in (false, true), (route, program, force) in (("prepared", linear(400), false), ("flat", flat(400), false), ("recompile", linear(400), true))
    task = TrackingTask(ring(program; force=force, long=long); policy=CPU, loss_report=false)
    audit = ExecutionAudit()
    set_knob!("p6.E0", E0_0)
    with_execution_audit(audit) do
        execute!(task, beam(); turns=3)
    end
    rr = only(r for r in execution_receipts(audit) if r.consumer === :reference_ramp).values
    rec = only(r for r in execution_receipts(audit) if r.consumer === :reference_ramp_recompiles).values
    for rep in 1:3
        a100 = window_alloc(task, 100)
        a200 = window_alloc(task, 200)
        @printf("  line=%s route=%s receipt_route=%s prepared=%d recompiles(3 turns)=%d rep=%d alloc100=%d alloc200=%d bytes/turn=%.1f\n",
                long ? "164-entry" : "4-entry", route, rr.route, rr.prepared_elements, rec.recompiles, rep, a100, a200, (a200 - a100) / 100)
    end
end

println("\n(c) compile time around the first window (a fresh task), seconds")
for long in (false, true), (route, program, force) in (("prepared", linear(50), false), ("recompile", linear(50), true))
    task = TrackingTask(ring(program; force=force, long=long); policy=CPU, loss_report=false)
    set_knob!("p6.E0", E0_0)
    b = beam()
    c0 = Base.cumulative_compile_time_ns()
    t0 = time_ns()
    execute!(task, b; turns=10)
    dt = (time_ns() - t0) / 1e9
    c1 = Base.cumulative_compile_time_ns()
    @printf("  line=%s route=%s first_window_wall_s=%.3f compile_s=%.3f (recompile_s=%.3f)\n",
            long ? "164-entry" : "4-entry", route, dt, (c1[1] - c0[1]) / 1e9, (c1[2] - c0[2]) / 1e9)
end

println("\n(d) memory over 3000 turns on the prepared route (windows of 100 turns): maxrss and gc_live_bytes")
for long in (false, true)
    task = TrackingTask(ring(linear(3000); long=long); policy=CPU, loss_report=false)
    set_knob!("p6.E0", E0_0)
    b = beam()
    execute!(task, b; turns=2, start_turn=0)
    set_knob!("p6.E0", E0_0)
    b = beam()
    GC.gc()
    rss = Int[]; live = Int[]
    for w in 1:30
        execute!(task, b; turns=100, start_turn=(w == 1 ? 0 : nothing))
        push!(rss, Sys.maxrss()); push!(live, Base.gc_live_bytes())
    end
    n = length(rss)
    x = collect(1:n) .* 100
    slope(y) = (n * sum(x .* y) - sum(x) * sum(y)) / (n * sum(x .^ 2) - sum(x)^2)
    @printf("  line=%s maxrss first=%d mid=%d last=%d slope_bytes_per_turn=%.1f ; gc_live first=%d mid=%d last=%d slope_bytes_per_turn=%.1f ; beam E0 end=%.6e knob=%.6e\n",
            long ? "164-entry" : "4-entry", rss[1], rss[n ÷ 2], rss[n], slope(rss), live[1], live[n ÷ 2], live[n], slope(live), b.reference.E0, knob_value("p6.E0"))
end
println("PERF6 DONE")

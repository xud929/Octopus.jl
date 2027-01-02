# The turn account. Arms share a process and rotate; the order is reversed every other round.
# ARGS: budget in seconds, precision, comma-separated arms
include("common.jl")
const BUDGET = parse(Float64, get(ARGS, 1, "200"))
const TT = get(ARGS, 2, "Float32") == "Float64" ? Float64 : Float32
const ARMS = split(get(ARGS, 3, "plain,stamped"), ",")
const TAG = get(ARGS, 4, "account")
const SPAN = parse(Int, get(ENV, "PIC_SPAN", "10"))
const CACHE = get(ENV, "PIC_CACHE", "true") == "true"
header()
struct Win; time::Float64; gc::Float64; bytes::Float64; ngc::Int; compile::Float64; turns::Vector{Float64}; pops::NTuple{6,Int}; end
function window(c, turns; counters=nothing)
    a0 = Base.gc_num()
    before = counters === nothing ? (0, 0, 0, 0, 0, 0) : counters()
    a = @timed execute!(c.task, c.bs...; turns)
    after = counters === nothing ? (0, 0, 0, 0, 0, 0) : counters()
    tt = turn_timings(c.task)
    @assert length(tt) == turns && all(b -> count_dead(b) == 0, c.bs)
    Win(a.time, a.gctime, a.bytes, Base.gc_num().pause - a0.pause, a.compile_time, tt, after .- before)
end
function show_window(round, arm, w)
    n = length(w.turns)
    p = w.pops
    @printf("window\t%d\t%s\twall %.3f\tturns %.3f\tmedian %.3f\tmin %.3f\tmax %.3f\tgc %.3f\tngc %.2f\tMB %.3f\tcompile %.3f\tpops %.1f\tpopgc %.2f\tpopgc_ms %.3f\tnewplans %.2f\tnewplan_ms %.3f\tpressuregc %.2f\tcachedGB %.2f\tload %s\n",
            round, arm, 1e3w.time / n, 1e3sum(w.turns) / n, 1e3median(w.turns), 1e3minimum(w.turns), 1e3maximum(w.turns),
            1e3w.gc / n, w.ngc / n, w.bytes / n / 1e6, w.compile, p[1] / n, p[2] / n, 1e-6p[3] / n, p[4] / n, 1e-6p[5] / n, p[6] / n, CUDA.cached_memory() / 1e9, loadavg())
    println("turns\t", round, "\t", arm, "\t", join((@sprintf("%.2f", 1e3t) for t in w.turns), ","))
    flush(stdout)
end
if "untouched" in ARMS
    c = context(TT; cache=CACHE)
    execute!(c.task, c.bs...; turns=PREP)
    for r in 1:4; show_window(-r, "untouched", window(c, SPAN)); end
end
include(get(ENV, "PIC_INSTALL", "install.jl"))
const P = Octopus
counters() = (P.POP_N[], P.POP_GC_N[], P.POP_GC_T[], P.POP_NEW_N[], P.POP_NEW_T[], CC_.PRESSURE_GC[])
function arm!(name)
    s = split(name, "+")
    P.ST_ON[] = false
    P.SW_RELEASE[] = "release" in s; P.SW_PERSIST[] = "persist" in s; P.SW_GROUP[] = "group" in s; P.SW_CAP[] = "cap" in s
    return "stamped" in s
end
# cost of one stamp
P.ST_ON[] = true; for _ in 1:10; P.st!(1); end
let t = time_ns(); for _ in 1:10_000; P.st!(1); end; println("# stamp ns ", (time_ns() - t) / 1e4); end
P.ST_I[] = 0; P.ST_ON[] = false
const RAW = open(joinpath(@__DIR__, TAG * "-stamps.tsv"), "w")
println(RAW, "window\tarm\twidth\tkey\tcount\tns\tgc_ns\tcollections\tbytes")
function stamped_window(c, name, r)
    P.ST_I[] = 0
    P.ST_ON[] = true
    P.st!(0)
    w = window(c, SPAN; counters)
    P.st!(0)
    P.ST_ON[] = false
    n = P.ST_I[]
    @assert n < P.ST_MAX
    K, T, G, C, B = P.ST_KEY, P.ST_T, P.ST_GC, P.ST_P, P.ST_B
    out_key = key_of("turn: outside the collision")
    rec = key_of("batch: pair records")
    kick = key_of("kick: pair submit")
    wait_ = key_of("kick: WAIT")
    # the width of a batch is the number of kicks before its wait
    width = zeros(Int, n); last = 1; kicks = 0
    for i in 2:n
        K[i] == kick && (kicks += 1)
        if K[i] == wait_
            j = i; while j > 1 && K[j] != rec; j -= 1; end
            width[j:i] .= kicks; kicks = 0
            i < n && K[i+1] == key_of("batch: memory query") && (width[i+1] = width[i])
        end
    end
    first_out = findfirst(==(out_key), view(K, 1:n))   # its interval also holds the setup of execute!
    acc = Dict{Tuple{Int,Int},Vector{Int}}()
    for i in 2:n
        k = i == first_out ? -1 : i == n ? -2 : Int(K[i])
        v = get!(() -> zeros(Int, 5), acc, (width[i], k))
        v .+= (1, T[i] - T[i-1], G[i] - G[i-1], C[i] - C[i-1], B[i] - B[i-1])
    end
    lab(k) = k == -1 ? "execute!: before the first collision" : k == -2 ? "execute!: after the last collision" : NAMES[k]
    for (q, v) in sort(collect(acc)); println(RAW, join((r, name, q[1], lab(q[2]), v...), '\t')); end
    total = (T[n] - T[1]) / 1e6; setup = (T[first_out] - T[first_out-1]) / 1e6; tail = (T[n] - T[n-1]) / 1e6
    @printf("account\t%d\t%s\tstamps %d\tsum_ms_per_turn %.3f\tsetup_ms %.3f\ttail_ms %.3f\trecorded_turns %.3f\twall %.3f\n", r, name, n,
            total / SPAN, setup, tail, 1e3sum(w.turns) / SPAN, 1e3w.time / SPAN)
    if r == 2   # one complete raw window
        open(joinpath(@__DIR__, TAG * "-" * name * "-raw.tsv"), "w") do io
            println(io, "key\tt_ns\tgc_ns\tcollections\tbytes")
            for i in 1:n; println(io, K[i] == 0 ? "start_or_end" : NAMES[K[i]], '\t', T[i] - T[1], '\t', G[i] - G[1], '\t', C[i] - C[1], '\t', B[i] - B[1]); end
        end
    end
    return w
end
const LIST = [String(a) for a in ARMS if a != "untouched"]
const CTX = Dict(a => context(TT; cache=CACHE) for a in LIST)
function go(r, a)
    st = arm!(a)
    w = st ? stamped_window(CTX[a], a, r) : window(CTX[a], SPAN; counters)
    show_window(r, a, w)
end
for a in LIST; arm!(a); execute!(CTX[a].task, CTX[a].bs...; turns=PREP); end
println("# ready after ", round(time() - T_START; digits=1), " s"); flush(stdout)
for r in 1:40
    time() - T_START > BUDGET && break
    for a in (isodd(r) ? LIST : reverse(LIST)); go(r, a); end
end
close(RAW)
if get(ENV, "PIC_GCOFF", "") != ""
    for a in split(ENV["PIC_GCOFF"], ",")
        arm!(a)
        GC.gc()
        prior = GC.enable(false)
        w = try window(CTX[a], 5; counters) finally GC.enable(prior) end
        show_window(0, a * "|gcoff", w)
        GC.gc()
    end
end
for a in LIST; println("state\t", a, "\t", join(digest(snap(CTX[a].bs)), ' ')); end
println("# end load ", loadavg(), " gpu ", gpu_clients(), " elapsed ", round(time() - T_START; digits=1))

# julia --startup-file=no --project=<revision> --threads=4 trace.jl
# Keep the historical sample size, RNG, turn window and precision. Observe
# every exit, then match against an uninstrumented line at every turn.
# Loss identities are exact. This instrument makes no rounding judgement.
using Octopus, SHA
import CUDA
const O = Octopus
const N = 2000
host(rep) = Phase6DRep((copy(Array(a)) for a in coordinate_arrays(rep))...)
dead(rep) = findall(.!reduce(.&, map(a -> isfinite.(a), coordinate_arrays(rep))))
digest(ids) = bytes2hex(sha256(join(ids, ",")))

struct ExitTrace <: O.AbstractBeamObserver
    slot::Int
    rows::Vector{Any}
end
function O.observe!(obs::ExitTrace, ctx::TrackingContext, rep)
    # The task clock starts at zero. The reader numbers passes from one.
    push!(obs.rows, (turn=ctx.turn + 1, slot=obs.slot, rep=host(rep)))
    return nothing
end

function runline(base, line, backend, watch, turns)
    rows = Any[]
    entries = Any[]
    for (i, s) in enumerate(line)
        push!(entries, s)
        watch && push!(entries, ScheduledObserver(ExitTrace(i, rows)))
    end
    rng = O._cross_backend_point_rng()
    rep = O._contract_rep_for_backend(base, backend)
    @assert isequal(coordinate_arrays(host(rep)), coordinate_arrays(base))
    task = TrackingTask(Tuple(entries); policy=O._contract_policy(backend), loss_report=false)
    O.set_global_rng!(; seed=rng.seed, method=rng.method)
    @assert O.global_rng_seed() == 123456789 && O.global_rng_method() == :philox
    for t in 1:turns
        execute!(task, rep; turns=1)
        watch || push!(rows, (turn=t, slot=length(line), rep=host(rep)))
    end
    @assert length(rows) == turns * (watch ? length(line) : 1)
    return rows, sum(loss_counts(loss_record(task)))
end

# Evaluate the physical domain from the incoming coordinates, independently
# of the exact drift and ellipse kernels. Both signs have a measured margin.
function trace(base, line, backend, turns)
    plain, stops = runline(base, line, backend, false, turns)
    rows, observed = runline(base, line, backend, true, turns)
    @assert [(r.turn, r.slot) for r in rows] == [(t, i) for t in 1:turns for i in eachindex(line)]
    prior = base
    lost = Int[]
    ids = Dict{Tuple{Int,Int},Vector{Int}}()
    logged = 0
    for (t, i, r) in rows
        gone = dead(r)
        @assert issubset(lost, gone)
        new = setdiff(gone, lost)
        a = coordinate_arrays(prior)
        kind = O.kind(line[i])
        if kind === :corrector || kind === :aperture
            incoming = setdiff(1:N, lost)
            if kind === :corrector
                margin = [(1 + Float64(a[6][j]))^2 - Float64(a[2][j])^2 - Float64(a[4][j])^2 for j in incoming]
            else
                p = O.params(line[i])
                @assert p[:shape] === :ellipse
                margin = [1 - (Float64(a[1][j])/p[:x_limit])^2 - (Float64(a[3][j])/p[:y_limit])^2 for j in incoming]
                logged += length(new)
            end
            @assert incoming[margin .< 0] == new
            @assert minimum(abs, margin) > 0
            if !isempty(new)
                ids[(t, i)] = new
                println(backend, " pass=", t, " slot=", i, " ", kind, " count=", length(new),
                        " first=", first(new), " in_first_16=", count(<=(16), new),
                        " nearest_zero=", minimum(abs, margin), " rejected=", extrema(filter(<(0), margin)))
            end
        else
            @assert isempty(new)
        end
        if i == length(line)
            @assert dead(plain[t].rep) == gone
            println(backend, " pass=", t, " lost=", length(gone), " mask=", digest(gone))
        end
        prior = r
        lost = gone
    end
    @assert observed == stops == logged
    @assert sum(length, values(ids)) == length(lost)
    println(backend, " recorded=", stops, " outside_aperture_record=", length(lost)-stops)
    flush(stdout)
    return (; ids, plain)
end

function compare(T, line, turns)
    base = O._contract_default_initial_rep(N, T)
    @assert all(a -> eltype(a) === T && length(a) == N, coordinate_arrays(base))
    initial = bytes2hex(sha256(reinterpret(UInt8, vcat(coordinate_arrays(base)...))))
    println("run ", T, " n=", N, " length=", length(line), " rng=", O._cross_backend_point_rng(),
            " initial=", initial)
    cpu = trace(base, line, CPUThreadsBackend, turns)
    gpu = trace(base, line, CUDABackend, turns)
    @assert cpu.ids == gpu.ids
    for t in 1:turns
        a, b = cpu.plain[t].rep, gpu.plain[t].rep
        @assert dead(a) == dead(b)
        # Isolate the NaN decisions by mapping every finite coordinate to zero.
        # Numerical agreement is tested separately by tracking_backend_consistency.
        for rep in (a, b), x in coordinate_arrays(rep)
            x[isfinite.(x)] .= zero(T)
        end
        m = O._contract_coordinate_metrics(a, b, 0.0, 0.0)
        @assert m[:lost_both_backends] == 6 * length(dead(a)) && m[:lost_one_backend] == 0
        @assert m[:compared_coordinates] == 6 * (N - length(dead(a))) && m[:passed_tolerance]
        j = first(setdiff(1:N, dead(a)))
        for x in coordinate_arrays(b)
            x[j] = T(NaN)
        end
        bad = O._contract_coordinate_metrics(a, b, 0.0, 0.0)
        @assert !bad[:passed_tolerance] && bad[:lost_one_backend] == 6
        println("matched ", T, " pass=", t, " NaN_coordinates=", m[:lost_both_backends],
                " compared=", m[:compared_coordinates], " injected=", j,
                " mismatch=", bad[:lost_one_backend], " pass=", bad[:passed_tolerance])
    end
    for ((t, i), ids) in sort(collect(cpu.ids); by=first)
        println("ids ", T, " ", t, " ", i, " ", join(ids, ","))
    end
end

@assert CUDA.functional()
println("Julia ", VERSION, " threads ", Threads.nthreads(), " ", CUDA.name(CUDA.device()))
for T in (Float64, Float32)
    compare(T, O._cross_backend_composed_line(T), 3)
    tight = ApertureSpec(shape=:ellipse, x_limit=7.0e-5, y_limit=5.6e-5)
    compare(T, (O._cross_backend_in_precision(tight, T),), 1)
end

# Reviewer R (simplification note review, 2026-12-11; tree 634d7d3). PROBE ONLY.
# Question: does the note's new metric (section 1, "The metric": ulps of the causal steady scale S_c(t), the largest
# |c| of the reference over the input and every turn up to t) together with C_A(P) = max(64, 16 sqrt(P)) still name
# the B items the policy keeps (section 4.1's table) and the lens rows the note makes X's red witnesses (section 2),
# all of which were measured in TODAY's metric (the scale at turn t alone)?
# Per instance (the regime table's rows, by label) and precision: CPU arm, CUDA arm (when a GPU is there, under the
# session's lock), the 256-bit reference and its 8 envX members, every turn 1..3 snapshotted (the triage's T4
# protocol); per coordinate both metrics; verdict X = d > C_A(P) max(envX, 1) in each metric, P = elements x t.
include("/tmp/claude-octopus-sn/M/probes/m_common.jl")
const MN = parse(Int, get(ENV, "R_N", "2000"))
const TURNS = 1:3
labels = [
    "thin lens k1l 100 then a 1 cm drift (R1-1)",
    "thin lens -100 with skew, then an exact +100 lens (R1-7)",
    "sbend quarter turn (F-162)",
    "sbend at the half-turn edge",
    "marker x_pitch",
    "marker y_pitch at the 1 mrad edge",
    "sextupole at x_offset 1 cm (R1-8)",
    "octupole at x and y offsets 1 cm (R1-8)",
    "solenoid at the 3.14 rad per step edge",
    "radiation damping in maps",
]
only_ = get(ENV, "R_ONLY", "")
isempty(only_) || (labels = [l for l in labels if occursin(only_, l)])

nel(el) = el isa Tuple ? length(el) : 1
CA(P) = max(64.0, 16.0 * sqrt(P))
fin(v) = isfinite(v)
"""per coordinate: (today, steady) ulps of arm from ref at turn t; scales from the reference snapshots."""
function two_metrics(arm, ref, base, refsnaps, t, ::Type{T}) where {T}
    out = Dict{Symbol,Tuple{Float64,Float64,Float64,Float64}}()
    for (k, c) in enumerate(COORDS)
        a = coordinate_arrays(arm)[k]; r = coordinate_arrays(ref)[k]
        dmax = 0.0; s_now = 0.0
        for i in eachindex(a)
            (isfinite(a[i]) && isfinite(r[i])) || continue
            dmax = max(dmax, Float64(abs(big(a[i]) - big(r[i]))))
            s_now = max(s_now, abs(Float64(r[i])))
        end
        s_st = maximum(abs(Float64(v)) for v in coordinate_arrays(base)[k] if isfinite(v); init=0.0)
        for s in 1:t
            rs = coordinate_arrays(refsnaps[s])[k]
            s_st = max(s_st, maximum(abs(Float64(v)) for v in rs if isfinite(v); init=0.0))
        end
        u(s) = s == 0 ? (dmax == 0 ? 0.0 : Inf) : dmax / Float64(eps(T(s)))
        out[c] = (u(s_now), u(s_st), s_now, s_st)
    end
    return out
end

function run_one(label, ::Type{T}, base) where {T}
    row = regime_row(T, label)
    el = row.element
    el isa O.AbstractTrackOp && return println("SKIP ", label, ": a runtime row")
    big_el = widen_big(el)
    n = nel(el)
    gs = GPU === nothing ? nothing : with_gpu_lock(() -> series(el, GPU, base, collect(TURNS)))
    cs = series(el, CPU, base, collect(TURNS))
    rs = series(big_el, CPU, widen_rep(base, BigFloat), collect(TURNS))
    members = [perturbed(base, m) for m in 1:MEMBERS]
    xs = [series(big_el, CPU, widen_rep(pb, BigFloat), collect(TURNS)) for pb in members]
    for t in TURNS
        P = n * t
        arms = gs === nothing ? (("CPU", cs),) : (("CPU", cs), ("CUDA", gs))
        envs = [two_metrics(x[t], rs[t], base, rs, t, T) for x in xs]
        envX_today = Dict(c => maximum(e[c][1] for e in envs) for c in COORDS)
        envX_steady = Dict(c => maximum(e[c][2] for e in envs) for c in COORDS)
        for (an, snaps) in arms
            d = two_metrics(snaps[t], rs[t], base, rs, t, T)
            # worst coordinate by ratio in each metric
            q_today = Dict(c => d[c][1] / (CA(P) * max(envX_today[c], 1.0)) for c in COORDS)
            q_steady = Dict(c => d[c][2] / (CA(P) * max(envX_steady[c], 1.0)) for c in COORDS)
            q64_today = Dict(c => d[c][1] / (64.0 * max(envX_today[c], 1.0)) for c in COORDS)
            ct = argmax(q_today); cs_ = argmax(q_steady)
            println(@sprintf("ROW | %s | %s | %s | t=%d | P=%d | today: %s %.4g ulps, envX %.3g, /C_A(P)max = %.3g (/64max = %.3g) %s | steady: %s %.4g ulps (scale now %.3e, steady %.3e), envX %.3g, /C_A(P)max = %.3g %s",
                label, T, an, t, P, ct, d[ct][1], envX_today[ct], q_today[ct], q64_today[ct], q_today[ct] > 1 ? "B" : "pass",
                cs_, d[cs_][2], d[cs_][3], d[cs_][4], envX_steady[cs_], q_steady[cs_], q_steady[cs_] > 1 ? "B" : "pass"))
        end
    end
    flush(stdout)
end

println("R metric witnesses: ", length(labels), " rows, N = ", MN, ", threads ", Threads.nthreads(), ", gpu ", GPU_OK)
bases = Dict(T => O._contract_default_initial_rep(MN, T) for T in PRECISIONS)
for l in labels, T in PRECISIONS
    try
        run_one(l, T, bases[T])
    catch err
        println("ERROR | ", l, " | ", T, " | ", short(err))
    end
end
println("R metric DONE")

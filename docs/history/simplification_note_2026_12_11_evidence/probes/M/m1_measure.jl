# M1 (b): the triage's class-turn measurement on every strong-beam instance with the 256-bit route of m_common.jl
# (tree 634d7d3). Per instance and precision: CPU (host erfcx) and CUDA (device Weideman N = 32) each against the
# 256-bit reference, envT, envX, CPU-CUDA, E, the reference's three checks (the triage's verify_reference!), the
# time of each piece; and two more CPU arms through the probe's Faddeeva switch: the device's Weideman form on the
# host (both backends one algorithm, the device's) and BBSCL's tabulated w (errf.cu GWERF). Classified by the
# triage's own `classify` (C_A = 64, X_C = 1024).
# Env: M_N (particles, default 2000 = gate), M_ONLY (label substring), M_TAG (output tag), M_SKIP_ENVX=1 (no envX).
include(joinpath(@__DIR__, "m_common.jl"))
install_faddeeva_switch()
install_strong_route()
bbscl_table(Float64); bbscl_table(Float32)

const MN = parse(Int, get(ENV, "M_N", "2000"))
const MONLY = get(ENV, "M_ONLY", "")
const MTAG = get(ENV, "M_TAG", "m1")
const SKIP_ENVX = get(ENV, "M_SKIP_ENVX", "") == "1"
is_strong(i) = occursin("strong", i.label) || occursin("strong", i.kind) || i.label == "the backend-consistency script's composed line"

function measure_m(inst, ::Type{T}, base) where {T}
    rec = Dict{Symbol,Any}(:label => inst.label, :group => inst.group, :kind => inst.kind, :T => T, :notes => String[],
                           :error => nothing, :N => length(base.x))
    el = try
        inst.build(T)
    catch err
        rec[:error] = "build: " * short(err); return rec
    end
    cls = O._tracked_rounding_class(el)
    ct = cls.turns
    rec[:turns] = ct; rec[:bound] = O._cross_backend_bound(cls, T); rec[:regime] = cls.regime; rec[:measured] = cls.measured
    # CUDA (under the triage's GPU lock when OCTOPUS_TRIAGE_GPU_LOCK is set)
    gpu = nothing
    if GPU !== nothing
        try
            gpu = with_gpu_lock() do
                tracked(el, GPU, base, ct)   # compile
                t0 = time(); g1 = tracked(el, GPU, base, ct); tg = time() - t0
                g2 = tracked(el, GPU, base, ct)
                (g1=g1, g2=g2, t=tg)
            end
        catch err
            rec[:error] = "CUDA: " * short(err); return rec
        end
    end
    FADDEEVA_MODE[] = :erfcx
    tracked(el, CPU, base, ct)   # compile
    t0 = time(); c1 = tracked(el, CPU, base, ct); rec[:t_cpu] = time() - t0
    c2 = tracked(el, CPU, base, ct)
    rec[:E_cpu] = !bitwise_all(O._cross_backend_agreement(c1, c2))
    rec[:draws] = !bitwise_all(O._cross_backend_agreement(c1, tracked(el, CPU, base, ct; seed=RNG_POINT.seed + 1)))
    rec[:E_gpu] = gpu === nothing ? missing : !bitwise_all(O._cross_backend_agreement(gpu.g1, gpu.g2))
    rec[:cc] = gpu === nothing ? missing : cc_ulps(O._cross_backend_agreement(c1, gpu.g1))
    rec[:t_gpu] = gpu === nothing ? missing : gpu.t
    # the two other CPU arms
    arms = Dict{Symbol,Any}()
    for mode in (:weideman, :bbscl)
        FADDEEVA_MODE[] = mode
        try
            arms[mode] = tracked(el, CPU, base, ct)
        catch err
            push!(rec[:notes], "CPU arm $(mode) failed: " * short(err))
        end
    end
    FADDEEVA_MODE[] = :erfcx
    # the 256-bit reference
    ref = nothing; big_el = nothing; rec[:ref] = :none
    w_stats_reset!()
    try
        big_el = inst.bigbuild(el, T)
        t0 = time()
        ref = tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
        rec[:t_ref] = time() - t0
        rec[:ref] = :big256
    catch err
        rec[:ref_reason] = short(err)
    end
    rec[:w_stats_ref] = w_stats()
    if ref !== nothing
        t0 = time(); verify_reference!(rec, big_el, base, ct); rec[:t_verify] = time() - t0
        rec[:d_cpu] = distance(c1, ref, base, T)
        gpu === nothing || (rec[:d_gpu] = distance(gpu.g1, ref, base, T))
        for (mode, a) in arms
            rec[Symbol(:d_cpu_, mode)] = distance(a, ref, base, T)
        end
        # survival: particles finite in the reference
        rec[:alive_ref] = count(i -> all(isfinite(a[i]) for a in coordinate_arrays(ref)), eachindex(ref.x))
    end
    members = [perturbed(base, m) for m in 1:MEMBERS]
    scale_ref = ref === nothing ? c1 : ref
    t0 = time()
    rec[:envT] = maxenv([distance(tracked(el, CPU, pb, ct), c1, base, T; scale_from=scale_ref) for pb in members])
    rec[:t_envT] = time() - t0
    rec[:envX] = nothing
    if ref !== nothing && !SKIP_ENVX
        t0 = time()
        rec[:envX] = try
            maxenv([distance(tracked(big_el, CPU, widen_rep(pb, BigFloat), ct), ref, base, T) for pb in members])
        catch err
            push!(rec[:notes], "envX failed: " * short(err)); nothing
        end
        rec[:t_envX] = time() - t0
    end
    return rec
end

nt_of(rec, key) = haskey(rec, key) ? nt_ulps(rec[key]) : nothing
function fit_text(rec, key)
    (haskey(rec, key) && rec[:envX] !== nothing) || return "-"
    d = nt_ulps(rec[key]); X = rec[:envX]
    q = maximum(getfield(d, c) / (C_A * max(getfield(X, c), 1.0)) for c in COORDS)
    w = nt_worst(d)
    return @sprintf("%s %s (%.3g x C_A max(envX,1))", fmt(w.ulps), w.coord, q)
end

function main_m1()
    insts = [i for i in all_instances() if is_strong(i) && (isempty(MONLY) || occursin(MONLY, i.label))]
    println("M1: ", length(insts), " strong-beam instances, N = ", MN, ", threads ", Threads.nthreads(), ", gpu ", GPU_OK, ", envX ", !SKIP_ENVX)
    bases = Dict(T => O._contract_default_initial_rep(MN, T) for T in PRECISIONS)
    recs = Any[]
    byk = Dict{Tuple{String,DataType},Any}()
    for inst in insts
        for T in PRECISIONS
            t0 = time()
            rec = measure_m(inst, T, bases[T])
            rec[:seconds] = time() - t0
            byk[(inst.label, T)] = rec
            push!(recs, rec)
        end
        for T in PRECISIONS
            rec = byk[(inst.label, T)]
            rec[:category], rec[:reason], rec[:flags] = classify(rec, byk[(inst.label, T === Float64 ? Float32 : Float64)])
            if rec[:error] !== nothing
                println("ROW | ", inst.label, " | ", T, " | ERROR ", rec[:error])
                continue
            end
            println(@sprintf("ROW | %s | %s | t=%d | bound=%s | cpu=%s | gpu=%s | cpuW=%s | cpuB=%s | cc=%s | envT=%s | envX=%s | %s | ref=%s %s | t_cpu=%.3f t_gpu=%s t_envT=%.2f t_ref=%s t_envX=%s t_verify=%s | w=%s | alive=%s | %s",
                inst.label, T, rec[:turns], something(rec[:bound], "-"), fit_text(rec, :d_cpu), fit_text(rec, :d_gpu),
                fit_text(rec, :d_cpu_weideman), fit_text(rec, :d_cpu_bbscl), nt_text(rec[:cc]), nt_text(rec[:envT]),
                nt_text(rec[:envX]), rec[:category], rec[:ref], get(rec, :ref_check, get(rec, :ref_reason, "")),
                rec[:t_cpu], rec[:t_gpu] === missing ? "-" : @sprintf("%.4f", rec[:t_gpu]), rec[:t_envT],
                haskey(rec, :t_ref) ? @sprintf("%.2f", rec[:t_ref]) : "-", haskey(rec, :t_envX) ? @sprintf("%.2f", rec[:t_envX]) : "-",
                haskey(rec, :t_verify) ? @sprintf("%.2f", rec[:t_verify]) : "-", rec[:w_stats_ref], get(rec, :alive_ref, "-"),
                rec[:reason]))
            flush(stdout)
        end
        serialize("/tmp/claude-octopus-sn/M/out/$(MTAG)_records.jls", recs)
    end
    println("M1 DONE: ", length(recs), " rows")
end
main_m1()

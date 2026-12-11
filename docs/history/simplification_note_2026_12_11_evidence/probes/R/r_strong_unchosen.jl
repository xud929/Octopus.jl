# Reviewer R (simplification note review, 2026-12-11; tree 634d7d3). PROBE ONLY.
# Re-runs unit M's strong-beam measurement (M/m1_measure.jl's `measure_m`, M/m_common.jl's three seams and its
# Faddeeva switch, unchanged) on instances unit M did NOT choose:
#  - near-round beams at eta 0.005 (between M's 0.002 and the 0.01 edge) and at eta 0.02, 0.05, 0.2 (beyond the
#    edge: where does the Float64 near-round B the note declares end? M measured nothing between 0.01 (1 + 1e-6)
#    and the elliptic family's eta 0.98);
#  - an elliptic beam 60 x 20 um (eta 0.8) and a flat beam 200 x 3 um (eta ~ 1).
# Per instance and precision: CPU (host erfcx), CUDA (device Weideman), CPU with Weideman, CPU with BBSCL, each
# against the verified 256-bit reference, envT, envX, CPU-CUDA (2000 particles, the class protocol, 3 turns).
include("/tmp/claude-octopus-sn/M/probes/m_common.jl")
install_faddeeva_switch()
install_strong_route()
bbscl_table(Float64); bbscl_table(Float32)
const MN = parse(Int, get(ENV, "R_N", "2000"))
const SKIP_ENVX = false
# measure_m, verbatim from M/m1_measure.jl (lines between `function measure_m` and its `end`)
let src = read("/tmp/claude-octopus-sn/M/probes/m1_measure.jl", String)
    a = first(findfirst("function measure_m(", src))
    b = first(findfirst("\nnt_of(rec, key)", src))
    include_string(Main, src[a:b])
    a = first(findfirst("function fit_text(", src))
    b = first(findfirst("\nfunction main_m1()", src))
    include_string(Main, src[a:b])
end

near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
insts = [
    Instance("R near round, eta 0.005", "R", "gaussian_strong_beam", P(near_round(0.005))),
    Instance("R near round, eta 0.02", "R", "gaussian_strong_beam", P(near_round(0.02))),
    Instance("R near round, eta 0.05", "R", "gaussian_strong_beam", P(near_round(0.05))),
    Instance("R near round, eta 0.2", "R", "gaussian_strong_beam", P(near_round(0.2))),
    Instance("R elliptic 60 x 20 um", "R", "gaussian_strong_beam",
             P(GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.5, 0.2),
                                                                         alpha=(0.0, 0.0), sigma=(60.0e-6, 20.0e-6))))),
    Instance("R flat 200 x 3 um", "R", "gaussian_strong_beam",
             P(GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(1.0, 0.05),
                                                                         alpha=(0.0, 0.0), sigma=(200.0e-6, 3.0e-6))))),
]
only_ = get(ENV, "R_ONLY", "")
isempty(only_) || (insts = [i for i in insts if occursin(only_, i.label)])
println("R strong: ", length(insts), " instances, N = ", MN, ", threads ", Threads.nthreads(), ", gpu ", GPU_OK)
bases = Dict(T => O._contract_default_initial_rep(MN, T) for T in PRECISIONS)
recs = Any[]
for inst in insts
    byk = Dict{DataType,Any}()
    for T in PRECISIONS
        t0 = time()
        rec = measure_m(inst, T, bases[T])
        rec[:seconds] = time() - t0
        byk[T] = rec
        push!(recs, rec)
    end
    for T in PRECISIONS
        rec = byk[T]
        rec[:category], rec[:reason], rec[:flags] = classify(rec, byk[T === Float64 ? Float32 : Float64])
        if rec[:error] !== nothing
            println("ROW | ", inst.label, " | ", T, " | ERROR ", rec[:error]); continue
        end
        println(@sprintf("ROW | %s | %s | t=%d | cpu=%s | gpu=%s | cpuW=%s | cpuB=%s | cc=%s | envT=%s | envX=%s | %s | ref=%s %s | w=%s | alive=%s | %.1f s",
            inst.label, T, rec[:turns], fit_text(rec, :d_cpu), fit_text(rec, :d_gpu), fit_text(rec, :d_cpu_weideman),
            fit_text(rec, :d_cpu_bbscl), nt_text(rec[:cc]), nt_text(rec[:envT]), nt_text(rec[:envX]), rec[:category],
            rec[:ref], get(rec, :ref_check, get(rec, :ref_reason, "")), rec[:w_stats_ref], get(rec, :alive_ref, "-"),
            rec[:seconds]))
        flush(stdout)
    end
    serialize("/tmp/claude-octopus-sn/R/out/r_strong_unchosen_records.jls", recs)
end
println("R strong DONE")

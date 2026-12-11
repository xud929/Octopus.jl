# Reviewer R (simplification note review, 2026-12-11; tree 634d7d3). PROBE ONLY. CPU arm only.
# The note's per-pass rule (section 5): X's bound C_A(P) = max(64, 16 sqrt(P)) max(envX, 1) in the causal steady
# scale, P = element SPECS x turns (a sliced element counted once). Unit M fitted k on case L (nst = 1, order 2
# magnets) at 4/8/16/32 cells. Here, on instances M did not choose:
#  (A) case L at 64 cells (641 elements), turns 1..3;
#  (B) case L with every magnet sliced, nst = 8, integrator order 4 (the same P, many more roundings per pass), at
#      8 and 16 cells, turns 1..3.
# Every turn snapshotted, so the causal steady scale is exact (N's re-reading had 1/3/10/20 only). The reference of a
# Float32 run: the Float32-rounded parameters widened (the note's proposal, M's `rounded_spec`). Per point: the CPU
# arm's distance in the steady scale, envX in it, need k = d / (sqrt(P) max(envX, 1)) against 16.
ENV["M_REF"] = "f32params"
include("/tmp/claude-octopus-sn/M/probes/m_common.jl")
let src = read("/tmp/claude-octopus-sn/M/probes/m4_case_l.jl", String)
    a = first(findfirst("const REFMODE", src))
    b = first(findfirst("\nfunction case_l(", src))
    include_string(Main, src[a:b])
end
const MN = parse(Int, get(ENV, "R_N", "2000"))
const TURNS = 1:3

function case_l_var(::Type{T}, ncell::Int; nst::Int=1, order::Int=2) where {T}
    P_(s) = O._cross_backend_in_precision(s, T)
    beta0, _ = reference_beta_gamma(275.0e9, PMASS_EV)
    angle = 2pi / 16
    qf = P_(QuadrupoleSpec(; L=0.5, k1=0.36, nst=nst, integrator_order=order, fringe=:none))
    qd = P_(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=nst, integrator_order=order, fringe=:none))
    sf = P_(SextupoleSpec(; L=0.2, k2=1.0, nst=nst, integrator_order=order, fringe=:none))
    sd = P_(SextupoleSpec(; L=0.2, k2=-2.0, nst=nst, integrator_order=order, fringe=:none))
    d18, d20 = P_(DriftSpec(; L=1.8)), P_(DriftSpec(; L=2.0))
    bend = P_(SBendSpec(; L=3.0, angle=angle, nst=nst, integrator_order=order, bend_fringe=true, fringe=:none))
    rf = P_(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV,
                             charge=1, phase=0.0))
    return (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 10 * ncell)...)
end

function steady_d(arm, ref, base, refsnaps, t, ::Type{T}) where {T}
    out = Dict{Symbol,Float64}()
    for (k, c) in enumerate(COORDS)
        a = coordinate_arrays(arm)[k]; r = coordinate_arrays(ref)[k]
        dmax = 0.0; s_now = 0.0
        for i in eachindex(a)
            (isfinite(a[i]) && isfinite(r[i])) || continue
            dmax = max(dmax, Float64(abs(big(a[i]) - big(r[i]))))
        end
        s = maximum(abs(Float64(v)) for v in coordinate_arrays(base)[k] if isfinite(v); init=0.0)
        for u in 1:t
            s = max(s, maximum(abs(Float64(v)) for v in coordinate_arrays(refsnaps[u])[k] if isfinite(v); init=0.0))
        end
        out[c] = s == 0 ? (dmax == 0 ? 0.0 : Inf) : dmax / Float64(eps(T(s)))
    end
    return out
end
alive(rep) = count(i -> all(isfinite(a[i]) for a in coordinate_arrays(rep)), eachindex(rep.x))

function run_var(name, ::Type{T}, ncell, nst, order, base) where {T}
    el = case_l_var(T, ncell; nst=nst, order=order)
    n = length(el)
    t0 = time()
    cs = series(el, CPU, base, collect(TURNS))
    big_el = big_of(el, T)
    rs = series(big_el, CPU, widen_rep(base, BigFloat), collect(TURNS))
    tref = time() - t0
    xs = [series(big_el, CPU, widen_rep(perturbed(base, m), BigFloat), collect(TURNS)) for m in 1:MEMBERS]
    for t in TURNS
        P = n * t
        d = steady_d(cs[t], rs[t], base, rs, t, T)
        env = Dict(c => maximum(steady_d(x[t], rs[t], base, rs, t, T)[c] for x in xs) for c in COORDS)
        need = Dict(c => d[c] / (sqrt(P) * max(env[c], 1.0)) for c in COORDS)
        cw = argmax(need)
        bound = max(64.0, 16 * sqrt(P)) * max(env[cw], 1.0)
        println(@sprintf("ROW | %s | %s | cells %d | nst %d | order %d | elements %d | t=%d | P=%d | alive %d/%d | worst %s: d %.4g ulps (steady), envX %.3g, need k %.3g, C_A(P)max %.4g -> %s | all coords d: %s | envX: %s",
            name, T, ncell, nst, order, n, t, P, alive(rs[t]), alive(cs[t]), cw, d[cw], env[cw], need[cw], bound,
            d[cw] > bound ? "RED" : "pass",
            join((@sprintf("%s=%.3g", c, d[c]) for c in COORDS), " "), join((@sprintf("%s=%.3g", c, env[c]) for c in COORDS), " ")))
    end
    println(@sprintf("TIME | %s | %s | %.1f s (cpu + ref), total %.1f s", name, T, tref, time() - t0))
    flush(stdout)
end

println("R case L: N = ", MN, ", threads ", Threads.nthreads(), ", reference ", REFMODE)
which = get(ENV, "R_WHICH", "A,B")
for T in PRECISIONS
    base = O._contract_default_initial_rep(MN, T)
    occursin("A", which) && run_var("A: case L 64 cells", T, 64, 1, 2, base)
    if occursin("B", which)
        run_var("B: case L sliced", T, 8, 8, 4, base)
        run_var("B: case L sliced", T, 16, 8, 4, base)
    end
end
println("R case L DONE")

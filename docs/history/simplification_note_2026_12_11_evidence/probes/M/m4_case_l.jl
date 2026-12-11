# M4: case L's accumulation per element pass (tree 634d7d3). Case L is the BBSCL ring of `_cuda_split_point_lines`
# (src/contracts/Contracts.jl:2871-2882): one thin RF cavity then `ncell` FODO-with-bends cells of 10 elements
# (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20; bends of 2pi/16 rad). Here the line is built by the same recipe at
# ncell = M_CELLS (default 4, 8, 16, 32) with the cell AND the cavity held identical (the cavity's frequency is the
# 8-cell ring's, h = 320 on 120 m, at every length), so a longer line is more of the same elements; the 8-cell build
# is checked bitwise against `_cuda_split_point_lines(T)`'s case L. Per length and precision: the triage's T4
# protocol (one `execute!` of one turn after another on one task, snapshots at 1, 3, 10, 20 turns) on the first
# M_N particles (default 2000, the gate's count) of `_contract_default_initial_rep`, for CPU, CUDA, the 256-bit
# reference, eight perturbed CPU runs (envT) and the same eight tracked in 256 bits (envX). Distances in ulps of the
# coordinate's scale in T (the triage's `distance`).
include(joinpath(@__DIR__, "m_common.jl"))

const MN = parse(Int, get(ENV, "M_N", "2000"))
const CELLS = parse.(Int, split(get(ENV, "M_CELLS", "4,8,16,32"), ","))
const TURNS = [1, 3, 10, 20]
const MTAG = get(ENV, "M_TAG", "m4")
const PRECS = get(ENV, "M_PREC", "") == "" ? PRECISIONS : (get(ENV, "M_PREC", "") == "Float64" ? (Float64,) : (Float32,))
# M_REF=f32params: the 256-bit reference of a Float32 run is built from the Float32-ROUNDED parameters (every stored
# floating-point parameter replaced by Float64(Float32(v)), then widened), so the distance holds the arithmetic's
# rounding only; default (literal): the triage's convention, `_cross_backend_in_precision(el, BigFloat)`, which keeps
# the spec's Float64 literals (m3_f32_params.jl: on case L the two references are 29.5 ulps of px's scale apart at 3
# turns and 120 at 20 in Float32).
const REFMODE = get(ENV, "M_REF", "literal")
r32(v::AbstractFloat) = Float64(Float32(v))
r32(v::Tuple) = map(r32, v)
r32(v::AbstractVector{<:AbstractFloat}) = map(r32, v)
r32(v) = v
function rounded_spec(el)
    el isa Tuple && return map(rounded_spec, el)
    K = typeof(el).parameters[1]
    p = Dict{Symbol,Any}(k => (k === :numeric_type ? v : r32(v)) for (k, v) in getfield(el, :params))
    return O._cross_backend_in_precision(ElementSpec{K}(p), BigFloat)
end
big_of(el, ::Type{T}) where {T} = (REFMODE == "f32params" && T === Float32) ? rounded_spec(el) : widen_big(el)

function case_l(::Type{T}, ncell::Int) where {T}
    P(s) = O._cross_backend_in_precision(s, T)
    beta0, _ = reference_beta_gamma(275.0e9, PMASS_EV)
    angle = 2pi / 16
    qf = P(QuadrupoleSpec(; L=0.5, k1=0.36, nst=1, integrator_order=2, fringe=:none))
    qd = P(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=1, integrator_order=2, fringe=:none))
    sf = P(SextupoleSpec(; L=0.2, k2=1.0, nst=1, integrator_order=2, fringe=:none))
    sd = P(SextupoleSpec(; L=0.2, k2=-2.0, nst=1, integrator_order=2, fringe=:none))
    d18, d20 = P(DriftSpec(; L=1.8)), P(DriftSpec(; L=2.0))
    bend = P(SBendSpec(; L=3.0, angle=angle, nst=1, integrator_order=2, bend_fringe=true, fringe=:none))
    rf = P(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV,
                            charge=1, phase=0.0))
    return (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 10 * ncell)...)
end

function check_against_contracts()
    for T in PRECISIONS
        mine = case_l(T, 8)
        theirs = only(l for (n, l) in O._cuda_split_point_lines(T) if n == "BBSCL case L, 8 cells")
        base = O._contract_default_initial_rep(64, T)
        a = tracked(mine, CPU, base, 3)
        b = tracked(theirs, CPU, base, 3)
        ok = bitwise_all(O._cross_backend_agreement(a, b))
        println("check: the 8-cell build against _cuda_split_point_lines(", T, ") case L, 64 particles, 3 turns: ",
                ok ? "bitwise" : "DIFFERS")
        ok || error("the case-L recipe differs from the contracts' case L")
    end
end

alive(rep) = count(i -> all(isfinite(a[i]) for a in coordinate_arrays(rep)), eachindex(rep.x))

function measure_len(ncell, ::Type{T}, base) where {T}
    el = case_l(T, ncell)
    nel = length(el)
    out = Dict{Symbol,Any}(:ncell => ncell, :T => T, :elements => nel, :N => length(base.x))
    t0 = time()
    gs = with_gpu_lock() do
        series(el, GPU, base, TURNS)
    end
    out[:t_gpu] = time() - t0
    t0 = time(); cs = series(el, CPU, base, TURNS); out[:t_cpu] = time() - t0
    cs2 = series(el, CPU, base, TURNS)
    out[:E_cpu] = any(!bitwise_all(O._cross_backend_agreement(cs[t], cs2[t])) for t in TURNS)
    big_el = big_of(el, T)
    t0 = time(); rs = series(big_el, CPU, widen_rep(base, BigFloat), TURNS); out[:t_ref] = time() - t0
    members = [perturbed(base, m) for m in 1:MEMBERS]
    t0 = time(); envT_s = [series(el, CPU, pb, TURNS) for pb in members]; out[:t_envT] = time() - t0
    t0 = time(); envX_s = [series(big_el, CPU, widen_rep(pb, BigFloat), TURNS) for pb in members]; out[:t_envX] = time() - t0
    rows = Dict{Int,Any}()
    for t in TURNS
        r = Dict{Symbol,Any}()
        r[:d_cpu] = nt_ulps(distance(cs[t], rs[t], base, T))
        r[:d_gpu] = nt_ulps(distance(gs[t], rs[t], base, T))
        r[:cc] = cc_ulps(O._cross_backend_agreement(cs[t], gs[t]))
        r[:envT] = maxenv([distance(m[t], cs[t], base, T; scale_from=rs[t]) for m in envT_s])
        r[:envX] = maxenv([distance(m[t], rs[t], base, T) for m in envX_s])
        r[:alive_ref] = alive(rs[t]); r[:alive_cpu] = alive(cs[t]); r[:alive_gpu] = alive(gs[t])
        r[:scale] = (; (c => getfield(distance(cs[t], rs[t], base, T), c).scale for c in COORDS)...)
        rows[t] = r
    end
    out[:rows] = rows
    return out
end

function main_m4()
    println("M4: case L at cells ", CELLS, ", turns ", TURNS, ", N = ", MN, ", threads ", Threads.nthreads(), ", precisions ", PRECS, ", reference ", REFMODE)
    check_against_contracts()
    results = Any[]
    for T in PRECS
        base = O._contract_default_initial_rep(MN, T)
        for nc in CELLS
            t0 = time()
            r = measure_len(nc, T, base)
            r[:seconds] = time() - t0
            push!(results, r)
            for t in TURNS
                row = r[:rows][t]
                passes = r[:elements] * t
                println(@sprintf("ROW | %s | cells %d | elements %d | turns %d | passes %d | alive %d/%d/%d | cpu %s | gpu %s | cc %s | envT %s | envX %s | C_A max(envX,1) worst-coord %s",
                    T, nc, r[:elements], t, passes, row[:alive_ref], row[:alive_cpu], row[:alive_gpu],
                    join((@sprintf("%s=%.4g", c, getfield(row[:d_cpu], c)) for c in COORDS), " "),
                    join((@sprintf("%s=%.4g", c, getfield(row[:d_gpu], c)) for c in COORDS), " "),
                    join((@sprintf("%s=%.4g", c, getfield(row[:cc], c)) for c in COORDS), " "),
                    join((@sprintf("%s=%.4g", c, getfield(row[:envT], c)) for c in COORDS), " "),
                    join((@sprintf("%s=%.4g", c, getfield(row[:envX], c)) for c in COORDS), " "),
                    fmt(C_A * max(nt_worst(row[:envX]).ulps, 1.0))))
            end
            println(@sprintf("TIME | %s | cells %d | t_cpu %.2f t_gpu %.2f t_ref %.1f t_envT %.2f t_envX %.1f total %.1f s",
                             T, nc, r[:t_cpu], r[:t_gpu], r[:t_ref], r[:t_envT], r[:t_envX], r[:seconds]))
            flush(stdout)
            serialize("/tmp/claude-octopus-sn/M/out/$(MTAG)_results.jls", results)
        end
    end
    println("M4 DONE")
end
main_m4()

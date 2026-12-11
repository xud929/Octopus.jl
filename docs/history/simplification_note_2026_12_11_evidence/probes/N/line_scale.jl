# Measures (author N, the simplification note's fix pass, 2026-12-11; tree 634d7d3; CPU only, no timing claim):
# whether X's per-pass rule holds on lines when the scale is sampled at every ELEMENT boundary of the 256-bit
# reference instead of at turn ends only (review lead R-4: the sliced or order-4 case L goes red under
# C_A(P) = max(64, 16 sqrt(P)) in the turn-end steady scale, the jumps falling where a coordinate is small at the
# line's end against its values inside the line; lead R-1: the lens rows). Per line and precision, at turns 1..3:
#   d_c(t)        the CPU arm's largest |arm - reference| over the particles finite on both, at the end of turn t;
#   S_turn_c(t)   max |c| of the reference over the input and every turn end up to t (the note's causal steady scale);
#   S_elem_c(t)   max |c| of the reference over the input and every element boundary up to t (the candidate);
#   ulps of each, and the k each needs, k = d / sqrt(P) with max(envX, 1) taken as 1 (envX NOT run: in a larger
#   scale envX only shrinks, so 1 is the strict floor; a line whose envX exceeds 1 there gets more room, not less),
#   for P counted two ways: element specs x t (the note's) and integration kicks x t (a magnet nst x (1 at order 2,
#   3 at order 4) kicks, every other element 1; the kinds' defaults read as nst 1, order 2 where a spec omits them).
# The distances are taken against the triage's line-run 256-bit reference (`series` of the whole line, one turn after
# another). The element-boundary scale is sampled by a second, element-by-element pass of the 256-bit line in each
# turn, started from the line-run reference's state at the turn's start (each element tracked alone, the triage's
# `series` with one turn): a single-element task is not the line's task (the first attempt, kept as
# line_scale_first_attempt.out, tracked the whole reference element by element and drifted in z on case L, whose RF
# cavity's task-level timing differs; on the lens rows and the lattice cells it was bitwise the line run), so it is
# used for the scale only, where a drift of that size (1e-6 m on a z of 2e-2) does not show.
# The Float32 reference is built from the Float32-rounded parameters (M_REF=f32params, unit M's `rounded_spec`), as
# the note proposes. Lines: the regime rows R1-1 and R1-7; case L (unit M's recipe) at 16 cells with nst 1 / order 2,
# nst 1 / order 4, nst 8 / order 4, and at 8 cells with nst 8 / order 4 (the case L variants built by reviewer R's
# `case_l_var`, read from R's probe file); the six lattice cells of the regime table.
# Run (from the repository root; pinned as the brief asks, though nothing here is timed):
#   numactl --physcpubind=40-47 --membind=0 result/simplification_note_2026_12_11/bin/jl-N --project=. --threads=8 \
#       /tmp/claude-octopus-sn/N/probes/line_scale.jl > /tmp/claude-octopus-sn/N/probes/line_scale.out 2>&1
ENV["M_REF"] = "f32params"
include("/tmp/claude-octopus-sn/M/probes/m_common.jl")
let src = read("/tmp/claude-octopus-sn/M/probes/m4_case_l.jl", String)
    a = first(findfirst("const REFMODE", src)); b = first(findfirst("\nfunction case_l(", src))
    include_string(Main, src[a:b])
end
let src = read("/tmp/claude-octopus-sn/R/probes/r_caseL_unchosen.jl", String)
    a = first(findfirst("function case_l_var(", src)); b = first(findfirst("\nfunction steady_d(", src))
    include_string(Main, src[a:b])
end
const NP = parse(Int, get(ENV, "N_N", "2000"))
const TURNS = 1:3

function kicks(spec)
    p = getfield(spec, :params)
    K = typeof(spec).parameters[1]
    K in (:drift, :marker) && return 1
    nst = Int(get(p, :nst, 1)); ord = Int(get(p, :integrator_order, 2))
    return max(1, nst * (ord == 4 ? 3 : 1))
end
maxabs(rep, k) = maximum((abs(Float64(v)) for v in coordinate_arrays(rep)[k] if isfinite(v)); init=0.0)
function dist(arm, ref, k)
    a = coordinate_arrays(arm)[k]; r = coordinate_arrays(ref)[k]
    d = 0.0
    for i in eachindex(a)
        (isfinite(a[i]) && isfinite(r[i])) || continue
        d = max(d, Float64(abs(big(a[i]) - r[i])))
    end
    d
end
ulps(d, s, ::Type{T}) where {T} = s == 0 ? (d == 0 ? 0.0 : Inf) : d / Float64(eps(T(s)))

function run_line(name, el, ::Type{T}, base; check=false) where {T}
    el = el isa Tuple ? el : (el,)
    big_el = big_of(el, T)
    n = length(el)
    nk = sum(kicks, el)
    cs = series(el, CPU, base, collect(TURNS))
    rs = series(big_el, CPU, widen_rep(base, BigFloat), collect(TURNS))
    s_turn = [maxabs(base, k) for k in 1:6]; s_elem = copy(s_turn)
    snaps = rs; sturns = Vector{Vector{Float64}}(); selems = Vector{Vector{Float64}}()
    for t in TURNS
        st = t == 1 ? widen_rep(base, BigFloat) : rs[t - 1]
        for e in big_el
            st = series((e,), CPU, st, [1])[1]
            for k in 1:6
                s_elem[k] = max(s_elem[k], maxabs(st, k))
            end
        end
        for k in 1:6
            s_turn[k] = max(s_turn[k], maxabs(rs[t], k))
            s_elem[k] = max(s_elem[k], s_turn[k])
        end
        push!(sturns, copy(s_turn)); push!(selems, copy(s_elem))
    end
    if check
        same = all(k -> isequal(coordinate_arrays(rs[1])[k], coordinate_arrays(series(big_el, CPU, widen_rep(base, BigFloat), [1])[1])[k]), 1:6)
        println("CHECK | ", name, " | ", T, " | the line-run reference repeats bitwise: ", same ? "yes" : "NO")
    end
    for t in TURNS
        Ps = n * t; Pk = nk * t
        best = nothing
        for (k, c) in enumerate(COORDS)
            d = dist(cs[t], snaps[t], k)
            ut = ulps(d, sturns[t][k], T); ue = ulps(d, selems[t][k], T)
            row = (c=c, ut=ut, ue=ue, st=sturns[t][k], se=selems[t][k])
            (best === nothing || ue / max(64, 16 * sqrt(Ps)) > best.ue / max(64, 16 * sqrt(Ps))) && (best = row)
        end
        worst_turn = maximum(ulps(dist(cs[t], snaps[t], k), sturns[t][k], T) for k in 1:6)
        println(@sprintf("ROW | %-44s | %s | t=%d | specs %4d kicks %5d | turn-end scale: worst %7.4g ulps, k(specs) %6.3g | element scale: %-2s %7.4g ulps (scale %.3e against %.3e at turn ends), k(specs) %6.3g, k(kicks) %6.3g, /C_A(P_specs) %.3g",
                         name, T, t, Ps, Pk, worst_turn, worst_turn / sqrt(Ps), best.c, best.ue, best.se, best.st,
                         best.ue / sqrt(Ps), best.ue / sqrt(Pk), best.ue / max(64, 16 * sqrt(Ps))))
    end
    flush(stdout)
end

println("# N line scale: N = ", NP, ", threads ", Threads.nthreads(), ", Float32 reference ", REFMODE)
for T in (Float64, Float32)
    base = O._contract_default_initial_rep(NP, T)
    for label in ("thin lens k1l 100 then a 1 cm drift (R1-1)", "thin lens -100 with skew, then an exact +100 lens (R1-7)")
        run_line(label, regime_row(T, label).element, T, base; check=true)
    end
    for cell in ("lattice cell FODO", "lattice cell FODO+sext", "lattice cell DBA", "lattice cell DBA+sext",
                 "lattice cell TBA", "lattice cell TBA+sext")
        run_line(cell, regime_row(T, cell).element, T, base; check=(cell == "lattice cell DBA"))
    end
    run_line("case L 8 cells nst 8 order 4", case_l_var(T, 8; nst=8, order=4), T, base; check=true)
    for (nst, ord) in ((1, 2), (1, 4), (8, 4))
        run_line("case L 16 cells nst $(nst) order $(ord)", case_l_var(T, 16; nst=nst, order=ord), T, base)
    end
end
println("DONE")

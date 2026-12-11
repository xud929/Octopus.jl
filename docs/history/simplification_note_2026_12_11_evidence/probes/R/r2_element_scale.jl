# Reviewer R, second pass (2026-12-11; tree 634d7d3). PROBE ONLY. CPU arm.
# The revised note's metric: ulps, in T, of S_c(t) = the largest |c| of the 256-bit reference over the input and every
# ELEMENT boundary up to turn t; X's bound C_A(P) = max(64, 16 sqrt(P)) max(envX, 1), P = element specs x turns.
# Re-read on lines the author's `N/line_scale.jl` did not run:
#  (A) case L at 32 cells, every magnet nst 8, order 4 (321 specs);
#  (B) case L at 32 cells, nst 1, order 4;
#  (C) the lattice cell "DBA+sext" (nst 4, order 4) repeated 16 times (160 specs), another order-4 family;
#  (L) the lens rows R1-1, R1-7 (the note's claim: A in this metric), my own code.
# Coded independently of N's probe (same sampling method, stated): the element-boundary scale is sampled by tracking
# the 256-bit line element by element within each turn, started from the line-run reference's state at the turn's
# start (a single-element task is not the line's task: N's first attempt drifted in z over many turns; restarting at
# each turn bounds that to one turn, and the scale enters only through eps(T(scale)), a binade). The distances are
# against the line-run reference (`series` of the whole line). envX: run here (8 members, 256 bits, the line run) for
# (A) at t = 1 and for the lens rows, in the element-boundary scale; elsewhere taken as 1 (the author's floor).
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
const TURNS = 1:3
const NP = parse(Int, get(ENV, "R_N", "2000"))
amax(rep, k) = maximum((abs(Float64(v)) for v in coordinate_arrays(rep)[k] if isfinite(v)); init=0.0)
function dmax(arm, ref, k)
    a = coordinate_arrays(arm)[k]; r = coordinate_arrays(ref)[k]; d = 0.0
    for i in eachindex(a)
        (isfinite(a[i]) && isfinite(r[i])) && (d = max(d, Float64(abs(big(a[i]) - big(r[i])))))
    end
    d
end
u(d, s, ::Type{T}) where {T} = s == 0 ? (d == 0 ? 0.0 : Inf) : d / Float64(eps(T(s)))

"""Element-boundary and turn-end scales of the 256-bit line `bl` from `inp` (BigFloat), turns 1..3, and the line-run
snapshots."""
function scales(bl, inp)
    rs = series(bl, CPU, inp, collect(TURNS))
    se = [amax(inp, k) for k in 1:6]; st = copy(se)
    SE = Dict{Int,Vector{Float64}}(); ST = Dict{Int,Vector{Float64}}()
    for t in TURNS
        s = t == 1 ? inp : rs[t - 1]
        for e in bl
            s = series((e,), CPU, s, [1])[1]
            for k in 1:6
                se[k] = max(se[k], amax(s, k))
            end
        end
        for k in 1:6
            st[k] = max(st[k], amax(rs[t], k)); se[k] = max(se[k], st[k])
        end
        SE[t] = copy(se); ST[t] = copy(st)
    end
    return rs, SE, ST
end

function run(name, el, ::Type{T}, base; envx_turns=Int[]) where {T}
    el = el isa Tuple ? el : (el,)
    bl = big_of(el, T)
    n = length(el)
    t0 = time()
    cs = series(el, CPU, base, collect(TURNS))
    rs, SE, ST = scales(bl, widen_rep(base, BigFloat))
    env = Dict{Int,Vector{Float64}}()
    if !isempty(envx_turns)
        ms = [series(bl, CPU, widen_rep(perturbed(base, m), BigFloat), envx_turns) for m in 1:MEMBERS]
        for t in envx_turns
            env[t] = [maximum(u(dmax(ms[m][t], rs[t], k), SE[t][k], T) for m in 1:MEMBERS) for k in 1:6]
        end
    end
    for t in TURNS
        P = n * t; CA = max(64.0, 16 * sqrt(P))
        de = [u(dmax(cs[t], rs[t], k), SE[t][k], T) for k in 1:6]
        dt = [u(dmax(cs[t], rs[t], k), ST[t][k], T) for k in 1:6]
        ex = haskey(env, t) ? env[t] : ones(6)
        q = [de[k] / (CA * max(ex[k], 1.0)) for k in 1:6]
        kw = argmax(q)
        println(@sprintf("ROW | %-40s | %s | t=%d | P=%4d | element scale: worst %s %.4g ulps (scale %.3e; turn-end %.3e), envX %s, need k %.3g, /C_A(P)max(envX,1) %.3g -> %s | turn-end scale worst %.4g ulps | all (element scale): %s",
            name, T, t, P, COORDS[kw], de[kw], SE[t][kw], ST[t][kw], haskey(env, t) ? @sprintf("%.3g", ex[kw]) : "1 (floor)",
            de[kw] / (sqrt(P) * max(ex[kw], 1.0)), q[kw], q[kw] > 1 ? "RED" : "pass", maximum(dt),
            join((@sprintf("%s=%.3g", COORDS[k], de[k]) for k in 1:6), " ")))
    end
    println(@sprintf("TIME | %s | %s | %.1f s", name, T, time() - t0)); flush(stdout)
end

println("R2 element-boundary scale: N = ", NP, ", threads ", Threads.nthreads(), ", Float32 reference ", REFMODE)
which = get(ENV, "R_WHICH", "L,A,B,C")
for T in PRECISIONS
    base = O._contract_default_initial_rep(NP, T)
    if occursin("L", which)
        for label in ("thin lens k1l 100 then a 1 cm drift (R1-1)", "thin lens -100 with skew, then an exact +100 lens (R1-7)")
            run(label, regime_row(T, label).element, T, base; envx_turns=[1, 3])
        end
    end
    occursin("A", which) && run("case L 32 cells nst 8 order 4", case_l_var(T, 32; nst=8, order=4), T, base; envx_turns=[1])
    occursin("B", which) && run("case L 32 cells nst 1 order 4", case_l_var(T, 32; nst=1, order=4), T, base)
    if occursin("C", which)
        cell = regime_row(T, "lattice cell DBA+sext").element
        run("DBA+sext cell x 16", Tuple(Iterators.flatten(ntuple(_ -> cell, 16))), T, base)
    end
end
println("DONE")

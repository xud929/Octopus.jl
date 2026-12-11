# Reviewer R (simplification note review, 2026-12-11; tree 634d7d3). PROBE ONLY. CPU arm only, Float64.
# Diagnosis of r_caseL_unchosen.out's red point (case L with every magnet sliced nst = 8, order 4, 16 cells, 1 turn:
# x 594 ulps of the steady scale from exact with envX 2.08, need k 22.5): where along the line does the distance
# grow, and does one element alone carry it?
#  (a) each distinct element of the sliced cell alone, one pass, the point's beam: distance from 256 bits (ulps of
#      max(input, output) scale, the steady scale at t = 1);
#  (b) prefixes of the 16-cell line (the cavity and c cells, c = 1..16), one pass: the worst coordinate's distance;
#  (c) the 16-cell line at 1 turn with nst 8 / order 2 and nst 1 / order 4 (which factor drives it).
ENV["M_REF"] = "f32params"
include("/tmp/claude-octopus-sn/M/probes/m_common.jl")
let src = read("/tmp/claude-octopus-sn/M/probes/m4_case_l.jl", String)
    a = first(findfirst("const REFMODE", src)); b = first(findfirst("\nfunction case_l(", src))
    include_string(Main, src[a:b])
end
let src = read("/tmp/claude-octopus-sn/R/probes/r_caseL_unchosen.jl", String)
    a = first(findfirst("function case_l_var(", src)); b = first(findfirst("\nalive(rep)", src))
    include_string(Main, src[a:b])
end
const MN = parse(Int, get(ENV, "R_N", "2000"))
T = Float64
base = O._contract_default_initial_rep(MN, T)
function one_pass(el)
    cs = series(el, CPU, base, [1]); rs = series(big_of(el, T), CPU, widen_rep(base, BigFloat), [1])
    d = steady_d(cs[1], rs[1], base, rs, 1, T)
    c = argmax(d)
    return c, d[c], d
end
println("R case L sliced diagnosis, Float64, N = ", MN, ", threads ", Threads.nthreads())
line = case_l_var(T, 16; nst=8, order=4)
println("== (a) each distinct element alone, one pass ==")
for (i, el) in enumerate(line[1:11])
    c, w, d = one_pass((el,))
    println(@sprintf("element %2d %-12s worst %s %.4g ulps | %s", i, string(O.kind(el)), c, w,
                     join((@sprintf("%s=%.3g", k, d[k]) for k in COORDS), " ")))
end
println("== (b) prefixes: the cavity and c cells, one pass ==")
for c in (1, 2, 4, 6, 8, 10, 12, 14, 16)
    cc, w, d = one_pass(line[1:(1 + 10c)])
    println(@sprintf("cells %2d (elements %3d): worst %s %.4g ulps | %s", c, 1 + 10c, cc, w,
                     join((@sprintf("%s=%.3g", k, d[k]) for k in COORDS), " ")))
    flush(stdout)
end
println("== (c) the 16-cell line, one pass, other slicings ==")
for (nst, order) in ((8, 2), (1, 4), (4, 4), (8, 4))
    cc, w, d = one_pass(case_l_var(T, 16; nst=nst, order=order))
    println(@sprintf("nst %d order %d: worst %s %.4g ulps | %s", nst, order, cc, w,
                     join((@sprintf("%s=%.3g", k, d[k]) for k in COORDS), " ")))
    flush(stdout)
end
println("DONE")

# Reviewer R (simplification note review, 2026-12-11; tree 634d7d3). PROBE ONLY. CPU arm, Float64.
# Follow-up of r_caseL_sliced_diag.out (the sliced case L's x jumps from 27 ulps at 4 cells to 453 at 6 cells, one
# pass): which element, alone, from the beam as it arrives there, carries the jump? The 256-bit state after the first
# 4 cells (the cavity and 40 elements) is rounded to Float64 and used as the input of each later element (41..61)
# alone, in Float64 and in 256 bits from that same input; the distance in ulps of max(|input|, |output|) per
# coordinate, its worst particle, and that particle's coordinates.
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
T = Float64
base = O._contract_default_initial_rep(2000, T)
line = case_l_var(T, 16; nst=8, order=4)
big_line = big_of(line, T)
println("R case L sliced diagnosis 2, Float64, threads ", Threads.nthreads())
st = series(big_line[1:41], CPU, widen_rep(base, BigFloat), [1])[1]
inp = Phase6DRep((T.(a) for a in coordinate_arrays(st))...)
println(@sprintf("state after 4 cells: max |x| %.3e |px| %.3e |y| %.3e |py| %.3e |z| %.3e |pz| %.3e",
                 (maximum(abs, a) for a in coordinate_arrays(inp))...))
for k in 42:81
    el = line[k]
    a = series((el,), CPU, inp, [1])[1]
    r = series((big_line[k],), CPU, widen_rep(inp, BigFloat), [1])[1]
    worst = Dict{Symbol,Tuple{Float64,Int}}()
    for (j, c) in enumerate(COORDS)
        aa = coordinate_arrays(a)[j]; rr = coordinate_arrays(r)[j]; ii = coordinate_arrays(inp)[j]
        s = max(maximum(abs, ii), maximum(v -> abs(Float64(v)), rr))
        dmax = 0.0; imax = 0
        for i in eachindex(aa)
            d = Float64(abs(big(aa[i]) - rr[i]))
            d > dmax && (dmax = d; imax = i)
        end
        worst[c] = (s == 0 ? 0.0 : dmax / eps(T(s)), imax)
    end
    cw = argmax(Dict(c => v[1] for (c, v) in worst))
    i = worst[cw][2]
    println(@sprintf("element %2d %-10s worst %s %.4g ulps (particle %d at x %.3e px %.3e y %.3e py %.3e z %.3e pz %.3e) | %s",
        k, string(O.kind(el)), cw, worst[cw][1], i, (coordinate_arrays(inp)[j][max(i, 1)] for j in 1:6)...,
        join((@sprintf("%s=%.3g", c, worst[c][1]) for c in COORDS), " ")))
    flush(stdout)
    global inp = a   # carry the Float64 arm forward (the next element sees the arm's state)
end
println("DONE")

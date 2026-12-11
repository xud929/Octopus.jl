# Reviewer R (simplification note review, 2026-12-11; tree 634d7d3). PROBE ONLY. Timing.
# The note adds case L at 8 and 32 cells to the instance set (section 2, section 5) that the suite's rounding testset
# (CUDA active) and the CUDA arm's tracking_backend_consistency.jl judge; its gate estimate (section 10) does not
# count their CUDA arm. Unit M's t_gpu for case L (M/m4_n2000.out) includes the wait for the GPU lock, so here the
# lock is taken FIRST and the timer runs inside it: the first call (the fused kernel's compile) and a second call,
# 2000 particles, 3 turns (the class protocol, `tracked`), both precisions, 8 and 32 cells; the CPU arm beside it.
include("/tmp/claude-octopus-sn/M/probes/m_common.jl")
let src = read("/tmp/claude-octopus-sn/M/probes/m4_case_l.jl", String)
    a = first(findfirst("const REFMODE", src)); b = first(findfirst("\nfunction check_against_contracts(", src))
    include_string(Main, src[a:b])
end
GPU === nothing && error("no GPU")
println("R case L CUDA cost: threads ", Threads.nthreads(), ", lock ", GPU_LOCK)
for T in PRECISIONS, nc in (8, 32)
    base = O._contract_default_initial_rep(2000, T)
    el = case_l(T, nc)
    t_cpu1 = @elapsed tracked(el, CPU, base, 3)
    t_cpu2 = @elapsed tracked(el, CPU, base, 3)
    t1, t2 = with_gpu_lock() do
        a = @elapsed tracked(el, GPU, base, 3)
        b = @elapsed tracked(el, GPU, base, 3)
        (a, b)
    end
    println(@sprintf("ROW | %s | cells %d (%d elements) | CUDA first call %.1f s, second %.3f s | CPU first %.1f s, second %.3f s",
                     T, nc, length(el), t1, t2, t_cpu1, t_cpu2))
    flush(stdout)
end
println("DONE")

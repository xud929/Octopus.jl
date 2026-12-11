# R2 addendum probe: the memo's FIFO bound against a lattice whose distinct design keys exceed it. A line of 2100
# order-4 exact bends, each with its own small b0 error (4200 step designs, as per-magnet field errors give), compiled
# twice through a TrackingTask's recompile (`Octopus._runtime_entries` is internal; compile each element twice): the
# second pass's hit count and time against a line of 1000 such bends (2000 keys, inside the bound).
using Octopus
const O = Octopus
bends(n) = [SBendSpec(L=1.0, h=0.01, b0=0.01 * (1 + 1.0e-4 * i), k1=0.02, nst=2, integrator_order=4) for i in 1:n]
for n in (1000, 2100)
    line = bends(n)
    O._design_memo_reset!()
    t1 = @elapsed foreach(compile_runtime, line)
    s1 = O._design_memo_stats()
    t2 = @elapsed foreach(compile_runtime, line)
    s2 = O._design_memo_stats()
    t3 = @elapsed foreach(compile_runtime, line)
    s3 = O._design_memo_stats()
    println("bends ", n, " (", 2n, " keys): first pass ", round(t1; digits=3), " s misses ", s1.misses,
            "; second pass ", round(t2; digits=3), " s hits ", s2.hits - s1.hits, " misses ", s2.misses - s1.misses,
            "; third pass ", round(t3; digits=3), " s hits ", s3.hits - s2.hits, " evictions so far ", s3.evictions)
end

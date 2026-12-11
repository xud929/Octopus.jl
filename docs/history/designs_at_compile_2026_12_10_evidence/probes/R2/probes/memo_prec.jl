# R2 addendum probe: precision under threads. A dual's drift-kick partials form at 128 bits
# (`setprecision(BigFloat, 128)`), every stored design at 256 (`setprecision(BigFloat, 256)`). If the precision were
# process-global, a 256-bit formation running beside a 128-bit one would form at 128. Compile Float64 drift-kick bends of
# fresh values and duals of other fresh values from 8 threads at once; compare each with its sequential formation.
using Octopus, ForwardDiff
const O = Octopus
println("precision(BigFloat) default ", precision(BigFloat))
dk(a) = SBendSpec(L=1.0, angle=a, k1=0.7, k2=3.0, nst=3, integrator_order=4, bend_model=:drift_kick)
n = 400
vals = [0.11 + 1.0e-6 * i for i in 1:n]
O._design_memo_reset!()
par = Vector{Any}(undef, 2n)
Threads.@threads for i in 1:2n
    a = vals[(i + 1) ÷ 2]
    par[i] = isodd(i) ? compile_runtime(dk(a + 0.5)).design : compile_runtime(dk(ForwardDiff.Dual(a, 1.0))).design
end
O._design_memo_reset!()
seqd = [isodd(i) ? compile_runtime(dk(vals[(i + 1) ÷ 2] + 0.5)).design : compile_runtime(dk(ForwardDiff.Dual(vals[(i + 1) ÷ 2], 1.0))).design for i in 1:2n]
println("threads ", Threads.nthreads(), ": Float64 designs equal to sequential ", count(i -> par[i] === seqd[i], 1:2:2n), "/", n,
        "; dual designs equal (value and partials) ", count(i -> par[i] == seqd[i], 2:2:2n), "/", n)
println("precision(BigFloat) after ", precision(BigFloat))

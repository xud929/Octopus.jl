# jl-F4 --startup-file=no fp_outlier.jl <a.jls> <b.jls> <config> (unit F4, 2026-12-12): where a configuration's
# largest change sits: each coordinate's scale, the particle of the largest change, its coordinates on both trees.
using Serialization, Printf
a = deserialize(ARGS[1])[ARGS[3]].fused; b = deserialize(ARGS[2])[ARGS[3]].fused
names = ["x", "px", "y", "py", "z", "pz"]
println("# ", ARGS[3], " (fused): a = ", ARGS[1], ", b = ", ARGS[2])
for k in 1:6
    d = abs.(a[k] .- b[k]); i = argmax(d)
    @printf("%-3s scale %.4g (median |v| %.4g); largest change %.4g at particle %d: a %s b %s\n", names[k],
            maximum(abs, a[k]), sort(abs.(a[k]))[end ÷ 2], d[i], i, repr(a[k][i]), repr(b[k][i]))
end
top = sortperm(abs.(a[1]); rev=true)[1:5]
println("the five particles of largest |x|: ", top, "; their x ", [a[1][i] for i in top], "; pz ", [a[6][i] for i in top])

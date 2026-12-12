# jl-F4 --startup-file=no fp_compare.jl <a.jls> <b.jls> (unit F4, 2026-12-12; small observation (8)): two dumps of
# fp_dump.jl compared configuration by configuration and loop copy by loop copy: the particles that moved, the largest
# change of each coordinate relative to that coordinate's largest |value| over the particles (its scale) and in ulps
# of that scale, and the luminosity's relative change.
using Serialization, Printf
a = deserialize(ARGS[1]); b = deserialize(ARGS[2])
names = ["x", "px", "y", "py", "z", "pz"]
println("# a = ", ARGS[1], "\n# b = ", ARGS[2])
for name in sort!(collect(keys(a)))
    for path in (:fused, :elementwise)
        A = getfield(a[name], path); B = getfield(b[name], path)
        moved = count(i -> any(k -> !isequal(A[k][i], B[k][i]), 1:6), eachindex(A[1]))
        parts = String[]
        worst = 0.0
        for k in 1:6
            S = max(maximum(abs, A[k]), maximum(abs, B[k]))
            d = maximum(abs.(A[k] .- B[k]))
            worst = max(worst, d / S)
            d == 0 || push!(parts, @sprintf("%s %.3g rel (%.3g ulps of scale)", names[k], d / S, d / eps(S)))
        end
        @printf("%-28s %-11s particles moved %4d of %d; largest relative change %.3g; %s\n", name, path, moved,
                length(A[1]), worst, isempty(parts) ? "no coordinate moved" : join(parts, ", "))
    end
    la, lb = a[name].lum, b[name].lum
    @printf("%-28s luminosity %s -> %s, relative change %.3g\n", name, repr(la), repr(lb), abs(la - lb) / abs(la))
end

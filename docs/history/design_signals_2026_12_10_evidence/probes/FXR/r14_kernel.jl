# R1-4: the bend kernel's six outputs in 256 bits on the tree loaded, for a same-map compare of two trees.
# args: out [override]; with "override" the Float64-grade series are replaced by their closed forms (R1's override.jl)
using Octopus
const O = Octopus
setprecision(BigFloat, 256)
length(ARGS) > 1 && ARGS[2] == "override" && include("/tmp/claude-octopus-s9b/R1/probes/override.jl")
b = O._contract_default_initial_rep(120, Float64)
P = [Tuple(BigFloat(getfield(b, k)[i]) for k in (:x, :px, :y, :py, :z, :pz)) for i in 1:120]
open(ARGS[1], "w") do io
    for (h, b0) in ((0.3, -0.14), (0.3, 0.14), (0.3, 0.16), (0.3, 0.3), (2e-5, 1.1e-5), (2e-5, 0.9e-5), (0.3, 1e-12),
                    (1e-5, 1e-5), (0.0, 0.05), (1.0, 1.4)), L in (0.5, 2.0, -0.4)
        for (i, p) in enumerate(P)
            r = O._lattice_bend(BigFloat(h), BigFloat(b0), BigFloat(L), p...)
            println(io, h, " ", b0, " ", L, " ", i, " ", join(string.(r), " "))
        end
    end
end

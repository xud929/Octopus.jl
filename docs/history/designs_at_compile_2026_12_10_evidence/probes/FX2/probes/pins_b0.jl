# FX2 probe: the b0 -> 0 testset ("The bend map is cancellation-free as b0 goes to zero") on the compiled route
# beside the on-the-fly form: the linear law to the drift and the complex-step symplecticity.
using Octopus, LinearAlgebra, Printf
const O = Octopus
println("(4) b0 -> 0 linear law: worst |dev - slope b0| beyond the rtol 1e-8 part, in ulps of the drift's exit px (the floor is 8)")
cb(h, b0, L, v) = collect(compile_runtime(SBendSpec(L=L, h=h, b0=b0, bend_fringe=false))(v...))
lbf(h, b0, L, v) = collect(O._lattice_bend(h, b0, L, v...))
ld(h, L, v) = collect(O._lattice_drift(h, L, v...))
u = (1.3e-3, 3.0e-4, -0.9e-3, -2.2e-4, 0.0, 1.1e-3)
for (name, f) in (("on the fly", lbf), ("compiled", cb))
    h, L = 0.18, 1.1
    ref = ld(h, L, u)
    slope = maximum(abs, f(h, 1.0e-3, L, u) .- ref) / 1.0e-3
    w = 0.0
    for b0 in (1.0e-5, 1.0e-7, 1.0e-9, 1.0e-11, 1.0e-13, 1.0e-15)
        dev = maximum(abs, f(h, b0, L, u) .- ref)
        w = max(w, max(abs(dev - slope * b0) - 1.0e-8 * slope * b0, 0.0) / eps(abs(ref[2])))
    end
    @printf("   %-10s slope %.6e, worst residual %.3f ulps\n", name, slope, w)
end
S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
println("(5) complex-step symplecticity max |J' S J - S|: on the fly ; compiled")
for (h, b0, L) in ((0.18, 0.18, 1.1), (0.18, 1.0e-6, 1.1), (0.0, 0.35, 0.8), (2.5, 2.5, 1.0), (-2.5, -2.5, 1.0), (0.5, 0.1, 2.0))
    op = compile_runtime(SBendSpec(L=L, h=h, b0=b0, bend_fringe=false))
    r = map((v -> O._lattice_bend(h, b0, L, v...), v -> op(v...))) do g
        J = zeros(6, 6)
        for j in 1:6
            v = ComplexF64[u...]
            v[j] += 1e-30im
            J[:, j] = imag.(collect(g(v))) ./ 1e-30
        end
        maximum(abs, J' * S6 * J - S6)
    end
    @printf("   %-22s %.3e ; %.3e\n", string((h, b0, L)), r[1], r[2])
end

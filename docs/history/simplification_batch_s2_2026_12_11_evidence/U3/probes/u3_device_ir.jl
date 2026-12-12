# Unit U3 (2026-12-11), PROBE ONLY: every branch of the new w(z) compiles as device IR (AGENTS.md's invariant), both
# precisions: (1) a standalone kernel over `faddeeva_w_approx_reim` (both half planes: the reflection's exp, cos, sin;
# the continued fraction's loop and its two shortcuts; Weideman's form), compiled with `@cuda launch=false` (an
# InvalidIRError would throw here), its registers printed, launched on 9 points per branch and held to the host's
# values (ulps of |w|: the device's arithmetic against the host's); (2) the strong beam's real kernels, every kind
# that reaches the kick (thin, sliced, wrapped by a misalignment, the cuda.jl lines, the composed line), tracked one
# turn on CUDA in both precisions (the fused launch refuses an InvalidIRError).
# Run: numactl --cpunodebind=0 --membind=0 jl-U3 --project=. --threads=4 u3_device_ir.jl
using Octopus, Printf
const O = Octopus
const CU = O.CUDA
function wkernel(outr, outi, zr, zi)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    if i <= length(zr)
        @inbounds outr[i], outi[i] = faddeeva_w_approx_reim(zr[i], zi[i])
    end
    return nothing
end
pts = [(0.5, 0.25), (5.0, 0.0), (2.0, 6.99), (2.0, 7.5), (7.0, 0.05), (9.0, 1e-9), (30.0, 0.0), (5.0e3, 1.0e3), (3.0e4, 1.0),
       (3.0e8, 1.0e8), (0.5, -0.25), (5.0, -3.0), (-30.0, -1.0)]
for T in (Float64, Float32)
    zr = CU.CuArray(T[p[1] for p in pts]); zi = CU.CuArray(T[p[2] for p in pts])
    outr = CU.zeros(T, length(pts)); outi = CU.zeros(T, length(pts))
    k = CU.@cuda launch = false wkernel(outr, outi, zr, zi)
    k(outr, outi, zr, zi; threads=32, blocks=1)
    CU.synchronize()
    dev = complex.(Array(outr), Array(outi))
    hst = [faddeeva_w(complex(T(p[1]), T(p[2]))) for p in pts]
    d = maximum(abs(a - b) / eps(abs(b)) for (a, b) in zip(dev, hst))
    @printf("%-7s standalone kernel over faddeeva_w_approx_reim compiled: %d registers, %d B local; device against host on %d points: max %.3g ulps of |w|\n",
            T, CU.registers(k), CU.memory(k).local, length(pts), d)
end
thin(; kw...) = O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6), kw...)
cases = [("thin elliptic, one slice", GaussianStrongBeamSpec(; ns=1, thin=thin())),
         ("sliced elliptic, 5 slices", GaussianStrongBeamSpec(; ns=5, sigz=0.01, thin=thin())),
         ("misaligned elliptic", GaussianStrongBeamSpec(; ns=1, x_offset=1.0e-4, thin=thin())),
         ("chromatic elliptic", GaussianStrongBeamSpec(; ns=1, thin=thin(virtual_drift=ChromaticDrift()))),
         ("near round eta 0.05", GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
                                                       sigma=(100.0e-6 * sqrt(1.05 / 0.95), 100.0e-6)))),
         ("cuda.jl two beams line", O._cross_backend_strong_beam_line(:two_beams)),
         ("cuda.jl elliptic between drifts", O._cross_backend_strong_beam_line(:elliptic_between_drifts))]
for T in (Float64, Float32)
    base = O._contract_default_initial_rep(400, T)
    for (label, s) in vcat(cases, [("composed line", O._cross_backend_composed_line(T))])
        el = label == "composed line" ? s : O._cross_backend_in_precision(s, T)
        rep = Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...)
        ok = try
            O._cross_backend_track!(rep, el, CUDAExecutionPolicy(), 1); CU.synchronize(); "tracked on CUDA"
        catch err
            "FAILED: " * first(sprint(showerror, err), 300)
        end
        @printf("%-7s %-34s %s\n", T, label, ok)
    end
end

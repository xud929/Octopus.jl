# Unit U5, part B (2026-12-11): a misaligned marker against its input, bitwise, on the CPU (and CUDA when present).
# Run from the worktree root:
#   numactl --cpunodebind=1 --membind=1 <jl-U5> --project=. --threads=4 \
#       docs/history/simplification_batch_s2_2026_12_11_evidence/U5/probes/u5_misaligned_marker.jl [cuda]
# Prints, per case and precision, the compiled op's type and how many of 2000 particles moved in each coordinate
# (bitwise, `===` per entry, so a signed zero or a NaN payload counts), with the largest move in ulps of the input.
using Octopus, Random
const CUDA_ON = "cuda" in ARGS
CUDA_ON && using CUDA

function coords(T, n; seed=20261211)
    rng = Xoshiro(seed)
    sig = (1.0e-3, 1.0e-4, 1.0e-3, 1.0e-4, 1.0e-2, 1.0e-3)
    return [T(sig[k] * randn(rng)) for k in 1:6, _ in 1:n]
end

cases = [("marker at x_offset 1 cm", T -> MarkerSpec{T}(x_offset=1.0e-2)),
         ("marker x_offset 1e-4", T -> MarkerSpec{T}(x_offset=1.0e-4)),
         ("marker x_pitch 1e-3", T -> MarkerSpec{T}(x_pitch=1.0e-3)),
         ("marker y_pitch 1e-3", T -> MarkerSpec{T}(y_pitch=1.0e-3)),
         ("marker z_offset 1e-3", T -> MarkerSpec{T}(z_offset=1.0e-3)),
         ("marker tilt 1.5", T -> MarkerSpec{T}(tilt=1.5)),
         ("marker all six, madx", T -> MarkerSpec{T}(x_offset=1.0e-2, y_offset=-3.0e-3, z_offset=2.0e-3, x_pitch=1.0e-3,
                                                      y_pitch=-2.0e-3, tilt=0.3, misalign_convention=:madx)),
         ("marker all six, bmad", T -> MarkerSpec{T}(x_offset=1.0e-2, y_offset=-3.0e-3, z_offset=2.0e-3, x_pitch=1.0e-3,
                                                      y_pitch=-2.0e-3, tilt=0.3))]

ulps(a, b) = (isfinite(a) && isfinite(b)) ? abs(Float64(a) - Float64(b)) / Float64(eps(abs(a) > 0 ? abs(a) : floatmin(typeof(a)))) : Inf

for T in (Float64, Float32), (label, mk) in cases
    spec = mk(T)
    op = compile_runtime(spec)
    c0 = coords(T, 2000)
    for backend in (CUDA_ON ? ("cpu", "cuda") : ("cpu",))
        cols = [c0[k, :] for k in 1:6]
        rep = backend == "cpu" ? Phase6DRep(cols...) : Phase6DRep((CUDA.CuArray(a) for a in cols)...)
        pol = backend == "cpu" ? CPUThreadsExecutionPolicy() : CUDAExecutionPolicy()
        track!(rep, op, 1; policy=pol)
        out = [Array(a) for a in coordinate_arrays(rep)]
        moved = [count(j -> out[k][j] !== c0[k, j], 1:2000) for k in 1:6]
        worst = maximum(ulps(out[k][j], c0[k, j]) for k in 1:6, j in 1:2000)
        println(rpad("$(label) $(T) $(backend)", 44), " op=", nameof(typeof(op)), " moved(x,px,y,py,z,pz)=", moved,
                " worst_ulps=", worst)
    end
end

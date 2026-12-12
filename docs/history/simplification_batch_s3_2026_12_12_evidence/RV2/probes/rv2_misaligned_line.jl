# rv2_misaligned_line.jl (reviewer RV2, 2026-12-12): unit U5's misaligned identity on the task routes U5's testset does not
# take (it tracks the bare op with `track!`): a TrackingTask over a line holding a misaligned marker between magnets, the
# fused CPU plan and the fused CUDA launch, against the same line with an aligned marker, both precisions, 2000
# particles, 3 turns, every coordinate compared bit for bit, in both misalignment conventions.
# Usage: julia --project=. --threads=4 rv2_misaligned_line.jl   (GPU used for correctness only)
using Octopus, Printf
const O = Octopus
const CU = O.CUDA
mis = (; x_offset=1.0e-2, y_offset=-3.0e-3, z_offset=2.0e-3, x_pitch=1.0e-3, y_pitch=-2.0e-3, tilt=0.3)
for T in (Float64, Float32)
    q(k) = QuadrupoleSpec{T}(; L=0.4, k1=k, nst=2, integrator_order=4)
    lineA = (q(0.5), MarkerSpec{T}(), DriftSpec{T}(; L=1.0), q(-0.5), DriftSpec{T}(; L=1.0))
    lineM = (q(0.5), MarkerSpec{T}(; mis...), DriftSpec{T}(; L=1.0), q(-0.5), DriftSpec{T}(; L=1.0))
    lineX = (q(0.5), MarkerSpec{T}(; mis..., misalign_convention=:madx), DriftSpec{T}(; L=1.0), q(-0.5), DriftSpec{T}(; L=1.0))
    base = O._contract_default_initial_rep(2000, T)
    for (pname, policy) in (("CPU", CPUThreadsExecutionPolicy()), ("CUDA", CUDAExecutionPolicy()))
        run(line) = begin
            rep = pname == "CUDA" ? Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...) :
                                     Phase6DRep((copy(a) for a in coordinate_arrays(base))...)
            execute!(TrackingTask(line; policy=policy), rep; turns=3)
            Tuple(Array(a) for a in coordinate_arrays(rep))
        end
        a = run(lineA); m = run(lineM); x = run(lineX)
        same(u, v) = all(k -> all(i -> u[k][i] === v[k][i], eachindex(u[k])), 1:6)
        @printf("%-7s %-4s task over (quad, marker, drift, quad, drift), 3 turns, 2000 particles: misaligned (bmad) bitwise the aligned %s, (madx) %s\n",
                string(T), pname, same(a, m), same(a, x))
    end
end

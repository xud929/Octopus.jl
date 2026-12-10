# A/B of `_lattice_bend` kernel shapes on CUDA in the REAL track! path: each variant is @eval'd over
# Octopus._lattice_bend (world age recompiles the device kernel), then the fingerprint's case is tracked and
# x, px, y, py, z compared with the base tree's fingerprint arrays (fp_base) particle by particle.
using Octopus, Printf
import CUDA
const CUDABackend = Octopus.CUDABackend
const O = Octopus
const NP = 4096
const BASE = "/tmp/claude-octopus-s9b/WB/fp_base"
initial(::Type{T}) where {T} = begin
    s(i, a, ph) = T(a) * T(sin(0.017 * i + ph)); c(i, a, ph) = T(a) * T(cos(0.013 * i + ph))
    (T[s(i, 1.0e-3, 0.0) for i in 1:NP], T[c(i, 1.0e-4, 0.1) for i in 1:NP], T[s(i, 8.0e-4, 0.2) for i in 1:NP],
     T[c(i, 1.2e-4, 0.3) for i in 1:NP], T[s(i, 1.0e-2, 0.4) for i in 1:NP], T[c(i, 1.0e-3, 0.5) for i in 1:NP])
end
function readbase(T, name, backend)
    raw = read(joinpath(BASE, "$(backend)_$(T)", name * ".bin"))
    a = reinterpret(T, raw)
    [collect(a[(k - 1) * NP + 1:k * NP]) for k in 1:6]
end
CASES = [("sbend_exact_nst1_o2", T -> SBendSpec{T}(L=1.0, angle=0.1, nst=1, integrator_order=2)),
         ("sbend_h_ne_b0", T -> SBendSpec{T}(L=1.0, h=0.1, b0=0.12, nst=2)), ("sbend_nofringe", T -> SBendSpec{T}(L=1.0, angle=0.1, nst=2, bend_fringe=false)), ("combined_nst2_o4", T -> SBendSpec{T}(L=1.0, angle=0.1, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4))]
function measure(tag)
    for T in (Float64, Float32), (name, mk) in CASES
        mk === nothing && continue
        op = compile_runtime(mk(T))
        rep = O._contract_rep_for_backend(Phase6DRep(initial(T)...), CUDABackend)
        track!(rep, (op,), 3; policy=O._contract_policy(CUDABackend)); CUDA.synchronize()
        host = [Array(a) for a in coordinate_arrays(rep)]
        b = readbase(T, name, "CUDABackend")
        moved = [count(i -> host[k][i] !== b[k][i], 1:NP) for k in 1:6]
        @printf("%-14s %-8s %-22s moved x %4d px %4d y %4d py %4d z %4d\n", tag, T, name, moved[1:5]...)
    end
end
measure(get(ENV, "WB_TAG", "tree"))
for f in split(get(ENV, "WB_VARIANTS", ""), ',', keepempty=false)
    include(f)
    Base.invokelatest(measure, basename(f))
end

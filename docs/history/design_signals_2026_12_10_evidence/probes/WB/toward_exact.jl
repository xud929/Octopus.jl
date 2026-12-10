# Did each fingerprint array that moved move TOWARD the 256-bit result? The base tree's and this tree's arrays
# (fp_base, fp_new; 4096 particles, 3 turns, the fingerprint's fill) against the same magnet compiled in BigFloat
# (256 bits) from the precision's own spec and inputs, tracked 3 passes on the CPU; distance per coordinate in ulps of
# the coordinate's scale in T, for a subset of particles (every 8th).
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
const NP = 4096
const STRIDE = 8
initial(::Type{T}) where {T} = begin
    s(i, a, ph) = T(a) * T(sin(0.017 * i + ph)); c(i, a, ph) = T(a) * T(cos(0.013 * i + ph))
    (T[s(i, 1.0e-3, 0.0) for i in 1:NP], T[c(i, 1.0e-4, 0.1) for i in 1:NP], T[s(i, 8.0e-4, 0.2) for i in 1:NP],
     T[c(i, 1.2e-4, 0.3) for i in 1:NP], T[s(i, 1.0e-2, 0.4) for i in 1:NP], T[c(i, 1.0e-3, 0.5) for i in 1:NP])
end
function arrays(dir, backend, T, name)
    a = reinterpret(T, read(joinpath(dir, "$(backend)_$(T)", name * ".bin")))
    [collect(a[(k - 1) * NP + 1:k * NP]) for k in 1:6]
end
specs = Dict(
    "sbend_exact_nst1_o2" => T -> SBendSpec{T}(L=1.0, angle=0.1, nst=1, integrator_order=2),
    "sbend_h_ne_b0" => T -> SBendSpec{T}(L=1.0, h=0.1, b0=0.12, nst=2),
    "sbend_straight_frame" => T -> SBendSpec{T}(L=1.0, h=0.0, b0=0.05, nst=2),
    "combined_nst4_o4" => T -> SBendSpec{T}(L=1.0, angle=0.1, kn=[0.0, 0.3, 2.0], nst=4, integrator_order=4),
    "quad_b0_nst4_o4" => T -> QuadrupoleSpec{T}(L=0.4, k1=1.7, b0=0.02, nst=4, integrator_order=4),
    "quad_b0_nst3_o2" => T -> QuadrupoleSpec{T}(L=0.4, k1=1.7, b0=0.02, nst=3, integrator_order=2),
    "multipole_b0_o4" => T -> MultipoleSpec{T}(L=0.3, kn=[0.0, 0.5, 3.0], b0=0.01, nst=3, integrator_order=4),
    "sext_b0_o4" => T -> SextupoleSpec{T}(L=0.25, k2=14.0, b0=0.01, nst=2, integrator_order=4),
    "knob_b0_2" => T -> SBendSpec{T}(L=1.0, h=0.05, b0=1.0e-3, nst=2),
    "knob_b0_quad_2" => T -> QuadrupoleSpec{T}(L=0.4, k1=1.7, b0=1.0e-3, nst=2),
    "knob_b0_4" => T -> SBendSpec{T}(L=1.0, h=0.05, b0=-2.0e-2, nst=2),
    "sbend_curved_true_h0_b0" => T -> SBendSpec{T}(L=1.0, h=0.0, b0=0.05, curved=true))
names = sort(collect(keys(specs)))
println("case, T, backend: z from 256 bits in ulps of z's scale, base -> tree; max over x px y py base -> tree")
for T in (Float64, Float32), name in names
    spec = specs[name](T)
    opB = O._lattice_magnet(O._cross_backend_in_precision(spec, BigFloat), Symplectic6DMap(), BigFloat)
    ini = initial(T)
    idx = 1:STRIDE:NP
    ref = map(idx) do i
        v = Tuple(BigFloat(ini[k][i]) for k in 1:6)
        for _ in 1:3
            v = opB(v...)
        end
        v
    end
    for backend in ("CPUThreadsBackend", "CUDABackend")
        b = arrays("/tmp/claude-octopus-s9b/WB/fp_base", backend, T, name)
        n = arrays("/tmp/claude-octopus-s9b/WB/fp_new", backend, T, name)
        d(arr, k) = begin
            sc = maximum(j -> abs(Float64(ref[j][k])), eachindex(idx))
            maximum(j -> Float64(abs(BigFloat(arr[k][idx[j]]) - ref[j][k])), eachindex(idx)) / eps(T(sc))
        end
        @printf("%-24s %-8s %-6s z %8.3g -> %8.3g   transverse %6.3g -> %6.3g\n", name, T, backend[1:4], d(b, 5), d(n, 5),
                maximum(k -> d(b, k), 1:4), maximum(k -> d(n, k), 1:4))
    end
end

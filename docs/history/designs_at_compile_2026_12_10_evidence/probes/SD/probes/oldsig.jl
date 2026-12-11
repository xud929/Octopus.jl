# `_lattice_bend(h, b0, L, x...)`, the signature the suite and the probes call, forms its step design on the
# fly in T with the kernel's helpers: bitwise the base's map on the CPU (plan step 9d unit SD). Prints a digest
# of the outputs over a grid of (h, b0, L) and particles, Float64 and Float32, both excess regimes, the direct
# branch, L < 0, and complex-step inputs.
using Octopus, SHA, Random
const O = Octopus
rng = MersenneTwister(9)
out = IOBuffer()
n = 0
for T in (Float64, Float32), h in (0.0, 2.0e-5, 0.1, 0.3, 1.2), b0 in (1.0e-9, 0.05, 0.1, 0.12, 0.6, -0.14, 2.5), L in (0.5, -0.4, 2.0, 1.4)
    for _ in 1:20
        v = (T(1e-3 * randn(rng)), T(1e-3 * randn(rng)), T(1e-3 * randn(rng)), T(1e-3 * randn(rng)), T(1e-2 * randn(rng)), T(1e-3 * randn(rng)))
        r = O._lattice_bend(T(h), T(b0), T(L), v...)
        write(out, collect(r)); global n += 1
    end
end
for h in (0.1, 0.3), b0 in (0.05, 0.12)
    r = O._lattice_bend(h, b0, 0.5, complex.((1e-3, 2e-4, 5e-4, 1e-4, 1e-2, 3e-3), 1e-20)...)
    write(out, collect(r)); global n += 1
end
println("OLDSIG ", n, " outputs, sha256 ", bytes2hex(sha256(take!(out))))

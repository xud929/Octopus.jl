# OCT_ROOT=<tree> F4_FP_OUT=<file.jls> [F4_OLD_W=1] jl-F4 --startup-file=no --project=<tree> --threads=4 fp_dump.jl
# (unit F4, 2026-12-12; small observation (8)): validation/strong_beam_kick_fingerprint.jl's ten configurations, the
# same 4000 particles and 2 turns through both loop copies, every coordinate array and `last_luminosity` serialized
# for a value comparison between two trees (`fp_compare.jl`). With F4_OLD_W=1 the host's Faddeeva function of a
# Float64 argument is put back to the one before unit U3 (`erfcx(-im z)`, the 41d30e9 tree's
# src/math/SpecialMath.jl line 14) before anything compiles: if the tree's digests then equal 41d30e9's, w(z) alone
# moved the lines.
const ROOT = get(ENV, "OCT_ROOT", normpath(joinpath(@__DIR__, "..")))
include(joinpath(ROOT, "src", "Octopus.jl"))
using .Octopus
using Printf, LinearAlgebra, Serialization
using SpecialFunctions: erfcx
const OLD_W = get(ENV, "F4_OLD_W", "0") == "1"
if OLD_W
    @eval Octopus begin
        @inline faddeeva_w(z::Complex{T}) where {T<:Union{Float32,Float64}} = $(erfcx)(-im * z)
    end
end
println("TREE ", ROOT, OLD_W ? " (host w(z) put back to erfcx(-im z))" : "")
function digest(rep)
    h = UInt64(0)
    for a in coordinate_arrays(rep), v in a
        h = (h << 1) | (h >> 63)
        h ⊻= reinterpret(UInt64, Float64(v))
    end
    return h
end
mkrep(n) = begin
    s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
    Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
               s(1.0e-5, 1.2), s(1.0e-3, 2.1), s(1.0e-4, 2.5))
end
const N = 4000
const KICK = (; kbb=1.0e-4, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(115.0e-6, 13.0e-6))
thin(; kw...) = Octopus._thin_strong_beam_spec(Float64; KICK..., kw...)
gsb(; kw...) = GaussianStrongBeamSpec{Float64}(; KICK..., kw...)
cov6 = let sx = 115.0e-6, spx = 1.4e-4, sy = 13.0e-6, spy = 1.7e-4, sz = 7.0e-3, spz = 6.6e-4
    c = zeros(6, 6)
    for (i, s) in enumerate((sx, spx, sy, spy, sz, spz)); c[i, i] = s^2; end
    c[1, 5] = c[5, 1] = 0.3 * sx * sz
    c[2, 5] = c[5, 2] = 0.1 * spx * sz
    c[1, 3] = c[3, 1] = 0.2 * sx * sy
    c[2, 4] = c[4, 2] = 0.15 * spx * spy
    c[1, 2] = c[2, 1] = -0.1 * sx * spx
    c
end
configs = [
    ("thin hirata angled",            () -> thin(center=(2.0e-6, -1.0e-6, 1.0e-3), angle=(1.0e-4, -2.0e-4, 0.0), curvature=(1.0e-3, -2.0e-3, 0.0))),
    ("thin coupled exact",            () -> thin(coupling=XYCouplingSpec{Float64}(r1=0.01, r2=-0.003, r3=0.002, r4=0.004), virtual_drift=:exact, angle=(1.0e-4, -2.0e-4, 0.0))),
    ("gsb hirata angled",             () -> gsb(center=(2.0e-6, -1.0e-6, 1.0e-3), angle=(1.0e-4, -2.0e-4, 0.0), curvature=(1.0e-3, -2.0e-3, 0.0), ns=3, sigz=7.0e-3, slice_method=:equal_area)),
    ("gsb chromatic",                 () -> gsb(virtual_drift=:chromatic, ns=3, sigz=7.0e-3, slice_method=:equal_area)),
    ("gsb exact",                     () -> gsb(virtual_drift=:exact, ns=3, sigz=7.0e-3, slice_method=:gauss_hermite)),
    ("gsb exact coupled",             () -> gsb(coupling=XYCouplingSpec{Float64}(r1=0.01, r2=-0.003, r3=0.002, r4=0.004), virtual_drift=:exact, ns=3, sigz=7.0e-3, slice_method=:sqrt_density)),
    ("gsb 6x6 covariance hirata",     () -> gsb(ns=3, covariance=cov6, center=(1.0e-6, -1.0e-6, 0.0), angle=(2.0e-6, 1.0e-6, 0.0))),
    ("gsb unsafe paraxial-frozen",    () -> gsb(virtual_drift=UnsafeVirtualDrift(:paraxial_frozen_longitudinal), ns=3, sigz=7.0e-3, slice_method=:equal_area)),
    ("gsb unsafe chromatic-frozen",   () -> gsb(virtual_drift=UnsafeVirtualDrift(:chromatic_frozen_energy), ns=3, sigz=7.0e-3, slice_method=:equal_area)),
    ("gsb hirata hvoffset",           () -> offset_slices(gsb(ns=5, sigz=7.0e-3, slice_method=:equal_area), Dict(:dim => :x, :coef => 1.0e-6, :frequency => 197.0e6))),
]
policy = CPUThreadsExecutionPolicy()
dump = Dict{String,Any}()
for (name, mk) in configs
    elem = compile_runtime(mk())
    rep = mkrep(N)
    track!(rep, (elem,), 2; policy=policy)
    elem2 = compile_runtime(mk())
    rep2 = mkrep(N)
    resolved = Octopus._resolve_execution_policy(policy, rep2)
    Octopus._with_execution_policy(resolved) do
        Octopus.track!(rep2, elem2, 2, resolved)
    end
    dump[name] = (fused=[copy(a) for a in coordinate_arrays(rep)], elementwise=[copy(a) for a in coordinate_arrays(rep2)],
                  lum=elem2.last_luminosity)
    @printf("BR %-28s fused 0x%016x  elementwise 0x%016x  lum %s  type %s\n", name, digest(rep), digest(rep2),
            repr(elem2.last_luminosity), nameof(typeof(elem2)))
end
serialize(ENV["F4_FP_OUT"], dump)
println("BR DONE")

#=
Validate the shared three-plane Beam optics interface. With identical counter
RNG input, legacy `(alpha_x, alpha_y)` construction must exactly match
`(alpha_x, alpha_y, 0)`. Sigma- and emittance-based construction must agree,
and a nonzero longitudinal alpha must add exactly `-alpha_z*z/beta_z` to pz.
The checks run on CPU and CUDA when CUDA is available and write no files;
with OCTOPUS_REQUIRE_GPU_CONTRACT=1 a missing device fails the run.

Run from the project root:

    julia --project=. validation/beam_optics_interface_consistency.jl

The gate's CUDA arm runs this script with the GPU leg required (the testset
"CUDA-requiring validation scripts run in the gate's CUDA arm" in
the suite reads the line below; validation/README.md):

GATE-CUDA-ARM: env OCTOPUS_REQUIRE_GPU_CONTRACT=1 ; verdict "CUDABackend: shared beam optics interface passed"
=#

if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus

const N = 4096
const BETA = (0.8, 0.072, 90.0)
const SIGMA = (95.0e-6, 8.5e-6, 6.0e-2)
const ALPHA_XY = (0.3, -0.2)
const ALPHA_ZERO_Z = (ALPHA_XY..., 0.0)
const ALPHA_Z = 0.4
const EMIT = ntuple(i -> SIGMA[i]^2 / BETA[i], 3)

# One size keyword per arm (API migration stage 7, ruling 47): the `sigma` arm is this script's subject, the
# deprecated spelling kept here by the ruling and listed by the stage-7 record (`sigma` beside `emit` is refused
# by `Beam` since stage 3, so the two arms are two calls); the `emit` arm is the migrated spelling the
# consistency check compares it with (`EMIT = SIGMA .^ 2 ./ BETA`, bitwise round trip in Float64).
function make_beam(backend, alpha; sigma=nothing, emit=nothing)
    (sigma === nothing) == (emit === nothing) && throw(ArgumentError("make_beam: give exactly one of sigma and emit"))
    set_global_rng!(seed=0x12345678, method=:philox)
    sigma === nothing && return Beam(N, backend, Float64; beta=BETA, alpha, emit, cutoff=Inf, rng_id=17)
    return Beam(N, backend, Float64; beta=BETA, alpha, sigma, cutoff=Inf, rng_id=17)  # sigma kept: the script's subject (API migration stage 7 table)
end

function arrays_on_cpu(beam)
    return map(Array, coordinate_arrays(beam))
end

# The reference is formed on the HOST for either backend, as the construction
# itself is since the 2026-10-18 audit (F-189/U27-5): `Beam` draws,
# standardizes and normalizes on the host and uploads once, so a CUDA beam is
# the CPU beam of the same seed and stream bit for bit. A device broadcast of
# the same formula would not reproduce it: the device fuses `px - alpha*x`
# into one rounding (measured 2026-10-21 on this machine: bitwise with the
# host's `fma`, 1 ulp from the host's two roundings), a difference of
# arithmetic, not of physics. The counter draw depends only on the seed and
# the stream, so the host rep is the raw material of both backends' beams.
function legacy_sigma_reference()
    set_global_rng!(seed=0x12345678, method=:philox)
    rep = Octopus._standard_gaussian_rep(CPUThreadsBackend, Float64, N;
                                         cutoff=Inf, rng_id=17)
    rep.px .= (SIGMA[1] / BETA[1]) .* (rep.px .- ALPHA_XY[1] .* rep.x)
    rep.x .*= SIGMA[1]
    rep.py .= (SIGMA[2] / BETA[2]) .* (rep.py .- ALPHA_XY[2] .* rep.y)
    rep.y .*= SIGMA[2]
    rep.pz .*= SIGMA[3] / BETA[3]
    rep.z .*= SIGMA[3]
    return coordinate_arrays(rep)
end

function check_backend(backend)
    legacy = arrays_on_cpu(make_beam(backend, ALPHA_XY; sigma=SIGMA))
    shared = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z; sigma=SIGMA))
    legacy == shared || error("legacy and three-plane alpha differ on $(backend)")
    legacy == legacy_sigma_reference() ||
        error("alpha_z=0 differs from the previous sigma normalization on $(backend)")

    sigma_beam = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z; sigma=SIGMA))
    emit_beam = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z; emit=EMIT))
    all(isapprox.(sigma_beam, emit_beam; rtol=2eps(Float64), atol=0.0)) ||
        error("sigma and emittance construction differ on $(backend)")

    tilted = arrays_on_cpu(make_beam(backend, (ALPHA_XY..., ALPHA_Z); sigma=SIGMA))
    expected_pz = shared[6] .- (ALPHA_Z / BETA[3]) .* shared[5]
    isapprox(tilted[6], expected_pz; rtol=4eps(Float64), atol=4eps(Float64)) ||
        error("longitudinal alpha normalization is incorrect on $(backend)")
    tilted[1:5] == shared[1:5] ||
        error("longitudinal alpha changed unrelated coordinates on $(backend)")
    println(backend, ": shared beam optics interface passed")
end

check_backend(CPUThreadsBackend)
available, reason = Octopus._contract_backends_available(CUDABackend)
# U25-10: OCTOPUS_REQUIRE_GPU_CONTRACT=1 turns the skip into an error.
available ? check_backend(CUDABackend) :
    Octopus._gpu_skip_or_error("CUDABackend", reason)

chrom2 = ChromaticityKick(ChromaticityKickSpec(xi=(2.0, 1.0), beta=BETA[1:2], alpha=ALPHA_XY))
chrom3 = ChromaticityKick(ChromaticityKickSpec(xi=(2.0, 1.0), beta=BETA, alpha=ALPHA_ZERO_Z))
probe = (1.1e-4, 2.0e-5, -8.0e-6, 3.0e-6, 0.01, 7.0e-4)
chrom2(probe...) == chrom3(probe...) ||
    error("two- and three-plane ChromaticityKickSpec inputs differ")
println("ChromaticityKickSpec shared optics interface passed")

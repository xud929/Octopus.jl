#=
Validate the shared three-plane Beam optics interface. With identical counter
RNG input, an `emit` beam with `alpha = (alpha_x, alpha_y, 0)` must equal, bit
for bit, the host normalization of its own standardized draw by the scales
`sqrt(beta * emit)`; a nonzero longitudinal alpha must add exactly
`-alpha_z*z/beta_z` to pz. The two spellings the API cleanup removed (owner
decision 6, 2026-12-05), the `Beam` keyword `sigma` and a two-component
`alpha`, must be refused by name, naming their replacement. Until that cleanup
this script compared the two removed spellings with their replacements (legacy
alpha exactly, sigma against emit to 2 eps); that comparison ended with them.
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
# The emittances of the script's sizes, `SIGMA .^ 2 ./ BETA` (the round trip `sqrt(BETA * EMIT)` returns SIGMA
# bit for bit in Float64 for these three planes).
const EMIT = ntuple(i -> SIGMA[i]^2 / BETA[i], 3)

function make_beam(backend, alpha)
    set_global_rng!(seed=0x12345678, method=:philox)
    return Beam(N, backend, Float64; beta=BETA, alpha, emit=EMIT, cutoff=Inf, rng_id=17)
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
# The normalization is the emittance path's: per plane s = sqrt(beta * emit),
# px = (s / beta) * (px - alpha * x), then x = s * x.
function emit_reference()
    set_global_rng!(seed=0x12345678, method=:philox)
    rep = Octopus._standard_gaussian_rep(CPUThreadsBackend, Float64, N;
                                         cutoff=Inf, rng_id=17)
    s = ntuple(i -> sqrt(BETA[i] * EMIT[i]), 3)
    rep.px .= (s[1] / BETA[1]) .* (rep.px .- ALPHA_ZERO_Z[1] .* rep.x)
    rep.x .*= s[1]
    rep.py .= (s[2] / BETA[2]) .* (rep.py .- ALPHA_ZERO_Z[2] .* rep.y)
    rep.y .*= s[2]
    rep.pz .= (s[3] / BETA[3]) .* (rep.pz .- ALPHA_ZERO_Z[3] .* rep.z)
    rep.z .*= s[3]
    return coordinate_arrays(rep)
end

# A removed spelling is refused by name with its replacement, before anything is built.
function refusal_text(f)
    err = try
        f()
        nothing
    catch e
        e
    end
    err isa ArgumentError ||
        error("expected an ArgumentError, got $(err === nothing ? "an accepted call" : sprint(showerror, err))")
    return sprint(showerror, err)
end

function check_backend(backend)
    shared = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z))
    shared == emit_reference() ||
        error("alpha_z=0 differs from the emittance normalization of the beam's own draw on $(backend)")

    tilted = arrays_on_cpu(make_beam(backend, (ALPHA_XY..., ALPHA_Z)))
    expected_pz = shared[6] .- (ALPHA_Z / BETA[3]) .* shared[5]
    isapprox(tilted[6], expected_pz; rtol=4eps(Float64), atol=4eps(Float64)) ||
        error("longitudinal alpha normalization is incorrect on $(backend)")
    tilted[1:5] == shared[1:5] ||
        error("longitudinal alpha changed unrelated coordinates on $(backend)")

    m = refusal_text(() -> Beam(N, backend, Float64; beta=BETA, alpha=ALPHA_ZERO_Z, sigma=SIGMA, cutoff=Inf, rng_id=17))
    occursin("`sigma`", m) && occursin("emit = sigma .^ 2 ./ beta", m) && occursin("removed in the API cleanup", m) ||
        error("the removed Beam keyword sigma is not refused by name on $(backend): $(m)")
    m = refusal_text(() -> Beam(N, backend, Float64; beta=BETA, alpha=ALPHA_XY, emit=EMIT, cutoff=Inf, rng_id=17))
    occursin("alpha", m) && occursin("alpha_z", m) && occursin("removed in the API cleanup", m) ||
        error("the removed two-component Beam alpha is not refused by name on $(backend): $(m)")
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

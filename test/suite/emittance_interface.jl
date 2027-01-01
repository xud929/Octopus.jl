# Emittance interface: stage 3 of the API migration
# (docs/design/api_reference_and_task_interfaces.md, "Stage 3 Use emittance with optics",
# and the coordinator rulings at stages 3 and 4). The recommended Gaussian interface is
# `Beam(N, policy; optics = o, emit = eps)` and the radiation element's is
# `LumpedRadSpec(; damping_turns, optics = o, emit = eps)`: `emit` holds the geometric rms
# emittances of the three decoupled modes of the `LinearOptics` point, in its mode order, and
# the decoupled position variance of mode i is `beta[i] * emit[i]`. `sigma`, the deprecated
# spelling of both since stage 3, was removed in the API cleanup (owner decision 6, 2026-12-05)
# and is refused by name; the stored form an older tree or snapshot holds is refused on every
# route too since plan step 4 (the owner's ruling of 2026-12-05, `_REMOVED_STORED_KEYS`; until
# then it compiled as before and was refused beside `emit`). The radiation element stores `emit`
# and derives its excitation amplitudes at compile; an omitted `is_excitation` follows the
# emittance. One table holds every deprecated spelling of the campaign, and the testset "every
# deprecated spelling of the campaign warns once ..." here is its one tripwire.
# Every helper carries the `_ei_` prefix.

# Pins computed on the unchanged source (ae2c764, Julia 1.12.4) by
# result/api_migration_2026_12_01/stage3/head_pins.jl: the compiled fields (`_ei_fields`) of legacy
# radiation spellings on the explicit streams `_EI_ID0 + k`. Since the API cleanup removed the keyword
# `sigma` (owner decision 6) and plan step 4 refused its stored form everywhere (the owner's ruling of
# 2026-12-05), the `sigma` labels are built in the replacement the refusal writes out (`_ei_emit_form`:
# `emit = sigma .^ 2 ./ beta`, none for the all-negative sentinel), and their pins hold to the excitation's
# rounding (`_EI_EXCITATION_RTOL`), every other field exactly. They hold in any process: the compile forms
# them from the stored numbers with no reduction (measured identical under `--check-bounds=yes` and without it). The beams are pinned
# differently, against their own standardized draw (`_ei_expected_beam`): the draw's standardizing
# sums are `@simd` reductions, which a process without `--check-bounds=yes` vectorizes (reassociating
# them, at a width the CPU decides) and Pkg.test's `--check-bounds=yes` runs in order, so a stored
# coordinate digest of one seed and stream is not portable. Measured on ae2c764 itself: all seven
# digests head_pins.jl takes differ between the two settings (stage-3 record).
const _EI_ID0 = UInt64(0x00a7_3000)
const _EI_HEAD_RADIATION = Dict(
    "rad_sigma_f64" => (true, true, (0.9048374180359595, 0.951229424500714, 0.9672161004820059), (0.0005109087154939776, 0.0007298695935628252, -0.00014597391871256504, 0.0002467874641406769, 0.00027420829348964097, 2.74208293489641e-5, 0.0005079094996882112, 0.00046173590880746473, -2.308679544037324e-5), (0.01, -0.02, 0.03, -0.04), (0.05, -0.06, 0.07, -0.08), (0.01, 0.02, -0.015, 0.005, XY_MODEA), 0x0000000000a7300b),
    "rad_sigma_f32" => (true, true, (0.9048374f0, 0.9512294f0, 0.9672161f0), (0.0005109087f0, 0.0007298696f0, -0.00014597391f0, 0.00024678747f0, 0.00027420832f0, 2.7420832f-5, 0.0005079095f0, 0.0004617359f0, -2.3086795f-5), (0.01f0, -0.02f0, 0.03f0, -0.04f0), (0.05f0, -0.06f0, 0.07f0, -0.08f0), (0.01f0, 0.02f0, -0.015f0, 0.005f0, XY_MODEA), 0x0000000000a7300c),
    "rad_default" => (true, false, (0.999000499833375, 0.999000499833375, 0.9980019986673331), (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0, XY_MODEA), 0x0000000000a7300d),
    "rad_optics2_sigma" => (true, true, (0.999750031247396, 0.9998000199986667, 0.9995001249791693), (2.123999073210093e-6, 2.6549988415126158e-6, -7.964996524537847e-7, 1.6998300141658165e-7, 2.3608750196747454e-6, 4.721750039349491e-7, 0.0018968923532583577, 2.0867902676109545e-5, -1.0433951338054774e-6), (0.001, -0.002, 0.0005, -0.00025), (0.003, -0.001, 0.002, 0.0005), (0.02, 0.01, -0.03, 0.04, XY_MODEB), 0x0000000000a7300e),
    "rad_zero_sigma" => (true, true, (0.9900498337491681, 0.9900498337491681, 0.9801986733067553), (0.0, 0.0, -0.0, 0.0, 0.0, -0.0, 0.0, 0.0, -0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0, XY_MODEA), 0x0000000000a7300f),
    "rad_sentinel" => (true, false, (0.9900498337491681, 0.9900498337491681, 0.9801986733067553), (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0, XY_MODEA), 0x0000000000a73010),
    "rad_diffusion_sigma" => (false, true, (0.9900498337491681, 0.9950124791926823, 0.9801986733067553), (0.00014071718691490638, 0.00014071718691490638, -1.407171869149064e-5, 0.00019950104010587962, 9.975052005293981e-5, -1.9950104010587964e-5, 0.0005940497013121808, 0.00019801656710406027, -0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0, XY_MODEA), 0x0000000000a73011),
)

# The compiled radiation element's fields, in the pins' order.
_ei_fields(op) = (op.is_damping, op.is_excitation, op.damping, op.excitation,
                  (op.zeta.zeta1, op.zeta.zeta2, op.zeta.zeta3, op.zeta.zeta4),
                  (op.eta.eta1, op.eta.eta2, op.eta.eta3, op.eta.eta4),
                  (op.coupling.r1, op.coupling.r2, op.coupling.r3, op.coupling.r4, op.coupling.mode), op.rng_id)

# The refusal text of a call: the ArgumentError as `showerror` prints it, "ACCEPTED" when the
# call returns, the type and message of any other exception. Rendered after the `catch`, not
# inside it (docs/todo.md, the Julia 1.12.4 render loop on a `missing` callee).
function _ei_refusal(f)
    err = try
        f()
        nothing
    catch e
        e
    end
    err === nothing && return "ACCEPTED"
    err isa ArgumentError && return sprint(showerror, err)
    return "NOT AN ArgumentError: " * sprint(showerror, err)
end

# Run `f` under the pins' global counter-RNG state and restore the caller's afterwards.
function _ei_with_rng(f)
    seed, method = Octopus.global_rng_seed(), Octopus.global_rng_method()
    set_global_rng!(seed=0x5eed_0003, method=:philox)
    try
        return f()
    finally
        set_global_rng!(; seed=seed, method=method)
    end
end

# The pins' fixtures. `_EI_EMIT` is `_EI_SIGMA .^ 2 ./ _EI_BETA` in its first entry only
# (1.128125e-8 = 9.5e-5^2 / 0.8); the other two are rounded literals (8.5e-6^2 / 0.072 =
# 1.0034722222222222e-9 and 0.06^2 / 90.9 = 3.96039603960396e-5), so the two fixtures are not one
# beam in two spellings, and no assertion relies on the identity (every joint use is a pair refusal
# or a separate arm). `_ei_point(form)` is a coupled, dispersive point.
const _EI_SIGMA = (9.5e-5, 8.5e-6, 0.06)
const _EI_EMIT = (1.128125e-8, 1.0e-9, 4.0e-5)
const _EI_BETA = (0.8, 0.072, 90.9)
const _EI_ALPHA = (0.3, -0.2, 0.05)
_ei_point(form=1) = LinearOptics(; beta=_EI_BETA, alpha=_EI_ALPHA, R=(0.02, 0.01, -0.03, 0.04),
                                 zeta=(0.001, -0.002, 0.0005, -0.00025), eta=(0.003, -0.001, 0.002, 0.0005), form=form)
const _EI_RAD_FLAT = (damping_turns=(10.0, 20.0, 30.0), beta=(0.7, 0.9, 1.1), alpha=(0.2, -0.1, 0.05),
                      zeta=(0.01, -0.02, 0.03, -0.04), eta=(0.05, -0.06, 0.07, -0.08), R=(0.01, 0.02, -0.015, 0.005))

# The beams and radiation specs of the pins, built exactly as head_pins.jl built them.
function _ei_head_beam(label)
    T = endswith(label, "f32") ? Float32 : Float64
    return _ei_with_rng() do
        label in ("emit_sigma_f64", "emit_sigma_f32") ?
            Beam(1000, CPUThreadsBackend, T; beta=_EI_BETA, alpha=_EI_ALPHA, emit=_EI_SIGMA .^ 2 ./ _EI_BETA,
                 rng_id=_EI_ID0 + (T === Float64 ? 1 : 2)) :
        label in ("default_f64", "default_f32") ?
            Beam(1000, CPUThreadsBackend, T; beta=(2.0, 3.0, 5.0), alpha=(0.1, 0.2, 0.0),
                 rng_id=_EI_ID0 + (T === Float64 ? 3 : 4)) :
        label == "emit_f32" ? Beam(1000, CPUThreadsBackend, T; beta=_EI_BETA, emit=_EI_EMIT, rng_id=_EI_ID0 + 7) :
        error("no pinned beam $(label)")
    end
end
# The beam `_ei_head_beam(label)` builds, recomputed from its own standardized draw by the normalization
# of ae2c764's `_normalize_sigma!` -- per plane px = (s / beta) * (px - alpha * x), then x = s * x, in the
# coordinate type -- with s = 1 for no size keyword or sqrt(beta * emit) formed in T (`_normalize_emit!`);
# the `emit_sigma` labels are the former `sigma` fixtures (`emit = _EI_SIGMA .^ 2 ./ _EI_BETA` since the
# API cleanup removed the keyword), whose s is the old size to rounding. None of these fixtures has an initial map or an offset. Process-independent: both
# sides take the same draw.
function _ei_expected_beam(label)
    T = endswith(label, "f32") ? Float32 : Float64
    id, beta, alpha, s = label in ("emit_sigma_f64", "emit_sigma_f32") ?
        (_EI_ID0 + (T === Float64 ? 1 : 2), _EI_BETA, _EI_ALPHA, map((b, e) -> sqrt(T(b) * T(e)), _EI_BETA, _EI_SIGMA .^ 2 ./ _EI_BETA)) :
        label in ("default_f64", "default_f32") ? (_EI_ID0 + (T === Float64 ? 3 : 4), (2.0, 3.0, 5.0), (0.1, 0.2, 0.0), (one(T), one(T), one(T))) :
        label == "emit_f32" ? (_EI_ID0 + 7, _EI_BETA, (0.0, 0.0, 0.0), map((b, e) -> sqrt(T(b) * T(e)), _EI_BETA, _EI_EMIT)) :
        error("no recomputed beam $(label)")
    rep = _ei_with_rng(() -> Octopus._standard_gaussian_rep(CPUThreadsBackend, T, 1000; rng_id=id))
    X = [copy(Array(a)) for a in coordinate_arrays(rep)]
    for (k, (i, j)) in enumerate(((1, 2), (3, 4), (5, 6)))
        b, a = T(beta[k]), T(alpha[k])
        X[j] .= (s[k] / b) .* (X[j] .- a .* X[i])
        X[i] .*= s[k]
    end
    return Tuple(X)    # compared with the tuple `map(Array, coordinate_arrays(beam))`
end
function _ei_head_radiation(label)
    id = _EI_ID0 + Dict("rad_sigma_f64" => 11, "rad_sigma_f32" => 12, "rad_default" => 13, "rad_optics2_sigma" => 14,
                        "rad_zero_sigma" => 15, "rad_sentinel" => 16, "rad_diffusion_sigma" => 17)[label]
    label == "rad_sigma_f64" && return _ei_emit_form(LumpedRadSpec{Float64}(; _EI_RAD_FLAT..., rng_id=id), (1.2e-3, 0.8e-3, 2.0e-3))
    label == "rad_sigma_f32" && return _ei_emit_form(LumpedRadSpec{Float32}(; _EI_RAD_FLAT..., rng_id=id), (1.2e-3, 0.8e-3, 2.0e-3))
    label == "rad_default" && return LumpedRadSpec(; damping_turns=(1000.0, 1000.0, 500.0), rng_id=id)
    label == "rad_optics2_sigma" && return _ei_emit_form(LumpedRadSpec(; damping_turns=(4000.0, 5000.0, 2000.0),
                                                                         optics=_ei_point(2), rng_id=id), _EI_SIGMA)
    label == "rad_zero_sigma" && return _ei_emit_form(LumpedRadSpec(; damping_turns=(100.0, 100.0, 50.0), beta=(1.0, 2.0, 3.0),
                                                                      rng_id=id), (0.0, 0.0, 0.0))
    label == "rad_sentinel" && return _ei_emit_form(LumpedRadSpec(; damping_turns=(100.0, 100.0, 50.0), rng_id=id), (-1.0, -1.0, -1.0))
    return _ei_emit_form(LumpedRadSpec(; damping_turns=(100.0, 200.0, 50.0), beta=(1.0, 2.0, 3.0), alpha=(0.1, 0.2, 0.0),
                                        tracking_method=Diffusion6DMap(), rng_id=id), (1.0e-3, 2.0e-3, 3.0e-3))
end
# A radiation spec the removed keyword `sigma = s` built before the API cleanup, in the replacement its
# stored form's refusal writes out (plan step 4): the friendly spec (built without a size) with
# `emit = s .^ 2 ./ beta` -- formed in Float64 from the spec's stored beta and stored in its numeric type, as
# `LumpedRadSpec{T}(; emit)` stores it -- or, for the all-negative sentinel, the old off switch, the spec as it
# is (no emittance: damping only).
function _ei_emit_form(spec, s)
    all(<(0), s) && return spec
    p = copy(Octopus.params(spec))
    T = Octopus.numeric_type(spec)
    p[:emit] = map((x, b) -> T(Float64(x)^2 / Float64(b)), s, p[:beta])
    return ElementSpec{:lumped_radiation}(p)
end
# The excitation of a pinned `sigma` label rebuilt through `emit`: sqrt(T(beta) * T(emit)) in place of the
# stored size, so an amplitude may move by the rounding of the emittance's square and of its product with
# beta in T. Measured 2026-12-06 on this tree (plan step 4, unit B2, recorded in the batch record):
# 0 ulps on all seven labels, every amplitude rounding back to the pinned size; that is a property of
# these values, not an identity of the code, so the stated tolerance is 8 ulps of T on every nonzero entry.
const _EI_EXCITATION_RTOL = 8

# The coordinates as a 6 x n Float64 matrix, and their population second moments about the
# sample mean (divided by n, as `_standardize!` and `beam_statistics` divide).
_ei_matrix(b) = permutedims(reduce(hcat, (Float64.(Array(a)) for a in coordinate_arrays(b))))
function _ei_moments(X)
    Xc = X .- sum(X; dims=2) ./ size(X, 2)
    return Xc * Xc' ./ size(X, 2)
end
# The largest deviation of a covariance from a reference, entry by entry, in units of
# sqrt(Sigma_ii Sigma_jj): the scale the sampling error of a correlation is stated in.
_ei_normalized_deviation(S, Sigma) = maximum(abs.(S .- Sigma) ./ sqrt.(diag(Sigma) * diag(Sigma)'))

# The map part W = M_zeta M_eta V_form(R) of a point's normalizer as a 6 x 6 Float64 matrix:
# the runtime maps applied to the unit vectors in the order `Beam` applies them (coupling,
# momentum dispersion, crab dispersion), on the point's numbers rounded to `T`, the numbers a
# `T` beam is built from. The decoupled coordinates of a beam are `W \ X`.
function _ei_map_matrix(o::LinearOptics, ::Type{T}) where {T}
    r, eta, zeta = (map(v -> Float64(T(v)), x) for x in (o.twiss.R, o.dispersion.eta, o.dispersion.zeta))
    ops = (Octopus.XYCoupling(Symplectic6DMap(), r..., o.twiss.form == 1 ? XY_MODEA : XY_MODEB),
           Octopus.MomentumDispersion(Symplectic6DMap(), eta...), Octopus.CrabDispersion(Symplectic6DMap(), zeta...))
    W = zeros(6, 6)
    for k in 1:6
        u = ntuple(i -> i == k ? 1.0 : 0.0, 6)
        for op in ops
            u = op(u...)
        end
        W[:, k] .= u
    end
    return W
end

# A CPU policy that counts its activations: a refused `Beam` must not have activated it.
struct _EICountingPolicy <: Octopus.AbstractExecutionPolicy
    activations::Base.RefValue{Int}
end
Octopus.description(::Type{_EICountingPolicy}) =
    "Test-only CPU policy that counts Beam activations (the emittance interface's refusal probes)."
Octopus.backend_type(::_EICountingPolicy) = CPUThreadsBackend
function Octopus.activate_policy!(policy::_EICountingPolicy)
    policy.activations[] += 1
    return policy
end

# The warnings of a log capture (until the API cleanup: the deprecation records only).
_ei_warnings(logs) = filter(l -> l.level >= Base.CoreLogging.Warn, logs)   # every warning: no deprecated spelling is left to print one
# A small lattice for the retired task constructors' probes (API migration stage 5): a fresh object per call.

# Every compiled field of a radiation element but its stream.
_ei_physics(op) = _ei_fields(op)[1:end-1]

# A deterministic beam-like start for radiation tracking, `n` particles.
function _ei_rep(n, ::Type{T}=Float64) where {T}
    s(scale, phase) = T[scale * sin(0.7 * i + phase) for i in 1:n]
    return Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9), s(1.0e-5, 1.2), s(1.0e-3, 2.1), s(1.0e-4, 2.5))
end
_ei_track(op, rep, turns; policy=CPUThreadsExecutionPolicy()) =
    (track!(rep, op, turns; policy=policy); map(a -> Array(a), coordinate_arrays(rep)))

@testset "Emittance interface: a Gaussian Beam's emit is the geometric rms emittance of the point's decoupled modes, in its mode order, in both forms" begin
    # The convention (LinearOptics docstring): emit = (eps1, eps2, eps3) are the rms emittances of the
    # decoupled modes of N = M_zeta M_eta V_form(R) B(beta, alpha), mode i being the column pair i of N,
    # so mode i's decoupled position variance is beta[i] * emit[i] and the laboratory second moments are
    # N diag(eps1, eps1, eps2, eps2, eps3, eps3) N'. The point couples strongly (1 + det R = 1.08) and
    # disperses with h != 1, and the transverse emittances differ tenfold, so neither an exchanged mode
    # order nor a "normalized emittance" reading (no beta) can pass.
    n = 200_000
    e = (2.0e-8, 2.0e-9, 4.0e-5)
    tunes = (2pi * 0.228, 2pi * 0.210, 2pi * 0.01)
    for form in (1, 2), T in (Float64, Float32)
        @testset let form = form, T = T
            o = LinearOptics(; beta=(0.8, 1.6, 90.0), alpha=(0.4, -0.3, 0.1), R=(0.3, 0.2, -0.25, 0.1), form=form,
                             zeta=(0.002, -0.001, 0.0008, 0.0004), eta=(0.3, -0.05, 0.1, 0.02), mu=(0.0, 0.0, 0.0), frame=:ei)
            b = Beam(n, CPUThreadsBackend, T; optics=o, emit=e, cutoff=Inf, rng_id=_EI_ID0 + 30 + 2form + (T === Float32))
            X = _ei_matrix(b)
            # (P1) The decoupled position variances, a rounding-level statement: every drawn coordinate is
            # standardized to unit population variance before sqrt(beta * emit) scales it. Float32: the
            # roundings of the standardizing sums (pairwise, about log2(n) = 18 ulps at worst), of the scale
            # and of the three maps, inside 64 eps(Float32); the inverse runs in Float64.
            S_dec = _ei_moments(_ei_map_matrix(o, T) \ X)
            rtol = T === Float64 ? 1.0e-12 : 64 * eps(Float32)
            for i in 1:3
                @test isapprox(S_dec[2i - 1, 2i - 1], Float64(T(o.twiss.beta[i])) * Float64(T(e[i])); rtol=rtol)
            end
            # (P2, P3) The laboratory second moments against the matched covariance the analysis derives from
            # the map built on the point. The standardization fixes every drawn coordinate's mean and variance,
            # so what remains is the sample correlation of independent draws, at most sqrt(2 / n) per normalized
            # entry; 8 / sqrt(n) is 5.7 of those. The analysis presents form 1, the x-dominant mode first, so a
            # form-2 point's emittances enter it with modes 1 and 2 exchanged; the other order must miss by O(1).
            res = analyze(TwissDispersionAnalysis(), Linear6DSpec(o, advance_phase(o, tunes)))
            ordered, swapped = form == 1 ? (e, (e[2], e[1], e[3])) : ((e[2], e[1], e[3]), e)
            S = _ei_moments(X)
            @test _ei_normalized_deviation(S, matched_covariance(res, ordered)) < 8 / sqrt(n)
            @test _ei_normalized_deviation(S, matched_covariance(res, swapped)) > 100 / sqrt(n)
        end
    end
end

@testset "Emittance interface: a Beam refuses an invalid emit by name before any stream, claim or policy effect" begin
    # Unfixed (ae2c764) emit reached `sqrt` unchecked: a negative entry raised a DomainError AFTER the policy
    # was activated and the stream taken (the F-187 class), NaN and Inf built non-finite coordinates in
    # silence, as did a Float64 entry beyond floatmax(Float32) in a Float32 beam, a Bool entry was read as
    # 0 or 1, and a String entry died in a MethodError. Zero is valid: a zero-size plane.
    bad = (((-1.0e-8, 1.0e-9, 4.0e-5), Float64, "emit[1]"), ((NaN, 1.0e-9, 4.0e-5), Float64, "emit[1]"),
           ((1.0e-8, Inf, 4.0e-5), Float64, "emit[2]"), ((1.0e-8, 1.0e-9, 1.0e40), Float32, "emit[3]"),
           ((true, 1.0e-9, 4.0e-5), Float64, "emit[1]"), ((1.0e-8, "1e-9", 4.0e-5), Float64, "emit[2]"),
           ((1.0e-8, 1.0e-9), Float64, "emit"))
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)      # what the next automatic consumer receives
    for (em, T, name) in bad
        @testset let emit = em, T = T
            msg = _ei_refusal(() -> Beam(16, CPUThreadsBackend, T; beta=_EI_BETA, emit=em))
            @test occursin(name, msg) && !startswith(msg, "NOT AN")
        end
    end
    @test Octopus.next_rng_id!() == would_be                              # the refusals took no automatic stream
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    activations = Ref(0)
    for (em, T, _) in bad
        @test _ei_refusal(() -> Beam(16, CPUThreadsBackend, T; beta=_EI_BETA, emit=em, rng_id=rid)) != "ACCEPTED"
        @test !Octopus._rng_id_held(rid)                                  # and claimed no explicit one
        T === Float64 && @test _ei_refusal(() -> Beam(16, _EICountingPolicy(activations); beta=_EI_BETA, emit=em)) != "ACCEPTED"
    end
    @test activations[] == 0                                              # nor activated the policy
    @test Beam(16, _EICountingPolicy(activations); beta=_EI_BETA, emit=_EI_EMIT) isa Beam
    @test activations[] == 1                                              # anti-vacuity: a valid call activates it
    @test Beam(16, CPUThreadsBackend; beta=_EI_BETA, emit=_EI_EMIT, rng_id=rid) isa Beam
    @test Octopus._rng_id_held(rid)                                       # ... and claims its stream
    # Zero is a request: a zero-size plane, the others drawn.
    b0 = Beam(1000, CPUThreadsBackend; beta=_EI_BETA, alpha=_EI_ALPHA, emit=(0.0, 1.0e-9, 4.0e-5))
    @test all(iszero, b0.rep.x) && all(iszero, b0.rep.px) && !all(iszero, b0.rep.y) && !all(iszero, b0.rep.pz)
    # Integer, Float32 and Float64 entries convert per the coordinate type; a vector is a tuple.
    for T in (Float64, Float32)
        a, c, v = (_ei_with_rng(() -> Beam(64, CPUThreadsBackend, T; beta=_EI_BETA, emit=em, rng_id=_EI_ID0 + 41))
                   for em in ((1, 2, 3), (1.0f0, 2.0, 3), [1.0, 2.0, 3.0]))
        @test coordinate_arrays(a) == coordinate_arrays(c) == coordinate_arrays(v)
    end
end

@testset "Emittance interface: the unit default and the emit path build the unchanged source's beams, in silence" begin
    # Neither size keyword: unit decoupled position sizes, `_normalize_sigma!` with (1, 1, 1), bit for bit
    # ae2c764's normalization of the beam's own draw (`_ei_expected_beam`; the trees are compared by the
    # stage-0 instrument, exact), typed and untyped, and no warning. The emit path keeps its arithmetic too,
    # the former sigma fixtures included (`emit_sigma_*`, moved to emit by the API cleanup).
    for label in ("default_f64", "default_f32", "emit_f32", "emit_sigma_f64", "emit_sigma_f32")
        @testset let label = label
            logs, b = Test.collect_test_logs(() -> _ei_head_beam(label))
            @test map(Array, coordinate_arrays(b)) == _ei_expected_beam(label)
            @test isempty(filter(l -> l.level >= Base.CoreLogging.Warn, logs))
        end
    end
    # emit = 1 ./ beta is the unit default to rounding, not bit for bit: sqrt(beta * (1 / beta)) need not
    # be 1. Per coordinate the scale differs by at most two roundings and the slope by three, inside 4 eps(T).
    for T in (Float64, Float32)
        unit = _ei_with_rng(() -> Beam(1000, CPUThreadsBackend, T; beta=_EI_BETA, alpha=_EI_ALPHA, rng_id=_EI_ID0 + 40))
        inverse = _ei_with_rng(() -> Beam(1000, CPUThreadsBackend, T; beta=_EI_BETA, alpha=_EI_ALPHA,
                                          emit=map(b -> 1 / T(b), _EI_BETA), rng_id=_EI_ID0 + 40))
        for (a, c) in zip(coordinate_arrays(unit), coordinate_arrays(inverse))
            @test all(abs.(a .- c) .<= 4 * eps(T) .* max.(abs.(a), abs.(c)))
        end
    end
end

@testset "Emittance interface: the Beam and LumpedRadSpec keyword sigma is refused by name with emit written out, before any stream, claim or policy effect, and in silence" begin
    # The API cleanup (owner decision 6, 2026-12-05, docs/history/owner_decisions_2026_12_05.md): the size
    # `sigma`, deprecated for `emit` since API migration stage 3, is removed from both constructors and refused
    # by name, the replacement `emit = sigma .^ 2 ./ beta` written out; nothing is built and nothing warns
    # before the refusal. Unfixed (45cd7cf) both built with a once-per-process deprecation warning.
    stamp = "removed in the API cleanup (owner decision 6, 2026-12-05)"
    policy = _EICountingPolicy(Ref(0))
    box = (; lower=ntuple(_ -> -1.0, 6), upper=ntuple(_ -> 1.0, 6))
    beam_calls = ("untyped" => () -> Beam(16, CPUThreadsBackend; beta=_EI_BETA, sigma=_EI_SIGMA),
                  "Float32" => () -> Beam(16, CPUThreadsBackend, Float32; beta=_EI_BETA, sigma=_EI_SIGMA),
                  "policy" => () -> Beam(16, policy; beta=_EI_BETA, alpha=_EI_ALPHA, sigma=_EI_SIGMA),
                  "optics" => () -> Beam(16, CPUThreadsBackend; optics=_ei_point(2), sigma=_EI_SIGMA),
                  "beside emit" => () -> Beam(16, policy; sigma=_EI_SIGMA, emit=_EI_EMIT),
                  "unit default" => () -> Beam(16, policy; sigma=(1.0, 1.0, 1.0)),
                  "uniform" => () -> Beam(16, policy; sigma=_EI_SIGMA, distribution=:uniform, box...),
                  "grid" => () -> Beam(policy; sigma=_EI_SIGMA, grid_size=ntuple(_ -> 2, 6), box...))
    rad = (; damping_turns=(100.0, 100.0, 50.0), beta=(1.0, 2.0, 3.0))
    template = LumpedRadSpec(; rad..., emit=_EI_EMIT, name="EI_RM_TPL", rng_id=_EI_ID0 + 80)
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    rad_calls = ("untyped" => () -> LumpedRadSpec(; rad..., sigma=_EI_SIGMA),
                 "Float32" => () -> LumpedRadSpec{Float32}(; rad..., sigma=_EI_SIGMA),
                 "optics" => () -> LumpedRadSpec(; damping_turns=rad.damping_turns, optics=_ei_point(2), sigma=_EI_SIGMA),
                 "sentinel" => () -> LumpedRadSpec(; rad..., sigma=(-1.0, -1.0, -1.0)),
                 "beside emit" => () -> LumpedRadSpec(; rad..., emit=_EI_EMIT, sigma=_EI_SIGMA),
                 "malformed" => () -> LumpedRadSpec(; rad..., sigma=(1.0e-4, 1.0e-5)),
                 "explicit stream" => () -> LumpedRadSpec{Float64}(; rad..., sigma=_EI_SIGMA, rng_id=rid),
                 "class form" => () -> LumpedRadSpec(template; name="EI_RM_CF", sigma=_EI_SIGMA))
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    for (who, calls) in (("Beam", beam_calls), ("LumpedRadSpec", rad_calls)), (label, f) in calls
        @testset let spelling = "$(who) sigma, $(label)"
            logs, msg = Test.collect_test_logs(() -> _ei_refusal(f))
            @test startswith(msg, "ArgumentError: the `$(who)` keyword `sigma` was $(stamp)")
            @test occursin("give emit = sigma .^ 2 ./ beta (with optics = o: sigma .^ 2 ./ o.twiss.beta)", msg)
            who == "LumpedRadSpec" && @test occursin("omit emit for damping only", msg)
            @test isempty(logs)                                           # nothing warns before the refusal
        end
    end
    @test Octopus.next_rng_id!() == would_be                              # no automatic stream taken
    @test !Octopus._rng_id_held(rid)                                      # no explicit one claimed
    @test policy.activations[] == 0                                       # the policy never activated
    @test Octopus.params(template)[:emit] === _EI_EMIT                    # the class form's template untouched
    # The moved fixture: the former `sigma` beams of the pins are `emit = _EI_SIGMA .^ 2 ./ _EI_BETA` now. Their
    # decoupled scales sqrt(beta * emit), formed in T, are the old sizes to rounding: bit for bit in Float64,
    # one ulp off in Float32's third plane (the move declared in the cleanup's record).
    e = _EI_SIGMA .^ 2 ./ _EI_BETA
    @test map((b, x) -> sqrt(b * x), _EI_BETA, e) === _EI_SIGMA
    s32 = map((b, x) -> sqrt(Float32(b) * Float32(x)), _EI_BETA, e)
    @test s32[1:2] === map(Float32, _EI_SIGMA[1:2]) && s32[3] === nextfloat(Float32(_EI_SIGMA[3]))
end

@testset "Emittance interface: a two-component Beam alpha is refused by name with the three-component form written out, on every distribution, before any effect" begin
    # The API cleanup (owner decision 6, 2026-12-05): `alpha = (alpha_x, alpha_y)`, read as (alpha_x, alpha_y, 0)
    # behind a silent Base.depwarn since before the API migration, is removed and refused by name. Unfixed
    # (45cd7cf) the Gaussian form built with alpha_z = 0 and the bounded forms accepted a neutral (0, 0).
    stamp = "removed in the API cleanup (owner decision 6, 2026-12-05)"
    policy = _EICountingPolicy(Ref(0))
    box = (; lower=ntuple(_ -> -1.0, 6), upper=ntuple(_ -> 1.0, 6))
    calls = ("Gaussian" => () -> Beam(16, policy; beta=_EI_BETA, alpha=(0.3, -0.2), emit=_EI_EMIT),
             "Float32" => () -> Beam(16, CPUThreadsBackend, Float32; alpha=(0.3, -0.2)),
             "neutral" => () -> Beam(16, policy; alpha=(0.0, 0.0)),
             "vector" => () -> Beam(16, policy; alpha=[0.3, -0.2]),
             "uniform" => () -> Beam(16, policy; alpha=(0.0, 0.0), distribution=:uniform, box...),
             "grid" => () -> Beam(policy; alpha=(0.0, 0.0), grid_size=ntuple(_ -> 2, 6), box...))
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    for (label, f) in calls
        @testset let spelling = label
            logs, msg = Test.collect_test_logs(() -> _ei_refusal(f))
            @test startswith(msg, "ArgumentError: a two-component `Beam` `alpha` was $(stamp)")
            @test occursin("give the three components, alpha = (alpha_x, alpha_y, alpha_z)", msg) &&
                  occursin("alpha_z = 0 is what the two-component form read", msg)
            @test isempty(logs)
        end
    end
    @test Octopus.next_rng_id!() == would_be && policy.activations[] == 0
    # Three components build; any other length is the generic shape refusal naming the keyword.
    @test Beam(16, CPUThreadsBackend; alpha=(0.3, -0.2, 0.0)) isa Beam
    @test startswith(_ei_refusal(() -> Beam(16, CPUThreadsBackend; alpha=(0.1, 0.2, 0.3, 0.4))),
                     "ArgumentError: Beam keyword alpha expects 3 values, got 4")
end

@testset "Emittance interface: LumpedRadSpec stores emit and derives the excitation amplitudes at compile, per placement" begin
    # The spec stores the emittance, and the compile forms sigma = sqrt(beta * emit) in the element's type T
    # before the unchanged `_radiation_excitation`. So the compiled excitation is that function of the sizes
    # sqrt.(T.(beta) .* T.(emit)) formed in T (an identity of the code: a Float64 sqrt handed to a Float32
    # element is another rounding; until plan step 4 refused the stored sigma everywhere the oracle was a spec
    # storing those sizes, which reached the same function), and a beta override on an emit placement keeps the
    # emittance. Unfixed (ae2c764) emit was an unread keyword: no excitation at all.
    e = (2.0e-6, 3.0e-7, 4.0e-6)
    for T in (Float64, Float32)
        @testset let T = T
            spec = LumpedRadSpec{T}(; _EI_RAD_FLAT..., emit=e)
            p = Octopus.params(spec)
            @test p[:emit] === map(T, e) && !haskey(p, :sigma) && !haskey(p, :is_excitation)
            op = compile_runtime(spec)
            sizes = map((b, x) -> sqrt(T(b) * T(x)), _EI_RAD_FLAT.beta, e)
            scale = map(t -> sqrt(-expm1(-T(2) / T(t))), _EI_RAD_FLAT.damping_turns)
            @test op.excitation === Octopus._radiation_excitation(scale, map(T, _EI_RAD_FLAT.beta), map(T, _EI_RAD_FLAT.alpha), sizes)
            @test op.damping === map(t -> exp(-one(T) / T(t)), _EI_RAD_FLAT.damping_turns)
            @test op.is_excitation && all(!iszero, op.excitation)
            # the emittance moves every coefficient: the amplitude, the slope and the alpha term of each plane
            @test all(compile_runtime(LumpedRadSpec{T}(; _EI_RAD_FLAT..., emit=2 .* e)).excitation .!= op.excitation)
            # the optics spelling is the flat one
            o = LinearOptics(; beta=_EI_RAD_FLAT.beta, alpha=_EI_RAD_FLAT.alpha, R=_EI_RAD_FLAT.R,
                             zeta=_EI_RAD_FLAT.zeta, eta=_EI_RAD_FLAT.eta)
            @test _ei_physics(compile_runtime(LumpedRadSpec{T}(; damping_turns=_EI_RAD_FLAT.damping_turns, optics=o, emit=e))) ===
                  _ei_physics(op)
        end
    end
    # A beta override on the placement: the emit placement keeps its emittance (the equilibrium a^2 / (1 - d^2)
    # of each plane, divided by the new beta, is the stored emit). (Its former twin, a stored-sigma placement
    # keeping its size, left with the stored form in plan step 4.)
    beta2 = (4.0, 0.5, 9.0)
    e_spec = LumpedRadSpec(; _EI_RAD_FLAT..., emit=e, name="EI_RE")
    ents = line_entries(BeamLine("EI_PLACE", e_spec))
    ents[1].beta = beta2
    op_e = compile_runtime(ents[1])
    @test _ei_physics(op_e) === _ei_physics(compile_runtime(LumpedRadSpec(; _EI_RAD_FLAT..., beta=beta2, emit=e)))
    scale = map(t -> sqrt(-expm1(-2 / t)), _EI_RAD_FLAT.damping_turns)
    for i in 1:3
        @test (op_e.excitation[3i - 2] / scale[i])^2 / beta2[i] ≈ e[i] rtol = 1.0e-14
    end
    @test op_e.excitation[1] != compile_runtime(e_spec).excitation[1]
    # A knob emittance resolves at compile and moves with the knob: four times the emittance, twice the amplitude.
    @knob ei_s3.e1 = 2.0e-6
    k_spec = LumpedRadSpec(; _EI_RAD_FLAT..., emit=(@knob_expr(ei_s3.e1), 3.0e-7, 4.0e-6))
    k1 = compile_runtime(k_spec)
    @test _ei_physics(k1) === _ei_physics(compile_runtime(LumpedRadSpec(; _EI_RAD_FLAT..., emit=e)))
    set_knob!("ei_s3.e1", 8.0e-6)
    @test compile_runtime(k_spec).excitation[1] == 2 * k1.excitation[1]
end

@testset "Emittance interface: an emit radiation element tracks to the matched equilibrium beta * emit, and its disabled components stay disabled" begin
    # The equilibrium of x' = d x + a n is a^2 / (1 - d^2), and 1 - d^2 = -expm1(-2 / tau) is the square of
    # the compiled scale, so each decoupled position variance tends to beta * emit. Tracked from the origin
    # for 8 damping times of the slowest plane the transient d^(2t) is 1e-7; n = 16384 particles give a
    # sample variance the relative standard deviation sqrt(2 / n) = 0.011, and the bound is 5 of those.
    # Unfixed (ae2c764) the emittance was unread and every variance stayed zero.
    n = 16_384
    e = (2.0e-8, 2.0e-9, 4.0e-5)
    o = LinearOptics(; beta=(0.8, 1.6, 90.0), alpha=(0.4, -0.3, 0.1), R=(0.3, 0.2, -0.25, 0.1),
                     zeta=(0.002, -0.001, 0.0008, 0.0004), eta=(0.3, -0.05, 0.1, 0.02))
    tau = (200.0, 300.0, 150.0)
    op = compile_runtime(LumpedRadSpec(; damping_turns=tau, optics=o, emit=e))
    X = _ei_track((op,), Phase6DRep(ntuple(_ -> zeros(n), 6)...), 2400)
    S = _ei_moments(_ei_map_matrix(o, Float64) \ permutedims(reduce(hcat, X)))
    for i in 1:3
        @test abs(S[2i - 1, 2i - 1] / (o.twiss.beta[i] * e[i]) - 1) < 5 * sqrt(2 / n)
    end
    # Damping6DMap, or is_excitation = false: the damping-only element, tracked bit for bit.
    damp = compile_runtime(LumpedRadSpec(; damping_turns=tau, optics=o))
    @test damp.is_damping && !damp.is_excitation
    for spec in (LumpedRadSpec(; damping_turns=tau, optics=o, emit=e, tracking_method=Damping6DMap()),
                 LumpedRadSpec(; damping_turns=tau, optics=o, emit=e, is_excitation=false))
        logs, c = Test.collect_test_logs(() -> compile_runtime(spec))
        @test c.is_damping && !c.is_excitation && isempty(filter(l -> l.level >= Base.CoreLogging.Warn, logs))
        @test _ei_track((c,), _ei_rep(64), 5) == _ei_track((damp,), _ei_rep(64), 5)
    end
    # Diffusion6DMap, or is_damping = false: excitation only, the same amplitudes.
    for spec in (LumpedRadSpec(; damping_turns=tau, optics=o, emit=e, tracking_method=Diffusion6DMap()),
                 LumpedRadSpec(; damping_turns=tau, optics=o, emit=e, is_damping=false))
        c = compile_runtime(spec)
        @test !c.is_damping && c.is_excitation && c.excitation === op.excitation
    end
    # Nothing that was asked for can run: the existing inert warning, naming the method.
    inert = LumpedRadSpec(; damping_turns=tau, optics=o, emit=e, tracking_method=Damping6DMap(), is_damping=false)
    c = @test_logs (:warn, r"lumped_radiation compiles to the identity.*Damping6DMap does not permit") match_mode=:any compile_runtime(inert)
    @test !c.is_damping && !c.is_excitation
end

@testset "Emittance interface: LumpedRadSpec refuses an invalid emit and an excitation request without one, before its stream is claimed" begin
    # Unfixed (ae2c764) emit was an unread keyword whatever its value, and is_excitation = true without a size
    # compiled to damping only in silence. Every malformed emittance and the explicit request without one are
    # refused by name before the stream is assigned or claimed; zero is a valid emittance, distinct from none.
    base = (; damping_turns=(100.0, 100.0, 50.0), beta=(1.0, 2.0, 3.0))
    bad = ((; emit=(-1.0e-8, 1.0e-9, 4.0e-5)) => "emit[1]", (; emit=(NaN, 1.0e-9, 4.0e-5)) => "emit[1]",
           (; emit=(1.0e-8, Inf, 4.0e-5)) => "emit[2]", (; emit=(true, 1.0e-9, 4.0e-5)) => "emit[1]",
           (; emit=(1.0e-8, "x", 4.0e-5)) => "emit[2]", (; emit=(1.0e-8, 1.0e-9)) => "emit",
           (; emit=_EI_EMIT, sigma=_EI_SIGMA) => "sigma", (; is_excitation=true) => "is_excitation")
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    for (kw, name) in bad
        @testset let kw = kw
            msg = _ei_refusal(() -> LumpedRadSpec(; base..., kw...))
            @test occursin(name, msg) && occursin("emit", msg) && !startswith(msg, "NOT AN") && msg != "ACCEPTED"
        end
    end
    @test Octopus.next_rng_id!() == would_be                              # no automatic stream taken
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    for (kw, _) in bad
        @test _ei_refusal(() -> LumpedRadSpec{Float64}(; base..., kw..., rng_id=rid)) != "ACCEPTED"
        @test !Octopus._rng_id_held(rid)                                  # no explicit one claimed
    end
    msg = _ei_refusal(() -> LumpedRadSpec{Float32}(; base..., emit=(1.0e-8, 1.0e-9, 1.0e40)))
    @test occursin("emit[3]", msg) && occursin("Float32", msg)            # finite in Float64, not in Float32
    # Omitted: no emittance, no flag stored, damping only and silent. Explicit false: off. Explicit true: on.
    plain = LumpedRadSpec(; base...)
    @test !any(k -> haskey(Octopus.params(plain), k), (:emit, :sigma, :is_excitation))
    logs, op = Test.collect_test_logs(() -> compile_runtime(plain))
    @test op.is_damping && !op.is_excitation && isempty(filter(l -> l.level >= Base.CoreLogging.Warn, logs))
    off = LumpedRadSpec(; base..., emit=_EI_EMIT, is_excitation=false)
    @test Octopus.params(off)[:is_excitation] === false && !compile_runtime(off).is_excitation
    @test compile_runtime(LumpedRadSpec(; base..., emit=_EI_EMIT, is_excitation=true)).is_excitation
    # Zero: excitation requested with zero amplitude, tracking equal (==) to damping only; signed zeros may
    # differ (x + 0.0 * n turns -0.0 into 0.0).
    zero_e = compile_runtime(LumpedRadSpec(; base..., emit=(0.0, 0.0, 0.0)))
    @test zero_e.is_excitation && all(iszero, zero_e.excitation)
    @test _ei_track((zero_e,), _ei_rep(64), 3) == _ei_track((op,), _ei_rep(64), 3)
    # The raw flexible form: is_excitation = true without a size is refused at compile (D3-8).
    raw = ElementSpec{:lumped_radiation}(; damping_turns=(100.0, 100.0, 50.0), is_excitation=true, rng_id=_EI_ID0 + 50)
    msg = _ei_refusal(() -> compile_runtime(raw))
    @test occursin("is_excitation", msg) && occursin("emit", msg) && !startswith(msg, "NOT AN") && msg != "ACCEPTED"
    # A knob emittance is judged at compile, where it is a number.
    @knob ei_s3.e2 = -1.0e-8
    k_spec = LumpedRadSpec(; base..., emit=(@knob_expr(ei_s3.e2), 1.0e-9, 4.0e-5))
    @test occursin("emit[1]", _ei_refusal(() -> compile_runtime(k_spec)))
    set_knob!("ei_s3.e2", 2.0e-8)
    @test compile_runtime(k_spec).is_excitation
end

@testset "Emittance interface: LumpedRadSpec refuses a tuple keyword of the wrong length by name before its stream is assigned or claimed, on the untyped, typed and class forms" begin
    # The pair's correction batch (2026-12-02; S3-2 of the stage-3 review, pre-existing): unfixed (b3d8aa5) the
    # tuples of damping_turns, beta, alpha, zeta, eta, R and the legacy sigma were converted after the stream was
    # assigned or claimed, so a construction refused for `damping_turns = (1.0, 2.0)` had consumed an automatic
    # stream or held an explicit one, and its refusal named no keyword ("expected 3 values, got 2"; the review's
    # phase-2 Q1a, Q1c, Q1d). The same defect in emit was refused first already (Q1b): it is the loop's control.
    base = (; damping_turns=(100.0, 100.0, 50.0), beta=(1.0, 2.0, 3.0))
    bad = ((; damping_turns=(1.0, 2.0)) => "damping_turns", (; beta=(1.0, 2.0)) => "beta",
           (; alpha=(0.1, 0.2, 0.3, 0.4)) => "alpha", (; zeta=(0.0, 0.0, 0.0)) => "zeta",
           (; eta=(0.0, 0.0)) => "eta", (; R=(0.0, 0.0, 0.0, 0.0, 0.0)) => "R",
           (; emit=(1.0e-8, 1.0e-9)) => "emit")    # `sigma`'s row left with the keyword (the API cleanup)
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    for (kw, name) in bad
        @testset let keyword = name
            logs, msg = Test.collect_test_logs(() -> _ei_refusal(() -> LumpedRadSpec(; base..., kw...)))
            @test startswith(msg, "ArgumentError: LumpedRadSpec: $(name) expects ")      # refused, naming the keyword
            @test isempty(_ei_warnings(logs))                                       # the refusal alone is printed
        end
    end
    @test Octopus.next_rng_id!() == would_be                                            # no automatic stream taken
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    for (kw, name) in bad
        @testset let keyword = name
            msg = _ei_refusal(() -> LumpedRadSpec{Float32}(; base..., kw..., rng_id=rid))
            @test startswith(msg, "ArgumentError: LumpedRadSpec: $(name) expects ")
            @test !Octopus._rng_id_held(rid)                                            # no explicit one claimed
        end
    end
    # The class form rebuilds through the same constructor: a derivation given a malformed tuple and a fresh
    # stream (rng_id = 0) is refused before the stream as well; the template keeps its own.
    template = LumpedRadSpec(; base..., emit=_EI_EMIT, name="EI_TPL", rng_id=_EI_ID0 + 56)
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    msg = _ei_refusal(() -> LumpedRadSpec(template; name="EI_TPL_BAD", rng_id=0, beta=(1.0, 2.0)))
    @test startswith(msg, "ArgumentError: LumpedRadSpec: beta expects ") && occursin("got 2", msg)
    @test Octopus.next_rng_id!() == would_be
    @test Octopus.params(template)[:rng_id] == _EI_ID0 + 56
    # The neighbours of the same class, refused after the stream on the unfixed tree as well: the typed form's
    # unequal numeric_type (stage 1's refusal) and a flag that converts to no Bool (`Bool(2)`, an InexactError
    # until plan step 5b; since item (f) the kinds' one flag rule, `_check_bool_param`, refuses it by name).
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    @test occursin("numeric_type = Float64", _ei_refusal(() -> LumpedRadSpec{Float32}(; base..., numeric_type=Float64)))
    @test occursin("LumpedRadSpec: is_damping must be true or false; got 2 of type Int64",
                   _ei_refusal(() -> LumpedRadSpec(; base..., is_damping=2)))
    @test occursin("LumpedRadSpec: is_excitation must be true or false; got 2 of type Int64",
                   _ei_refusal(() -> LumpedRadSpec(; base..., emit=_EI_EMIT, is_excitation=2)))
    @test Octopus.next_rng_id!() == would_be
end

@testset "Emittance interface: the stored sigma is refused by name on every route, and its emit replacement compiles the unchanged source's radiation elements" begin
    # Pinned on ae2c764 (head_pins.jl): the legacy spellings -- flat and optics (form 2), untyped and Float32,
    # the sentinel, zeros, positive sizes, Diffusion6DMap -- and, since plan step 4 refused the stored `sigma` on
    # every route (the owner's ruling of 2026-12-05; until then this testset compiled the stored form itself),
    # the replacement the refusal writes out (`_ei_emit_form`) compiles to the same fields, stream included:
    # every field exactly but the excitation, which moves by the emittance's rounding (`_EI_EXCITATION_RTOL`
    # ulps), and the labels whose size is zero or the sentinel exactly.
    for (label, pin) in _EI_HEAD_RADIATION
        @testset let label = label
            spec = _ei_head_radiation(label)
            got = _ei_fields(compile_runtime(spec))
            T = Octopus.numeric_type(spec)
            @test got[[1, 2, 3, 5, 6, 7, 8]] === pin[[1, 2, 3, 5, 6, 7, 8]]
            @test all(((a, b),) -> a == b || abs(a - b) <= _EI_EXCITATION_RTOL * eps(T) * abs(b), zip(got[4], pin[4]))
            label in ("rad_default", "rad_zero_sigma", "rad_sentinel") && @test got === pin
        end
    end
    # The stored form itself, refused by name with the replacement written out, whatever its value (a mixed sign
    # and a non-finite size were refused at compile before; nothing reads a stored sigma now).
    removed(m) = occursin("`sigma`", m) && occursin("removed in the API cleanup (owner decision 6, 2026-12-05)", m) &&
                 occursin("emit = sigma .^ 2 ./ beta", m)
    for sz in ((1.0, -1.0, 1.0), (1.0, Inf, 1.0), (1.0e-3, 2.0e-3, 3.0e-3), (-1.0, -1.0, -1.0))
        @test removed(_ei_refusal(() -> ElementSpec{:lumped_radiation}(; damping_turns=(10.0, 20.0, 30.0), sigma=sz,
                                                                         rng_id=_EI_ID0 + 51)))
    end
    @test occursin("here: emit = (4.0e-6, 2.0e-6, 3.0e-6)", _ei_refusal(() -> ElementSpec{:lumped_radiation}(;
        damping_turns=(10.0, 20.0, 30.0), beta=(0.25, 2.0, 3.0), sigma=(1.0e-3, 2.0e-3, 3.0e-3), rng_id=_EI_ID0 + 51)))
    # A spec as an older tree stored it (the sentinel and is_excitation = true materialized) is refused raw, with
    # "drop `sigma` ... and the `is_excitation = true` beside it" (the sentinel switched off the excitation the
    # flag asked for; an explicit true without an emittance is refused); a snapshot that stores it is refused at
    # its location with the file's remedy, and the remedy as written -- both lines dropped -- reads back the
    # damping-only element it always was, in silence.
    fields = (; name="EI_OLD_RAD", damping_turns=(1000.0, 1000.0, 500.0), beta=(1.0, 1.0, 1.0),
              alpha=(0.0, 0.0, 0.0), zeta=(0.0, 0.0, 0.0, 0.0), eta=(0.0, 0.0, 0.0, 0.0), R=(0.0, 0.0, 0.0, 0.0), form=1,
              is_damping=true, tracking_method=Radiation6DMap(), rng_id=_EI_ID0 + 13)
    msg = _ei_refusal(() -> ElementSpec{:lumped_radiation}(; fields..., is_excitation=true, sigma=(-1.0, -1.0, -1.0)))
    @test removed(msg) && occursin("here: drop `sigma`", msg) && occursin("and the `is_excitation = true` beside it", msg)
    old = ElementSpec{:lumped_radiation}(; fields...)
    @test _ei_fields(compile_runtime(old)) === _EI_HEAD_RADIATION["rad_default"]
    text = machine_toml(Machine(Lattice(BeamLine("EI_OLD", old))))
    stale = replace(text, r"^R = (.*)$"m => s"R = \1\nsigma = [-1.0, -1.0, -1.0]\nis_excitation = true")
    @test stale != text
    msg = _ei_refusal(() -> parse_machine(stale))
    @test removed(msg) && occursin(".sigma", msg) && occursin("re-export", msg) && occursin("drop `sigma`", msg) &&
          occursin("is_excitation = true", msg)
    logs, back = Test.collect_test_logs(() -> only(parse_machine(replace(stale,
        "sigma = [-1.0, -1.0, -1.0]\nis_excitation = true\n" => "")).lattices))
    ent = only(filter(e -> e.spec isa ElementSpec{:lumped_radiation}, collect(line_entries(back.line))))
    @test _ei_fields(compile_runtime(ent)) === _EI_HEAD_RADIATION["rad_default"]
    @test isempty(_ei_warnings(logs))
end

@testset "Stored radiation sizes give a representable emittance even when their squares overflow or underflow" begin
    sizes = (1e160, 1e-200, 3.0)
    @test isinf(sizes[1]^2) && iszero(sizes[2]^2)
    for beta in (sizes, prevfloat.(sizes), nextfloat.(sizes))
        expected = setprecision(BigFloat, 512) do
            Float64.(BigFloat.(sizes).^2 ./ BigFloat.(beta))
        end
        @test all(x -> isfinite(x) && x > 0, expected)
        msg = setprecision(BigFloat, 32) do
            _ei_refusal(() -> ElementSpec{:lumped_radiation}(; damping_turns=(4, 8, 16), beta, sigma=sizes))
        end
        @test startswith(msg, "ArgumentError:") && endswith(msg, "here: emit = $expected")
    end
end

@testset "Emittance interface: a stored sigma beside emit is the removed stored key on every route, and the class form has no pair to replace" begin
    # Until plan step 4 emit and a stored sigma were one exclusive pair: both at once refused at compile for the
    # raw form, a placement override and a snapshot table, and the class form replaced a template's stored sigma
    # with a given emit. The stored sigma is now refused on every route before anything is stored (the owner's
    # ruling of 2026-12-05, `_REMOVED_STORED_KEYS`), so the pair cannot form: each route refuses the sigma by
    # name, and the class form derives from templates that hold none.
    base = (; damping_turns=(100.0, 100.0, 50.0), beta=(1.0, 2.0, 3.0))
    removed(m) = occursin("`sigma`", m) && occursin("removed in the API cleanup", m) && occursin("emit = sigma .^ 2 ./ beta", m)
    @test removed(_ei_refusal(() -> ElementSpec{:lumped_radiation}(; base..., emit=_EI_EMIT, sigma=_EI_SIGMA, rng_id=_EI_ID0 + 52)))
    e_spec = LumpedRadSpec(; base..., emit=_EI_EMIT, name="EI_PE")
    ents = line_entries(BeamLine("EI_PAIR", e_spec))
    @test removed(_ei_refusal(() -> (ents[1].sigma = _EI_SIGMA))) && !haskey(ents[1].overrides, :sigma)
    @test removed(_ei_refusal(() -> with_overrides(Lattice(BeamLine("EI_PAIR", e_spec)), "EI_PAIR/EI_PE" => (; sigma=_EI_SIGMA))))
    text = machine_toml(Machine(Lattice(BeamLine("EI_TOML", e_spec))))
    edited = replace(text, r"^emit = (.*)$"m => s"emit = \1\nsigma = [9.5e-5, 8.5e-6, 0.06]")
    @test edited != text && removed(_ei_refusal(() -> parse_machine(edited)))
    # The class form: a given emit replaces the template's, in silence; a given sigma is the removed keyword,
    # refused by name (the friendly constructor's refusal) with nothing built or claimed.
    logs, derived = Test.collect_test_logs(() -> LumpedRadSpec(e_spec; name="EI_DE", emit=2 .* _EI_EMIT, rng_id=_EI_ID0 + 53))
    # (the class form also stores its label, the template's name: plan step 9 part (c), item (a))
    @test Octopus.params(derived) == Octopus.params(LumpedRadSpec(; base..., name="EI_DE", emit=2 .* _EI_EMIT,
                                                                  rng_id=_EI_ID0 + 53, template="EI_PE"))
    @test isempty(logs)
    logs, msg = Test.collect_test_logs(() -> _ei_refusal(() -> LumpedRadSpec(e_spec; name="EI_DS", sigma=_EI_SIGMA, rng_id=_EI_ID0 + 54)))
    @test startswith(msg, "ArgumentError: the `LumpedRadSpec` keyword `sigma` was removed in the API cleanup") && isempty(logs)
    @test !Octopus._rng_id_held(_EI_ID0 + 54)
    @test !isdefined(Octopus, :_CLASS_FORM_EXCLUSIVE)        # the pair's machinery left with the stored form
end

@testset "Emittance interface: the stored sentinel sigma is refused with excitation off written out, and an emit override on the element that replaced it excites" begin
    # The pair's correction batch (2026-12-02; S3-3 of the stage-3 review) gave the pair refusal a remedy that read
    # the sentinel sigma = (-1, -1, -1), stored by every radiation element of a snapshot written before stage 3, as
    # what it meant: excitation off. Since plan step 4 the sentinel is refused on every route as the removed stored
    # key it is, and the refusal says so ("drop `sigma`": no emittance, damping only); the element built without
    # it compiles to damping only, and an emit override excites it.
    fields = (; name="EI_OLD_S33", damping_turns=(1000.0, 1000.0, 500.0), beta=(1.0, 1.0, 1.0),
              alpha=(0.0, 0.0, 0.0), zeta=(0.0, 0.0, 0.0, 0.0), eta=(0.0, 0.0, 0.0, 0.0), R=(0.0, 0.0, 0.0, 0.0), form=1,
              is_damping=true, tracking_method=Radiation6DMap(), rng_id=_EI_ID0 + 57)
    msg = _ei_refusal(() -> ElementSpec{:lumped_radiation}(; fields..., is_excitation=true, sigma=(-1.0, -1.0, -1.0)))
    @test occursin("removed in the API cleanup", msg) && occursin("drop `sigma`", msg) && occursin("excitation off", msg) &&
          occursin("and the `is_excitation = true` beside it", msg)
    # the remedy as written: both keys dropped
    old = ElementSpec{:lumped_radiation}(; fields...)
    @test !compile_runtime(old).is_excitation
    e = (1.0e-8, 1.0e-9, 4.0e-5)
    rad(l) = only(filter(x -> x.spec isa ElementSpec{:lumped_radiation}, collect(line_entries(l.line))))
    variant = with_overrides(Lattice(BeamLine("EI_S33", DriftSpec(; name="D", L=1.0), old)),
                             ElementSpec{:lumped_radiation} => (emit=e,))
    @test compile_runtime(rad(variant)).is_excitation
end

@testset "Float16 radiation accepts the damping sentinel and distinguishes a zero emittance" begin
    # The former finite-value loop over tuples of two lengths could reject
    # this all-negative triple even when each isolated comparison passed.
    T = Float16
    turns = T.((4, 8, 16))
    off, unit = T.((-1, -1, -1)), T.((1, 1, 1))
    a, z = T.((0, 0, 0)), T.((0, 0, 0, 0))
    check(s) = Octopus._validate_lumped_rad_parameters(turns, unit, a, s, z, z, z)
    @test check(off) === false
    @test check(a) === true
    @test_throws "sigma must be nonnegative" check(T.((-1, 1, -1)))
    @test_throws "sigma must be nonnegative" check(T.((-1, 0, -1)))
    @test_throws "sigma[2] must be finite" check(T.((-1, Inf, -1)))

    # The old keyword is still refused. Follow its remedy through a full
    # one-turn map, with distinct factors and identity optics in all planes.
    id = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    build(; kw...) = LumpedRadSpec{T}(; damping_turns=turns, rng_id=id, kw...)
    @test_throws "omit emit for damping only" build(sigma=off)
    @test_throws "emit[1]" build(emit=off)
    op = compile_runtime(build())
    @test op isa LumpedRad{Radiation6DMap,T}
    @test op.is_damping && !op.is_excitation && all(iszero, op.excitation)
    @test Octopus._counter_draw_type(op, T) === nothing
    q = T.((1, -1, 0.5, -0.5, 0.25, -0.25))
    expected = ntuple(i -> T(q[i] * exp(-1.0 / turns[cld(i, 2)])), 6)
    @test op(q...) === expected
    zero_emit = compile_runtime(build(emit=a))
    @test zero_emit.is_excitation && all(iszero, zero_emit.excitation)
    rep = Phase6DRep(map(x -> [x], q)...)
    @test_throws "counter RNG" track!(rep, (op, zero_emit), 1)
    @test map(only, coordinate_arrays(rep)) === q
end

@testset "Emittance interface: on CUDA an emit beam is the CPU beam bit for bit and an emit radiation element tracks within the generic rounding rule G" begin
    if CUDA_TESTS_ACTIVE
        # The counter path draws, standardizes and normalizes on the host for either backend (F-189), so the
        # device beam is the host beam bit for bit, for any emit and any Twiss; only the
        # initial coupling and dispersion maps run on the device, in their kernels' own classes ("A CUDA beam
        # is the CPU beam of the same seed and stream, bit for bit"), so this fixture has none.
        for T in (Float64, Float32)
            for kw in ((; emit=_EI_EMIT), (; emit=_EI_SIGMA .^ 2 ./ _EI_BETA))    # the second the former sigma arm
                cpu = _ei_with_rng(() ->
                    Beam(4096, CPUThreadsBackend, T; beta=_EI_BETA, alpha=_EI_ALPHA, cutoff=Inf, rng_id=_EI_ID0 + 60, kw...))
                gpu = _ei_with_rng(() ->
                    Beam(4096, CUDABackend, T; beta=_EI_BETA, alpha=_EI_ALPHA, cutoff=Inf, rng_id=_EI_ID0 + 60, kw...))
                @test gpu.rep.x isa Octopus.CUDA.CuArray
                @test map(Array, coordinate_arrays(gpu)) == map(Array, coordinate_arrays(cpu))
            end
        end
        # The exciting radiation element on both backends within G, the rounding policy's generic rule: CPU
        # against CUDA within 32 x max(envT, 1) ulps of each coordinate's scale, envT measured on the same element
        # and draws (`_rounding_g`, the element contract's one implementation; docs/design/rounding_simplification.md,
        # section 1). The counter RNG's Box-Muller draws round on each backend's libm; with and without the
        # dispersion and coupling maps. Until the rounding simplification batch the tolerance was the element's
        # per-kind class bound in T (16 ulps of each coordinate's scale since plan step 6 FX1).
        flat = _EI_RAD_FLAT
        for T in (Float64, Float32), (maps, kw) in (("with maps", (; flat...)),
                                                     ("without maps", (; damping_turns=flat.damping_turns, beta=flat.beta, alpha=flat.alpha)))
            op = compile_runtime(LumpedRadSpec{T}(; kw..., emit=(2.0e-6, 3.0e-7, 4.0e-6)))
            @test op.is_excitation
            input = _ei_rep(4096, T)
            host = Phase6DRep(map(copy, coordinate_arrays(input))...)
            track!(host, (op,), 3; policy=CPUThreadsExecutionPolicy())
            device = Phase6DRep(map(a -> Octopus.CUDA.CuArray(a), coordinate_arrays(input))...)
            track!(device, (op,), 3; policy=CUDAExecutionPolicy())
            member(rep) = (track!(rep, (op,), 3; policy=CPUThreadsExecutionPolicy()); rep)
            g = Octopus._rounding_g((op,), input, host, device, member; turns=3, label="an exciting radiation element, $(maps)")
            @testset let T = T, maps = maps, g_summary = g.summary
                @test g.judged && isempty(g.violations)
                @test any(k -> Array(coordinate_arrays(device)[k]) != coordinate_arrays(input)[k], 1:6)   # it tracked
            end
        end
    else
        @info "CUDA SKIP: the emittance interface's CUDA arm (beam bitwise, radiation within G) needs a visible CUDA device"
        @test_skip false
    end
end

@testset "Emittance interface: the radiation element's metadata and help name emit and its convention, and sigma is no parameter" begin
    # The parameters the stage changes carry their declarations: emit (absent by default, the convention in
    # its meaning), is_excitation (absent by default, D3-1: follow the emittance). sigma, its keyword removed in
    # the API cleanup (owner decision 6), left the schema in plan step 4, its stored form refused on every route
    # (the owner's ruling of 2026-12-05); until then it was a "STORED FORM ONLY" parameter. The effectiveness
    # sweep cannot see a stochastic amplitude, so emit is exempt there with its reason, and pinned at the
    # consumer boundary above.
    meta = Octopus.element_meta(:lumped_radiation).parameters
    @test meta[:emit].default === nothing && !meta[:emit].required && meta[:emit].type == Union{Nothing,Tuple{Vararg{Real}}}
    @test meta[:emit].unit == "m" && occursin("m rad", meta[:emit].meaning)   # the unit vocabulary is "", Hz, m, rad
    @test all(w -> occursin(w, meta[:emit].meaning), ("geometric", "decoupled", "LinearOptics", "beta[i] * emit[i]", "sigma"))
    @test !haskey(meta, :sigma) && !(:sigma in Octopus._toml_declared_keys(Octopus.element_meta(:lumped_radiation)))
    @test meta[:is_excitation].default === nothing && meta[:is_excitation].type == Union{Nothing,Bool}
    for help in (sprint(io -> element_help(io, LumpedRadSpec)), sprint(io -> element_help(io, :lumped_radiation)))
        @test occursin("emit", help) && occursin("geometric", help) && !occursin("STORED FORM ONLY", help) &&
              occursin("its stored form is refused on every route", help) && !occursin("DEPRECATED", help)
    end
    @test haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:lumped_radiation, :emit))
    @test !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:lumped_radiation, :sigma))
end

@testset "Emittance interface: no deprecated spelling remains, the deprecation machinery left with its last entries, and the metadata validator prints no deprecation" begin
    # Until the API cleanup (owner decision 6, 2026-12-05) one table, `_DEPRECATIONS` (the API migration's
    # D3-12), held every deprecated spelling, each warned once per process, and the validators ran under a
    # silencing scope. Every spelling is now removed and refused by name with its replacement (pinned beside
    # each: this file and test/suite/beam_reference.jl for the beam's and the radiation element's,
    # test/suite/elements_tracking.jl "The strong beam's removed spellings ..." for the strong beam's, test/suite/task_selection.jl
    # for the Machine-taking task forms), so the table, its warning and the scope are gone with them.
    for name in (:_DEPRECATIONS, :_deprecated, :_SILENCE_DEPRECATIONS, :_silence_deprecations, :_strong_beam_deprecated)
        @test !isdefined(Octopus, name)
    end
    # The validator builds every kind through its friendly constructor, the stored kernel through its builder:
    # with no silencing scope left, none of its warnings names a deprecation. (It does warn otherwise, by
    # design: an inert radiation element under a method that cannot apply it, for one, so the pin is on the
    # word, and the control below shows the filter reads the records it is given.)
    quiet, report = Test.collect_test_logs(() -> validate_element_metadata())
    deprecations(logs) = filter(l -> l.level >= Base.CoreLogging.Warn && occursin(r"deprecat"i, string(l.message)), logs)
    @test isempty(deprecations(quiet))
    @test report.passed
    control, _ = Test.collect_test_logs(() -> @warn "a Deprecated spelling (control)")
    @test length(deprecations(control)) == 1
end

@testset "Emittance interface: the longitudinal emittance is an rms area in (z, delta), eps3 * beta0 * E0 / c in eV s" begin
    # Derivation, the code's tracked pair being convention #3 of docs/theory/lattice_hamiltonian_and_conventions.md
    # (z = s - l, delta = dP / P0): to first order z = -beta0 c dt, and dE = beta0 c dP = beta0^2 E0 delta, so the
    # map (z, delta) -> (dt, dE) has |det| = beta0^2 E0 / (beta0 c) = beta0 E0 / c and an rms area eps3 [m] is
    # eps3 * beta0 * E0 / c [eV s] (rms, no factor pi). With the momentum pt = dE / (P0 c) of convention #1 the
    # factor would be E0 / c: the beta0 belongs to delta. The hand values: a proton bunch with sigma_z = 6 cm and
    # sigma_delta = 6.6e-4 has sigma_t = 0.06 / (beta0 c) and sigma_E = beta0^2 E0 * 6.6e-4; at E0 = 275 GeV
    # (beta0 = 0.99999418) these are 0.200140 ns and 181.498 MeV, product 0.0363249 eV s; at E0 = 2 GeV
    # (beta0 = 0.88312591) 0.226625 ns and 1.029483 MeV, product 2.33307e-4 eV s, where the pt reading's
    # E0 / c would give 2.64183e-4 (13 % off), so the second value discriminates the beta0.
    eps3 = 0.06 * 6.6e-4
    for (E0, hand, rtol) in ((275.0e9, 0.0363249, 2.0e-6), (2.0e9, 2.33307e-4, 1.0e-5))
        ref = ReferenceParticle(:proton; E0=E0)
        @test eps3 * ref.beta0 * ref.E0 / Octopus.CLIGHT ≈ hand rtol = rtol
    end
    ref = ReferenceParticle(:proton; E0=275.0e9)
    # A built upright bunch: its rms time spread times its rms energy spread is that area, to rounding, since the
    # standardized draws make rms(z) rms(delta) = eps3 exactly up to rounding.
    b = Beam(100_000, CPUThreadsBackend; beta=(1.0, 1.0, 0.06 / 6.6e-4), emit=(1.0e-9, 1.0e-9, eps3), cutoff=Inf)
    rms(v) = sqrt(sum(abs2, v .- sum(v) / length(v)) / length(v))
    sigma_t = rms(Float64.(Array(b.rep.z))) / (ref.beta0 * Octopus.CLIGHT)
    sigma_E = ref.beta0^2 * ref.E0 * rms(Float64.(Array(b.rep.pz)))
    @test sigma_t * sigma_E ≈ eps3 * ref.beta0 * ref.E0 / Octopus.CLIGHT rtol = 1.0e-12
end

@testset "Emittance interface: emit reaches the element through @elements and with_overrides, and a derived lattice leaves its source alone" begin
    # The block is a purely syntactic rewrite onto the friendly constructor (D9 of
    # docs/design/machine_description.md), so `emit` written there compiles to the friendly form's
    # excitation; a derived lattice's placement override of `emit` moves the variant's compiled tuple
    # (four times the emittance, twice every coefficient, exactly) and leaves the source's as it was.
    e = (2.0e-6, 3.0e-7, 4.0e-6)
    id = _EI_ID0 + 70
    sandbox = Module(:ei_elements)
    Core.eval(sandbox, :(using Octopus))
    Core.eval(sandbox, :(@elements begin
        EI_RAD = lumped_radiation(damping_turns = (10.0, 20.0, 30.0), beta = (0.7, 0.9, 1.1), alpha = (0.2, -0.1, 0.05),
                                  emit = $e, rng_id = $id)
    end))
    block = Core.eval(sandbox, :EI_RAD)
    friendly = LumpedRadSpec(; name="EI_RAD", numeric_type=Float64, damping_turns=(10.0, 20.0, 30.0), beta=(0.7, 0.9, 1.1),
                             alpha=(0.2, -0.1, 0.05), emit=e, rng_id=id)
    @test Octopus.params(block)[:emit] === e && Octopus.params(block) == Octopus.params(friendly)
    excitation = compile_runtime(friendly).excitation
    @test compile_runtime(block).excitation === excitation && all(!iszero, excitation)
    rad_entry(l) = only(filter(x -> x.spec isa ElementSpec{:lumped_radiation}, collect(line_entries(l.line))))
    source = Lattice(BeamLine("EI_WO", DriftSpec(; name="D", L=1.0), friendly))
    variant = with_overrides(source, ElementSpec{:lumped_radiation} => (emit=4 .* e,))
    @test compile_runtime(rad_entry(variant)).excitation === map(x -> 2x, excitation)
    @test compile_runtime(rad_entry(source)).excitation === excitation
end

_ei_turn_bytes(f, b) = least_allocated(() -> (f(b, nothing); nothing))

@testset "Radiation validates the selected method before claiming a stream" begin
    O = Octopus
    R = ElementSpec{:lumped_radiation}
    args = (; damping_turns=(4., 5., 6.), emit=(1e-6, 2e-6, 3e-6))
    template = LumpedRadSpec(; args..., name="RAD")
    derived(; kwargs...) = LumpedRadSpec(template; name="R2", kwargs...)
    source = Lattice(BeamLine("RING", template))
    entry = only(line_entries(source.line))
    id = O._unheld_rng_id(O._GLOBAL_RNG_ID_COUNTER[] + 1_000_000)
    before = O._GLOBAL_RNG_ID_COUNTER[]
    for bad in (0, Symplectic6DMap, Symplectic6DMap(), AbstractTrackingMethod, TurnValue([1., 2.]; name="method"))
        for ctor in (LumpedRadSpec, LumpedRadSpec{Float32}, derived, R), rng_id in (0, id)
            @test_throws "lumped_radiation.tracking_method" ctor(; args..., tracking_method=bad, rng_id)
            @test O._GLOBAL_RNG_ID_COUNTER[] == before && !O._rng_id_held(id)
        end
        # A variant commits all its stream claims together. Reject before that
        # point, regardless of the order of the two overrides.
        @test_throws "lumped_radiation.tracking_method" with_overrides(
            source, R => (rng_id=id, tracking_method=bad))
        @test !O._rng_id_held(id)
        @test_throws "lumped_radiation.tracking_method" entry.tracking_method = bad
        @test isempty(getfield(entry, :overrides))
        s = R(; args..., rng_id=template.rng_id)
        @test_throws "lumped_radiation.tracking_method" s.tracking_method = bad
        @test_throws "lumped_radiation.tracking_method" set_param!(s, :tracking_method, bad)
        @test !haskey(params(s), :tracking_method)
        @test_throws "lumped_radiation.tracking_method" compile_runtime(s, bad)
        params(s)[:tracking_method] = bad  # bypass the checked writers
        @test_throws "lumped_radiation.tracking_method" tracking_method(s)
        @test_throws "lumped_radiation.tracking_method" compile_runtime(s)
    end
    @test O._GLOBAL_RNG_ID_COUNTER[] == before && !O._rng_id_held(id)
    @test_throws "lumped_radiation.tracking_method" compile_runtime(template, nothing)
    @test tracking_method(template) === Radiation6DMap()
    @test compile_runtime(R(; args..., tracking_method=nothing, rng_id=id)).method === Radiation6DMap()
    @test O._rng_id_held_by(id, :lumped_radiation)
    @test_throws "rng_id = 0" compile_runtime(R(; args..., tracking_method=Damping6DMap))
    ctx = TrackingContext(seed=987, turn=2)
    q = (0.1, 0.2, 0.3, 0.4, 0.5, 0.6)
    for M in supported_tracking_methods(R), m in (M, M())
        a = LumpedRadSpec(; args..., tracking_method=m)
        @test O._rng_id_held_by(a.rng_id, :lumped_radiation)
        b = R(; args..., rng_id=a.rng_id)
        b.tracking_method = m
        w = compile_runtime(a)
        @test w.method === tracking_method(b) === M()
        @test w.rng_id == a.rng_id
        @test w(ctx, 1, q...) == compile_runtime(b)(ctx, 1, q...) == compile_runtime(b, m)(ctx, 1, q...)
        entry.tracking_method = m
        @test compile_runtime(entry) === compile_runtime(template, m)
    end
end

@testset "Radiation turn values preserve excitation draws, methods and stream identity" begin
    O = Octopus
    policy = CPUThreadsExecutionPolicy(threads=1)
    id = O._unheld_rng_id(O.next_rng_id!() + 1_000_000)
    v = TurnValue([0.0, 0.123456789]; name="radiation", nominal=0.19)
    for T in (Float32, Float64)
        build(x, method) = LumpedRadSpec{T}(; damping_turns=(10+x, Inf, 1e8),
            beta=(0.7, 0.9, 1+x), alpha=(x, -0.1, 0.05), emit=(x*1e-8, 0.0, x*1e-6),
            zeta=(0.0, x, 0.0, 0.0), eta=(0.0, 0.0, -x, 0.0), R=(x, 0.2, 0.0, 0.1),
            tracking_method=method, rng_id=id)
        for method in (Damping6DMap(), Diffusion6DMap(), Radiation6DMap())
            spec = build(v, method)
            w = compile_runtime(spec)
            @test w.inner === compile_runtime(build(0.19, method))
            @test O._counter_draw_type(w, BigFloat) === (method isa Damping6DMap ? nothing : BigFloat)
            @test O._counter_draw_what(w) == O._counter_draw_what(w.inner)
            row = O._TurnRow()
            f = O._turn_realiser(row, spec, w.base, nothing, nothing)
            counter = O._GLOBAL_RNG_ID_COUNTER[]
            for n in 0:1
                O._fill_turn_row!(row, n)
                got = f(w.base, nothing)
                @test got === compile_runtime(build(turn_value(v, n), method))
                @test got.rng_id == id && got.damping[2] == one(T)
                @test _ei_turn_bytes(f, w.base) == 0
            end
            @test O._GLOBAL_RNG_ID_COUNTER[] == counter
            a, b = _ei_rep(9, T), _ei_rep(9, T)
            execute!(TrackingTask((spec,); policy), a; turns=2)
            for n in 0:1
                execute!(TrackingTask((build(turn_value(v, n), method),); policy), b; start_turn=n)
            end
            @test coordinate_arrays(a) == coordinate_arrays(b)
        end
        # The overridden one-row table must disappear from the window check.
        # An optics point fixes form 2 while the placement changes emit.
        point = _ei_point(2)
        short = TurnValue([2e-8]; name="overridden", nominal=1e-8)
        radiation(e) = LumpedRadSpec{T}(; damping_turns=(2, 3, 4), optics=point,
                                       emit=e, name="rad", rng_id=id)
        entry = only(line_entries(BeamLine("ring", radiation((short, 0.0, 0.0)))))
        emit(x) = (0.0, x*1e-8, 0.0)
        entry.emit = emit(v)
        task = TrackingTask((entry,); policy)
        a, b = _ei_rep(9, T), _ei_rep(9, T)
        execute!(task, a; turns=2)
        @test only(O._turn_plan(task).row.sources) === v.source
        for n in 0:1
            fixed = radiation(emit(turn_value(v, n)))
            execute!(TrackingTask((fixed,); policy), b; start_turn=n)
        end
        @test coordinate_arrays(a) == coordinate_arrays(b)
    end
    # A zero amplitude still consumes a draw. The unsupported beam type
    # must fail before the upstream drift changes any particle.
    live = LumpedRadSpec{BigFloat}(; damping_turns=(1, 2, 3), emit=(v, 0.0, 0.0), rng_id=id)
    rep = _ei_rep(4, BigFloat)
    @test_throws "counter RNG" execute!(TrackingTask((DriftSpec{BigFloat}(; L=0.1), live); policy), rep)
    @test coordinate_arrays(rep) == coordinate_arrays(_ei_rep(4, BigFloat))
    noemit = LumpedRadSpec{BigFloat}(; damping_turns=(1+v, 2, 3), rng_id=id)
    execute!(TrackingTask((noemit,); policy), rep)
    @test coordinate_arrays(rep) != coordinate_arrays(_ei_rep(4, BigFloat))
end

@testset "Radiation validates moving inputs before the offending turn and restores nominal values" begin
    O = Octopus
    policy = CPUThreadsExecutionPolicy(threads=1)
    id = O._unheld_rng_id(O.next_rng_id!() + 1_000_000)
    for T in (Float32, Float64)
        # -1e-100 narrows to -0 in Float32. Judge the input before that
        # conversion as the friendly constructor does.
        v = TurnValue([2e-8, -1e-100]; name="emit", nominal=3e-8)
        build(q) = LumpedRadSpec{T}(; name="cooler", damping_turns=(2, 3, 4), emit=(1e-8, q, 0.0), rng_id=id)
        @test_throws "emit[2]" build(-1e-100)
        a, b = _ei_rep(5, T), _ei_rep(5, T)
        line(q) = (DriftSpec{T}(; L=0.5), build(q))
        task = TrackingTask(line(v); policy)
        message = _ei_refusal(() -> execute!(task, a; turns=2))
        @test all(s -> occursin(s, message), ("cooler", "emit[2]", "turn 1"))
        execute!(TrackingTask(line(2e-8); policy), b)
        @test coordinate_arrays(a) == coordinate_arrays(b)
        binding = only(O._turn_plan(task).bindings)
        @test binding.cell.value === binding.base === compile_runtime(build(3e-8))
        huge = T === Float32 ? 1e30 : 1e200
        for (kw, key) in (((; damping_turns=(1, 2, 1-TURN)), "damping_turns[3]"),
                         ((; beta=(1.0, 1-TURN, 1.0)), "beta[2]"),
                         ((; beta=(huge, 1.0, 1.0), emit=(huge*TURN, 0.0, 0.0)), "excitation"),
                         ((; R=(0.0, TURN, 1.0, 0.0)), "XYCoupling"))
            spec = LumpedRadSpec{T}(; damping_turns=(2.0, 3.0, 4.0), rng_id=id, kw...)
            w = compile_runtime(spec)
            row = O._TurnRow()
            f = O._turn_realiser(row, spec, w.base, nothing, nothing)
            O._fill_turn_row!(row, 1)
            @test_throws key f(w.base, nothing)
        end
    end
end

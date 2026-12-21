export WhiteNoise, PinkNoise, CorrelatedNoise, SpectralNoise, spectral_turn_table,
       turn_source_option_schema, delay

# Live Gaussian sources use particle zero, outside both the radiation and
# initial-particle domains. BPM occurrence zero uses components 1 and 2.
# Spectral synthesis uses the positive bin k as particle, the lane as turn,
# and components 1 and (for Rayleigh moduli) 3 and 4. The planner uses the
# same component functions as the draw to detect accidental overlap.
const _RULE_COMPONENT_BASE = 1024
const _PINK_COMPONENT_STRIDE = 64
const _PINK_MAX_OCTAVES = 62
# Reserve the high-bit band for particle tunes and leave the next component
# representable for the Box-Muller pair calculation (component + 1).
const _TURN_LANE_MAX = Int(min(UInt64(typemax(Int)), _PARTICLE_TUNE_COMPONENT_BASE - 1)) -
    _RULE_COMPONENT_BASE - _PINK_MAX_OCTAVES * _PINK_COMPONENT_STRIDE - 1

abstract type _TurnNoise <: _TurnInput end
# All fields are constant. Object identity distinguishes an intentional
# shared input from separate declarations on the same counter cells.
mutable struct _WhiteNoise <: _TurnNoise
    const name::String
    const rng_id::UInt64
    const lane::Int
    const sigma::Float64
end
mutable struct _PinkNoise <: _TurnNoise
    const name::String
    const rng_id::UInt64
    const lane::Int
    const sigma::Float64
    const octaves::Int
end
mutable struct _CorrelatedNoise{N} <: _TurnNoise
    const name::String
    const rng_id::UInt64
    const lanes::NTuple{N,Int}
    const covariance::NTuple{N,NTuple{N,Float64}}
    const factor::NTuple{N,NTuple{N,Float64}}
end
mutable struct _SpectralNoise{F} <: _TurnNoise
    const name::String
    const rng_id::UInt64
    const lane::Int
    const sigma::Float64
    const band::Tuple{Float64,Float64}
    const label::String
    const S::F
    const turns::Int
    const amplitudes::Symbol
    const f_rev::Union{Nothing,Float64}
    const bins::UnitRange{Int}
end

_turn_count(s::_CorrelatedNoise) = length(s.lanes)
_turn_nominals(s::_TurnNoise) = ntuple(_ -> 0.0, _turn_count(s))
_turn_lanes(s::_TurnNoise) = (s.lane,)
_turn_lanes(s::_CorrelatedNoise) = s.lanes
_turn_key(s::_TurnNoise) = (typeof(s), ntuple(i -> getfield(s, i), fieldcount(typeof(s))))
_turn_component(lane, octave=0) = _RULE_COMPONENT_BASE + lane + _PINK_COMPONENT_STRIDE * octave
_turn_components(::_TurnInput) = ()
_turn_components(s::_WhiteNoise) = (_turn_component(s.lane),)
_turn_components(s::_PinkNoise) = ntuple(k -> _turn_component(s.lane, k), s.octaves)
_turn_components(s::_CorrelatedNoise) = map(_turn_component, s.lanes)

function _turn_stream_id(who, id)
    id isa Integer && !(id isa Bool) && 1 <= id <= typemax(UInt64) ||
        throw(ArgumentError("$who: rng_id must be an explicit positive integer through $(typemax(UInt64)), got $(repr(id))"))
    return UInt64(id)
end
function _noise_lane(who, lane; first=1)
    lane isa Integer && !(lane isa Bool) && first <= lane <= _TURN_LANE_MAX ||
        throw(ArgumentError("$who: lane must be an integer in $first:$_TURN_LANE_MAX, got $(repr(lane))"))
    return Int(lane)
end
function _noise_sigma(who, sigma)
    sigma isa Real && !(sigma isa Bool) ||
        throw(ArgumentError("$who: sigma must be a real rms, got $(repr(sigma))"))
    value = try
        Float64(sigma)
    catch err
        err isa InterruptException && rethrow()
        throw(ArgumentError("$who: sigma must convert to Float64, got $sigma"))
    end
    isfinite(value) || throw(ArgumentError("$who: sigma must be finite, got $sigma"))
    sigma >= 0 || throw(ArgumentError("$who: sigma must be non-negative, got $sigma"))
    return value
end
function _claim_turn_source(s::_TurnNoise)
    claim_rng_id!(s.rng_id; consumer=:turn_rule)
    return TurnSource(s)
end

"""
    WhiteNoise(sigma; rng_id, lane=1, name="white")

A Gaussian turn value of mean zero and finite nonnegative rms `sigma`.
Use an explicit positive `rng_id`. A lane is an integer in
`1:$(_TURN_LANE_MAX)`. On absolute turn `n`, the value is `sigma` times
`octopus_normal(seed, method, n, rng_id, 0, 1024 + lane, Float64)`.
Reusing one source shares its draw, including across expressions and
placements. For independent draws use different ids or disjoint lanes.
A phase perturbation is additive (`phi + v`), a fractional strength
perturbation multiplicative (`S * (1 + v)`). The nominal value is zero.
"""
WhiteNoise(sigma; rng_id=nothing, lane=1, name="white") =
    _claim_turn_source(_white_noise(sigma, rng_id, lane, name))
_white_noise(sigma, id, lane, name) = _WhiteNoise(_source_name(name),
    _turn_stream_id("WhiteNoise", id), _noise_lane("WhiteNoise", lane), _noise_sigma("WhiteNoise", sigma))

"""
    PinkNoise(sigma; rng_id, lane=1, octaves=16, name="pink")

An addressable Voss-McCartney source with an approximately 1/f spectrum
and nominal zero. For `K = octaves` in `1:$(_PINK_MAX_OCTAVES)`, generator
`k = 0:K-1` draws a unit Gaussian at turn `n >> k` with particle zero and
component `1024 + lane + 64 * (k + 1)`. Its output holds for `2^k` turns.
The value is `sigma * sum(draws) / sqrt(K)` in generator order.
The finite-run rms can differ substantially from `sigma` because of the
slow generators. See [`WhiteNoise`](@ref) for the id and lane rules. On
a shared id, a white lane 65 overlaps the first octave of pink lane 1.
"""
PinkNoise(sigma; rng_id=nothing, lane=1, octaves=16, name="pink") =
    _claim_turn_source(_pink_noise(sigma, rng_id, lane, octaves, name))
function _pink_noise(sigma, id, lane, octaves, name)
    octaves isa Integer && !(octaves isa Bool) && 1 <= octaves <= _PINK_MAX_OCTAVES ||
        throw(ArgumentError("PinkNoise: octaves must be an integer in 1:$_PINK_MAX_OCTAVES, got $(repr(octaves))"))
    return _PinkNoise(_source_name(name), _turn_stream_id("PinkNoise", id),
        _noise_lane("PinkNoise", lane), _noise_sigma("PinkNoise", sigma), Int(octaves))
end

"""
    CorrelatedNoise(Sigma; rng_id, lanes, name="correlated")

A vector of zero-mean Gaussian turn values with real symmetric positive
definite covariance `Sigma`. Supply one distinct [`WhiteNoise`](@ref)
lane per row, in output order. The plan draws independent standard
normals on those lanes and multiplies by the lower Cholesky factor.
Select outputs with `v[i]` and reuse the same source for every consumer
of that joint draw. All nominal values are zero.
"""
CorrelatedNoise(Sigma; rng_id=nothing, lanes=nothing, name="correlated") =
    _claim_turn_source(_correlated_noise(Sigma, rng_id, lanes, name))
function _correlated_noise(Sigma, id, lanes, name)
    uid = _turn_stream_id("CorrelatedNoise", id)
    Sigma isa AbstractMatrix && size(Sigma,1) == size(Sigma,2) > 0 ||
        throw(ArgumentError("CorrelatedNoise: Sigma must be a nonempty square covariance matrix"))
    n = size(Sigma,1)
    lanes isa Union{AbstractVector,Tuple} && length(lanes) == n ||
        throw(ArgumentError("CorrelatedNoise: lanes must give one distinct lane per row of Sigma"))
    indices = map(lane -> _noise_lane("CorrelatedNoise lanes", lane), Tuple(lanes))
    allunique(indices) || throw(ArgumentError("CorrelatedNoise: lanes must be distinct"))
    covariance = map(x -> _turn_scalar(Float64, x, "CorrelatedNoise Sigma"), Matrix(Sigma))
    issymmetric(covariance) || throw(ArgumentError("CorrelatedNoise: Sigma must be symmetric"))
    chol = cholesky(Symmetric(covariance); check=false)
    issuccess(chol) && all(isfinite, chol.L) ||
        throw(ArgumentError("CorrelatedNoise: Sigma must be positive definite with finite factor"))
    freeze(a) = ntuple(i -> ntuple(j -> a[i,j], n), n)
    return _CorrelatedNoise(_source_name(name), uid, indices, freeze(covariance), freeze(chol.L))
end

"""Replaced by [`TurnValue(values; name)`](@ref). Add offsets in the expression using the table."""
TurnTable(args...; kwargs...) = throw(ArgumentError(
    "TurnTable was removed. Use TurnValue(values; name) in a physical field expression."))

function _fnv1a64(bytes::AbstractVector{UInt8})
    h = 0xcbf29ce484222325
    for b in bytes
        h = (h ⊻ UInt64(b)) * 0x100000001b3
    end
    return h
end

# The preset spectra: one table the docstrings' lists, `?spectral_turn_table`,
# `?SpectralNoise` and the unknown-preset refusal all derive from (never a
# hand-copied list). Each entry is the PSD SHAPE `S(f)` (D2), evaluated at the
# band's bins only, never at f = 0 (D3).
_spectral_flat(f) = 1.0
_spectral_pink(f) = 1.0 / f
const _SPECTRAL_PRESETS = (
    flat = (label = "flat", formula = "S(f) = 1, white over the band", S = _spectral_flat),
    pink = (label = "pink", formula = "S(f) = 1/f, equal power per octave", S = _spectral_pink),
)
_spectral_preset_lines() =
    join(("  - `:$(k)` -- $(p.formula)" for (k, p) in pairs(_SPECTRAL_PRESETS)), "\n")
_spectral_preset_names() = join((repr(k) for k in keys(_SPECTRAL_PRESETS)), ", ")
const _SPECTRAL_AMPLITUDES = (:fixed, :rayleigh)

# The spectrum argument resolved to `(label, S)`: a preset symbol from the
# table above, or a `"<label>" => S` pair with a non-empty label (the label is
# what the canonical name records, D7, so an empty one is refused, D6). `who`
# prefixes every refusal with the entry that raised it.
function _spectral_shape(who::String, spectrum::Symbol)
    haskey(_SPECTRAL_PRESETS, spectrum) || throw(ArgumentError(
        "$(who): unknown preset $(repr(spectrum)); the presets are " *
        _spectral_preset_names() * ", or pass a custom \"<label>\" => S pair with S the " *
        "one-sided power spectral density shape"))
    preset = _SPECTRAL_PRESETS[spectrum]
    return preset.label, preset.S
end
function _spectral_shape(who::String, spectrum::Pair{<:AbstractString,<:Any})
    label = String(first(spectrum))
    isempty(strip(label)) && throw(ArgumentError(
        "$(who): a custom spectrum needs a non-empty label (it names the spectrum in the " *
        "table's canonical name and the run's provenance); got \"\" => S"))
    # A preset's name on a custom shape is refused (2026-10-16 neighbour audit,
    # U1-7): the canonical name records the label and not `S`, so
    # `"flat" => f -> 1/f` named its table `spectral(flat; ...)`, byte for byte
    # the preset's, and only the digest told them apart. The preset's own
    # shape under its own label passes when the row builds a table
    # (`_prepare_turn_source` hands `source.label => source.S`). Case and blank
    # padding do not make a label distinct.
    key = Symbol(lowercase(strip(label)))
    if haskey(_SPECTRAL_PRESETS, key) && last(spectrum) !== _SPECTRAL_PRESETS[key].S
        throw(ArgumentError(
            "$(who): the custom spectrum label $(repr(label)) is the name of the preset " *
            ":$(key), whose shape is $(_SPECTRAL_PRESETS[key].formula); a custom S under a " *
            "preset's label would be named spectral($(label); ...) in the receipt and the " *
            "artifact, exactly as the preset's table is, and only the digest would tell the " *
            "two apart. Pass the preset :$(key) for the preset's shape, or give the custom " *
            "spectrum a label of its own (for example $(repr(label * "_custom")))"))
    end
    return label, last(spectrum)
end
_spectral_shape(who::String, spectrum) = throw(ArgumentError(
    "$(who): spectrum must be a preset Symbol (" * _spectral_preset_names() *
    ") or a \"<label>\" => S pair with S the one-sided power spectral density shape; got " *
    repr(spectrum)))

# The band `(lb, ub)` validated and converted to cycles per turn: with `f_rev`
# the edges are in hertz and are divided by it. Returns `(lb, ub, scale)` with
# `scale` the factor that turns a bin's tune into the argument `S` sees (1 in
# tunes, `f_rev` in hertz). Every refusal carries the numbers (D6).
function _spectral_band(who::String, band, f_rev)
    (band isa Tuple && length(band) == 2 && all(x -> x isa Real && !(x isa Bool), band)) ||
        throw(ArgumentError(
            "$(who): band must be a pair (lb, ub) of modulation tunes in cycles per turn " *
            "(or in hertz when f_rev is given); got $(repr(band))"))
    lo, hi = Float64(band[1]), Float64(band[2])
    (isfinite(lo) && isfinite(hi)) || throw(ArgumentError(
        "$(who): the band edges must be finite; got (lb, ub) = ($(lo), $(hi))"))
    if f_rev === nothing
        scale = 1.0
    else
        (f_rev isa Real && !(f_rev isa Bool) && isfinite(Float64(f_rev)) && Float64(f_rev) > 0) || throw(ArgumentError(
            "$(who): f_rev must be a positive finite revolution frequency in hertz (it " *
            "converts a band given in hertz to cycles per turn); got $(repr(f_rev))"))
        scale = Float64(f_rev)
    end
    lb, ub = lo / scale, hi / scale
    hz = f_rev === nothing ? "" : " (the band $(lo)..$(hi) Hz at f_rev = $(scale) Hz)"
    lb > 0 || throw(ArgumentError(
        "$(who): the band's lower edge must be positive (the DC bin is never in the " *
        "band); got lb = $(lb) cycles per turn$(hz)"))
    lb < ub || throw(ArgumentError(
        "$(who): the band's lower edge must lie below its upper edge; got lb = $(lb), " *
        "ub = $(ub) cycles per turn$(hz)"))
    ub <= 0.5 || throw(ArgumentError(
        "$(who): the band's upper edge must not exceed the Nyquist tune 1/2; got " *
        "ub = $(ub) cycles per turn$(hz)"))
    return lb, ub, scale
end

_spectral_name(label, sigma::Float64, lb::Float64, ub::Float64, N::Int, seed::UInt64,
               rng_id::UInt64, lane::Int, amplitudes::Symbol) =
    "spectral($(label); sigma=$(repr(sigma)), band=$(repr(lb))..$(repr(ub)), turns=$(N), " *
    "seed=$(string(seed)), rng_id=$(string(rng_id)), lane=$(lane), amplitudes=$(string(amplitudes)))"

# The frequency `S` sees for bin `k` of an `N`-turn table: the tune `k / N`, or
# `k f_rev / N` in hertz when the band was given in hertz (`scale = f_rev`).
# One expression for the plan's validation and the synthesis's amplitude, so
# the two cannot drift.
_spectral_bin_frequency(k::Int, N::Int, scale::Float64) = scale == 1.0 ? k / N : k * scale / N

function _spectral_plan(who::String, spectrum, sigma, band, turns, f_rev, amplitudes, warn::Bool)
    label, S = _spectral_shape(who, spectrum)
    (amplitudes isa Symbol && amplitudes in _SPECTRAL_AMPLITUDES) || throw(ArgumentError(
        "$(who): amplitudes must be :fixed (every bin at its target amplitude: exact rms " *
        "and exact periodogram) or :rayleigh (Rayleigh-distributed bin amplitudes: a " *
        "stationary Gaussian process matching the target in expectation); got " *
        repr(amplitudes)))
    (turns isa Integer && 2 <= turns <= typemax(Int)) || throw(ArgumentError(
        "$(who): turns must be an integer of at least 2 (the table's period, to be made " *
        "at least as long as the run); got $(repr(turns))"))
    N = Int(turns)
    s = _noise_sigma(who, sigma)
    lb, ub, scale = _spectral_band(who, band, f_rev)
    half = N ÷ 2
    # The band bins are the k with lb <= k/N <= ub; k/N is monotonic in k, so
    # they are consecutive and a UnitRange holds them without a vector.
    inband(k) = lb <= k / N <= ub
    kmin = findfirst(inband, 1:half)
    kmin === nothing && throw(ArgumentError(
        "$(who): no bin lies in the band lb = $(lb)..ub = $(ub) cycles per turn at " *
        "turns = $(N): the bins are k/N for k = 1, 2, ..., the first being 1/N = $(1 / N); " *
        "widen the band or lengthen the table"))
    kmax = findlast(inband, 1:half)
    bins = kmin:kmax
    K = length(bins)
    applicable(S, _spectral_bin_frequency(kmin, N, scale)) || throw(ArgumentError(
        "$(who): the custom spectrum's S must be callable on one frequency, S(f) with f a " *
        "Float64 (the one-sided power spectral density shape, evaluated on the band's bins); " *
        "got $(repr(S)), which is not"))
    nyquist = iseven(N) && kmax == half
    weight = 0.0
    for k in bins
        f = _spectral_bin_frequency(k, N, scale)
        v = S(f)
        (v isa Real && !(v isa Bool) && isfinite(Float64(v)) && v >= 0) || throw(ArgumentError(
            "$(who): S(f) must be finite and non-negative on every bin of the band; bin " *
            "k = $(k) (f = $(f)$(scale == 1.0 ? " cycles per turn" : " Hz")) gave $(repr(v))"))
        amplitude = sqrt(Float64(v))
        weight += (nyquist && k == kmax ? 1.0 : 2.0) * amplitude^2
    end
    (weight > 0.0 || s == 0.0) || throw(ArgumentError(
        "$(who): S(f) vanishes on every bin of the band $(lb)..$(ub), so no table of rms " *
        "sigma = $(s) exists; pass sigma = 0 for a quiet table or a spectrum with power in " *
        "the band"))
    c = weight > 0.0 ? s * N / sqrt(weight) : 0.0
    isfinite(weight) && isfinite(c) || throw(ArgumentError("$who: spectral normalization overflowed in Float64"))
    if warn && K < 32
        @warn("$(who): only $(K) bin(s) lie in the band $(lb)..$(ub) cycles per turn at " *
              "$(N) turns. Fewer than 32 sinusoids give a deterministic waveform. " *
              "Widen the band or lengthen the table.",
              bins = K, band = (lb, ub), turns = N)
    end
    return (label = label, S = S, sigma = s, N = N, lb = lb, ub = ub, scale = scale,
            bins = bins, nyquist = nyquist, c = c)
end

function _spectral_synthesis(plan, seed::UInt64, rng_id::UInt64, lane::Int, amplitudes::Symbol,
                             ::Type{T}, name) where {T<:AbstractFloat}
    N, bins, c, S, scale = plan.N, plan.bins, plan.c, plan.S, plan.scale
    half = N ÷ 2
    kmax = last(bins)
    rayleigh = amplitudes === :rayleigh
    X = zeros(ComplexF64, half + 1)
    for k in bins
        amplitude = sqrt(Float64(S(_spectral_bin_frequency(k, N, scale))))
        phi = 2pi * octopus_uniform01(seed, RNG_PHILOX, lane, rng_id, k, 1, Float64)
        rho = 1.0
        if rayleigh
            n1, n2 = octopus_normal_pair(seed, RNG_PHILOX, lane, rng_id, k, 2, Float64)
            rho = sqrt((n1 * n1 + n2 * n2) / 2)
        end
        magnitude = c * amplitude * rho
        if plan.nyquist && k == kmax
            X[k + 1] = complex(cos(phi) >= 0 ? magnitude : -magnitude)
        else
            X[k + 1] = magnitude * cis(phi)
        end
    end
    x = irfft(X, N)
    table = T === Float64 ? x : T.(x)
    tag = name === nothing ?
          _spectral_name(plan.label, plan.sigma, plan.lb, plan.ub, N, seed, rng_id, lane, amplitudes) :
          String(name)
    return TurnValue(table; name=tag)
end

"""
    spectral_turn_table(spectrum, sigma, band; turns, seed, rng_id, lane=0,
                        f_rev=nothing, amplitudes=:fixed, T=Float64, name=nothing)

Create a [`TurnValue`](@ref) table offline with a one-sided power spectral
density proportional to `spectrum` on the closed positive band `(lb, ub)`.
Edges are in cycles per turn up to 1/2, or Hz if `f_rev` is supplied in Hz.
Pass a preset or a named pure function `"label" => S`, evaluated in the
same units. Each bin amplitude is proportional to `sqrt(S(f))`, so
`1/f` as an amplitude would give brown noise. Available presets are

$(_spectral_preset_lines())

With `amplitudes=:fixed` the periodogram and population rms match their
targets to rounding. With `:rayleigh` the target mean square holds in
expectation. The real Nyquist bin is counted once. Each bin `k` draws
its phase from `octopus_uniform01(seed, RNG_PHILOX, lane, rng_id, k, 1)`.
The Rayleigh modulus uses `octopus_normal_pair` at the same key with
pair index 2. Lane zero preserves the offline convention and can overlap
beam initialization on the same stream. Use a separate id. Supply the
positive lane of a live [`SpectralNoise`](@ref) source to reproduce it.

The synthesis runs in Float64. `T` selects rounding before storage as a
turn table. Offline data claim no stream. The default name records the
tune band, seed, id, lane and amplitude model. The table cannot wrap.
"""
function spectral_turn_table(spectrum, sigma, band; turns, seed, rng_id=nothing, lane=0,
                             f_rev=nothing, amplitudes=:fixed, T=Float64, name=nothing,
                             slot=_NOT_GIVEN)
    who = "spectral_turn_table"
    slot === _NOT_GIVEN || throw(ArgumentError("$who: slot was removed. Use lane instead."))
    T isa Type && T <: AbstractFloat && isconcretetype(T) || throw(ArgumentError(
        "$who: T must be a concrete AbstractFloat type, got $(repr(T))"))
    key = _turn_seed(who, seed)
    id = _turn_stream_id(who, rng_id)
    channel = _noise_lane(who, lane; first=0)
    label = name === nothing ? nothing : _source_name(name)
    plan = _spectral_plan(who, spectrum, sigma, band, turns, f_rev, amplitudes, true)
    return _spectral_synthesis(plan, key, id, channel, amplitudes, T, label)
end

"""
    SpectralNoise(sigma, band, spectrum; rng_id, turns, lane=1,
                  amplitudes=:fixed, f_rev=nothing, name="spectral")

Create a nominal-zero turn source with a prescribed power spectrum.
The plan builds a Float64 [`spectral_turn_table`](@ref) for the current
seed and the positive lane. The table retains that seed until recompile.
Use an explicit positive id and a lane in `1:$(_TURN_LANE_MAX)`.
The table uses Philox even when live draws use SplitMix. Choose `turns`
to cover the last absolute turn of the run. A machine snapshot cannot
store the shape function. Use the offline table for a portable snapshot.

The arguments, including `"label" => S` for custom power spectral density,
follow the offline function. Amplitudes use `sqrt(S(f))`. A power spectrum
`S(f) = 1/f^2` gives brown noise. The available presets are

$(_spectral_preset_lines())
"""
function SpectralNoise(sigma, band, spectrum; rng_id=nothing, turns, lane=1,
                       amplitudes=:fixed, f_rev=nothing, name="spectral")
    id = _turn_stream_id("SpectralNoise", rng_id)
    channel = _noise_lane("SpectralNoise", lane)
    label = _source_name(name)
    p = _spectral_plan("SpectralNoise", spectrum, sigma, band, turns, f_rev, amplitudes, true)
    return _claim_turn_source(_SpectralNoise(label, id, channel, p.sigma, Float64.(band),
        p.label, p.S, p.N, amplitudes, f_rev === nothing ? nothing : Float64(f_rev), p.bins))
end
function _prepare_turn_source(row, s::_SpectralNoise)
    row.nominal_only && return nothing
    # A delayed view of the same source can reuse the table in this row.
    i = findfirst(x -> _base_turn_source(x) === s, row.sources)
    i === nothing || return row.tables[i]
    p = _spectral_plan("SpectralNoise", s.label => s.S, s.sigma, s.band, s.turns, s.f_rev,
                       s.amplitudes, false)
    return _spectral_synthesis(p, row.seed, s.rng_id, s.lane, s.amplitudes, Float64, nothing).source
end

# The reference uses the *same* normal variates as both tracking precisions,
# widening exactly before the sigma scaling and the accumulation.
@inline function _turn_normal(row::_TurnRow{W}, s, n, component) where W
    if W === BigFloat && _DRAW_SHADOW[] === nothing
        throw(ArgumentError("a BigFloat turn noise draw needs the exact reference context"))
    end
    return W(octopus_normal(row.live_seed, row.live_method, n, s.rng_id, 0, component, Float64))
end
function _fill_turn_source!(row::_TurnRow{W}, s::_WhiteNoise) where W
    row.values[row.offset] = W(s.sigma) * _turn_normal(row, s, row.turn, _turn_component(s.lane))
    return nothing
end
function _fill_turn_source!(row::_TurnRow{W}, s::_PinkNoise) where W
    acc = zero(W)
    for k in 0:s.octaves-1
        acc += _turn_normal(row, s, row.turn >> k, _turn_component(s.lane, k + 1))
    end
    row.values[row.offset] = W(s.sigma) * acc / sqrt(W(s.octaves))
    return nothing
end
function _fill_turn_source!(row::_TurnRow{W}, s::_CorrelatedNoise{N}) where {W,N}
    # The lower triangular product can overwrite the independent variates
    # in descending order, so no second vector is needed.
    values, offset = row.values, row.offset - 1
    for j in 1:N
        values[offset+j] = _turn_normal(row, s, row.turn, _turn_component(s.lanes[j]))
    end
    for i in N:-1:1
        total = zero(W)
        for j in 1:i
            total += W(s.factor[i][j]) * values[offset+j]
        end
        values[offset+i] = total
    end
    return nothing
end

include("turn_generators.jl")

# A delay is a view of a source, so it keeps the source's kind.
# The suite walks all source types and compares their receipt tags.
_turn_source_kind(::Type{_TurnTable}) = :table
_turn_source_kind(::Type{_TurnProgram}) = :program
_turn_source_kind(::Type{<:_TurnFunction}) = :function
_turn_source_kind(::Type{_TurnCounter}) = :turn
_turn_source_kind(::Type{_DelayedSource{S}}) where S = _turn_source_kind(S)
_turn_source_kind(::Type{_WhiteNoise}) = :white
_turn_source_kind(::Type{_PinkNoise}) = :pink
_turn_source_kind(::Type{<:_CorrelatedNoise}) = :correlated
_turn_source_kind(::Type{<:_SpectralNoise}) = :spectral
_turn_source_kinds() = Tuple(sort!([_turn_source_kind(T) for T in _concrete_octopus_subtypes(_TurnInput)
                                   if !(T <: _DelayedSource)]))
const _TURN_NOISE_CONSTRUCTORS = ((_WhiteNoise, WhiteNoise), (_PinkNoise, PinkNoise),
    (_CorrelatedNoise, CorrelatedNoise), (_SpectralNoise, SpectralNoise),
    (_RandomWalk, RandomWalk), (_OrnsteinUhlenbeck, OrnsteinUhlenbeck))
const _TURN_NOISE_KINDS = map(pair -> _turn_source_kind(first(pair)), _TURN_NOISE_CONSTRUCTORS)
const _TURN_STOCHASTIC_GENERATOR_KINDS = Tuple(_turn_source_kind(T)
    for (T, _) in _TURN_NOISE_CONSTRUCTORS if T <: _StochasticGenerator)
for (source_type, ctor) in _TURN_NOISE_CONSTRUCTORS
    @eval _turn_constructor(::Type{<:$source_type}) = $ctor
    push!(_TURN_CONSTRUCTOR_NAMES, nameof(ctor))
end

function _noise_receipt(s)
    return (kind=_turn_source_kind(typeof(s)), name=s.name, rng_id=s.rng_id,
            lanes=_turn_lanes(s), nominal=_turn_nominals(s))
end
_source_receipt(s::_WhiteNoise) = merge(_noise_receipt(s), (sigma=s.sigma,))
_source_receipt(s::_PinkNoise) = merge(_noise_receipt(s), (sigma=s.sigma, octaves=s.octaves))
_source_receipt(s::_CorrelatedNoise) = merge(_noise_receipt(s), (covariance=s.covariance, factor=s.factor))
_source_receipt(s::_SpectralNoise) = merge(_noise_receipt(s), (sigma=s.sigma, band=s.band,
    spectrum=s.label, f_rev=s.f_rev, amplitudes=s.amplitudes, rows=s.turns, snapshotable=false))
function _source_receipt(row::_TurnRow, i)
    input = row.sources[i]
    s = _base_turn_source(input)
    metadata = _source_receipt(s)
    if s isa _SpectralNoise
        metadata = merge(metadata, (seed=row.seed, method=:philox, sha256=row.tables[i].digest))
    elseif s isa _TurnNoise
        metadata = merge(metadata, (seed=row.live_seed, method=rng_method_symbol(row.live_method)))
    end
    return input isa _DelayedSource ? merge(metadata, (delay=input.lag, name=_turn_name(input))) : metadata
end

function _knob_expr_string(v::TurnSource{<:_TurnNoise}, ::Int=0)
    s = v.source
    args = if s isa _CorrelatedNoise
        covariance = [r[j] for r in s.covariance, j in eachindex(s.lanes)]
        "$(repr(covariance)); lanes=$(s.lanes)"
    elseif s isa _SpectralNoise
        key = Symbol(s.label)
        shape = haskey(_SPECTRAL_PRESETS, key) ? repr(key) : "$(repr(s.label)) => $(repr(s.S))"
        "$(s.sigma), $(s.band), $shape; lane=$(s.lane), turns=$(s.turns), " *
            "amplitudes=$(repr(s.amplitudes)), f_rev=$(s.f_rev)"
    else
        "$(s.sigma); lane=$(s.lane)" * (s isa _PinkNoise ? ", octaves=$(s.octaves)" : "")
    end
    suffix = v.column == 0 || _turn_count(s) == 1 ? "" : "[$(v.column)]"
    return "$(_turn_constructor(typeof(s)))($args, rng_id=$(s.rng_id), name=$(repr(s.name)))$suffix"
end
# All turn-source data are inputs to the working precision, regardless of
# the element precision. Widen the actual Float64 draw in _turn_normal.
_widen_through(::Type, v::TurnSource) = v
_widening_kept_fields(::TurnSource) = (:source,)

_turn_option(T, default, meaning) = ConfigurationOptionMeta(T, default, meaning;
    consumer=:turn_values, category=:physics)
function _noise_options(default_name)
    return (rng_id=_turn_option(Integer, nothing, "Required positive UInt64 stream id."),
            name=_turn_option(Union{AbstractString,Symbol}, default_name, "Nonempty label in source provenance."),
            lane=_turn_option(Integer, 1, "Counter lane in 1:$_TURN_LANE_MAX. Shared objects reuse one draw."))
end
"""
    turn_source_option_schema(ctor)

Keyword metadata for [`WhiteNoise`](@ref), [`PinkNoise`](@ref),
[`CorrelatedNoise`](@ref), [`SpectralNoise`](@ref), [`RandomWalk`](@ref),
[`OrnsteinUhlenbeck`](@ref), [`spectral_turn_table`](@ref) or [`turn_value`](@ref).
Pass the function itself. A required parameter
with a `nothing` default must be supplied. Defaults for direct evaluation
reflect the current global RNG settings.
"""
turn_source_option_schema(::typeof(WhiteNoise)) = _noise_options("white")
turn_source_option_schema(::typeof(PinkNoise)) = merge(_noise_options("pink"),
    (octaves=_turn_option(Integer, 16, "Number of independent generators in 1:$_PINK_MAX_OCTAVES."),))
function turn_source_option_schema(::typeof(CorrelatedNoise))
    opts = _noise_options("correlated")
    return (rng_id=opts.rng_id, name=opts.name, lanes=_turn_option(Union{Tuple,AbstractVector},
        nothing, "Required distinct lanes in 1:$_TURN_LANE_MAX, one per output in covariance order."))
end
turn_source_option_schema(::typeof(SpectralNoise)) = merge(_noise_options("spectral"),
    (turns=_turn_option(Integer, nothing, "Required table length, at least two turns."),
     amplitudes=_turn_option(Symbol, :fixed, "Fixed amplitudes or Rayleigh moduli (:rayleigh)."),
     f_rev=_turn_option(Union{Nothing,Real}, nothing, "Positive revolution frequency in Hz for edges in Hz. Omit for tunes.")))
turn_source_option_schema(::typeof(spectral_turn_table)) = merge(turn_source_option_schema(SpectralNoise),
    (seed=_turn_option(Integer, nothing, "Required nonnegative UInt64 synthesis seed."),
     name=_turn_option(Union{Nothing,AbstractString,Symbol}, nothing, "Optional replacement for the canonical table name."),
     T=_turn_option(Type, Float64, "Floating-point rounding type before storage."),
     lane=_turn_option(Integer, 0, "Offline counter lane in 0:$_TURN_LANE_MAX.")))
turn_source_option_schema(::typeof(turn_value)) =
    (seed=_turn_option(Integer, global_rng_seed(), "Nonnegative UInt64 seed for Gaussian draws and spectral synthesis."),
     method=_turn_option(Union{UInt8,Symbol,AbstractString}, global_rng_method(),
                         "Counter method for live Gaussian draws only. Spectral synthesis always uses Philox."))

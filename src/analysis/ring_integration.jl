export RingIntegrationResult

const _RING_INTEGRATION_SCHEMA = (turns=ConfigurationOptionMeta(Int, 1000,
    "Survival horizon in turns for both copies of the same initial particles.";
    category=:numerical, supported_backends=(CPUThreadsBackend,), consumer=:ring_survival),)
analysis_option_schema(::Type{RingIntegrationAnalysis}) = _RING_INTEGRATION_SCHEMA
analysis_option_schema(::RingIntegrationAnalysis) = _RING_INTEGRATION_SCHEMA
configuration_report(a::RingIntegrationAnalysis) =
    [ConfigurationEntry(:turns, a.turns, nothing, :unresolved, "analyze the ring first", _RING_INTEGRATION_SCHEMA.turns.consumer)]

"""
    RingIntegrationResult

The `candidate` and `reference` arms each report `survivors`, the one-based
`first_loss` or `nothing`, and the number of turns actually tracked. Each
also reports its own Newton orbit and residual, linear `spectrum`, Twiss
`optics` (including any heuristic mode labels and degradations), oriented
`tunes` in radians per turn and `tune_status`. Lost particles make tunes
unavailable even if a stable linear orbit exists elsewhere. Failure to
find an orbit leaves stability unknown.

`tune_shift` is candidate minus reference in Twiss mode order, wrapped to
[-π, π] radians per turn. It is `nothing` if either arm lacks comparable
tunes. Check mode assignment before interpreting shifts near crossings.
`survival` distinguishes `:both_survive`, `:candidate_loss`,
`:reference_loss` and `:both_lose`. A finite tracking horizon cannot prove
long-term stability. `bends` records the replaced dipoles in traversal order.
"""
struct RingIntegrationResult <: AbstractAnalysisResult
    analysis::RingIntegrationAnalysis
    particles::Int
    bends::Vector{NamedTuple}
    candidate::NamedTuple
    reference::NamedTuple
    survival::Symbol
    tune_shift::Union{Nothing,Vector{Float64}}
    configuration::Vector{ConfigurationEntry}
end
configuration_report(r::RingIntegrationResult) = r.configuration

# Build from effective compiled placements. The warning and this comparison
# share the exact twin, including its curved potential, faces and fringe.
_ring_requires_static() = throw(ArgumentError("RingIntegrationAnalysis requires a static line without turn values"))
_ring_twin(::TurnModulated, bends) = _ring_requires_static()
_ring_twin(m, bends) = throw(ArgumentError(
    "RingIntegrationAnalysis needs static Float64 lattice magnets, markers, thin multipoles or thin RF cavities, got $(nameof(typeof(m)))"))
_ring_twin(m::Union{Marker{Symplectic6DMap,Float64},ThinMultipole{Symplectic6DMap,Float64},
                    ThinRFCavity{Symplectic6DMap,Float64}}, bends) = m
function _ring_twin(m::RefTilted{E,T}, bends) where {E,T}
    T === Float64 || throw(ArgumentError("RingIntegrationAnalysis requires a Float64 design roll"))
    return _with_roll_inner(m, _ring_twin(m.inner, bends))
end
function _ring_twin(m::MisalignedElement{E,T}, bends) where {E,T}
    T === Float64 || throw(ArgumentError("RingIntegrationAnalysis requires a Float64 alignment frame"))
    return _with_alignment_inner(m, _ring_twin(m.inner, bends))
end
_ring_twin(m::CompositeLine, bends) = CompositeLine(Tuple(_ring_twin(op, bends) for op in m.ops))
function _ring_twin(m::LatticeMagnet{Symplectic6DMap,Float64,N,ORDER,F}, bends) where {N,ORDER,F}
    (iszero(m.h) || isempty(m.kn) || iszero(m.kn[1])) && return m
    # The multipole fringe uses kn[1] unless the dipole fringe owns it.
    # Moving that coefficient would change an end map as well as the body.
    if N > 1 && F & FRINGE_MULTIPOLE != 0 && F & FRINGE_BEND == 0 && !(m.kill1 && m.kill2)
        throw(ArgumentError("RingIntegrationAnalysis cannot match an active multipole fringe that uses the kick dipole"))
    end
    ref = _dk_survival_twin(m)
    ref === nothing && throw(ArgumentError("RingIntegrationAnalysis cannot form an exact twin for a cancelling dipole"))
    push!(bends, (h=m.h, b0=m.b0, kick=m.kn[1], reference_b0=ref.b0, nst=ref.nst, integrator_order=ORDER))
    return ref
end

# With these static maps only an active cavity can change pz or feed z
# back into the transverse map. In a coasting ring the free z slip is
# reported and the periodic conditions are the four transverse ones.
_ring_rf(::TurnModulated) = _ring_requires_static()
_ring_rf(m::ThinRFCavity) = !iszero(m.strength)
_ring_rf(m::Union{RefTilted,MisalignedElement}) = _ring_rf(m.inner)
_ring_rf(m::CompositeLine) = any(_ring_rf, m.ops)
_ring_rf(m) = false

function _ring_orbit(op, d)
    point = zeros(6)
    f = _linearizable(op)
    for step in 0:16
        all(isfinite, point) && all(isfinite, f(point...)) || return (:nonfinite_orbit, nothing)
        lm = one_turn_matrix(op; point=Tuple(point))
        r = lm.provenance.fixed_point_residual
        d == 4 && !iszero(r[6]) && return (:momentum_changed, nothing)
        # Absolute roundoff floor near zero in the map's native coordinates.
        if maximum(abs, r[1:d]) <= _CLOSED_ORBIT_ATOL_MULTIPLIER * eps() * max(1, norm(point, Inf))
            return (:closed, lm)
        end
        step == 16 && break
        jac = lu(lm.matrix[1:d,1:d] - I; check=false)
        issuccess(jac) || return (:singular_orbit, nothing)
        point[1:d] -= jac \ collect(r[1:d])
    end
    return (:unclosed_orbit, nothing)
end

function _ring_linear(op)
    d = _ring_rf(op) ? 6 : 4
    state, lm = _ring_orbit(op, d)
    lm === nothing && return (orbit=nothing, residual=nothing, spectrum=:unknown, optics=nothing, linear_status=state)
    # The fixed point has already been checked, including the free z in
    # coasting coordinates. Use the same map and mode convention as Twiss.
    optics = analyze(TwissDispersionAnalysis(strict=false, nonsymplectic=:flag), lm.matrix[1:d,1:d])
    spectrum = optics.clusters.degeneracy_status
    status = if optics.symplectic_defect.row_ratio > 1
        :nonsymplectic
    elseif spectrum !== :all_resolved
        spectrum
    elseif !isempty(optics.failures) || length(optics.physical.tunes) != d ÷ 2
        :unresolved_tunes
    elseif d == 6
        labels = optics.dispersion.labels
        if !is_determined(labels)
            :unresolved_labels
        else
            v = determined_value(labels)
            v.longitudinal_tie || v.transverse_tie ? :ambiguous_labels : :available
        end
    else
        frame = determined_value(determined_value(optics.transverse).frame)
        # A 45-degree roll makes the x areas equal up to the rounding
        # of a bilinear form in the two normalizer columns.
        tie = _LABEL_TIE_MULTIPLIER * eps() * norm(frame.normalizer)^2
        frame.label_margin <= tie ? :ambiguous_labels : :available
    end
    return (orbit=lm.provenance.point, residual=lm.provenance.fixed_point_residual,
            spectrum=spectrum, optics=optics, linear_status=status)
end

function _ring_arm(op, initial, turns, arm)
    rep = Phase6DRep((copy(x) for x in coordinate_arrays(initial))...)
    policy = CPUThreadsExecutionPolicy(threads=1)
    survivors = length(rep)
    first_loss = nothing
    tracked = 0
    for t in 1:turns
        track!(rep, op, 1; policy=policy)
        tracked = t
        survivors = count_live(rep)
        first_loss === nothing && survivors < length(rep) && (first_loss = t)
        survivors == 0 && break
    end
    _record_execution!(:ring_survival, CPUThreadsBackend,
                       (; arm, turns, tracked, survivors, first_loss))
    linear = _ring_linear(op)
    status = first_loss === nothing ? linear.linear_status : :particle_loss
    tunes = status === :available ? copy(linear.optics.physical.tunes) : nothing
    return (; survivors, first_loss, tracked, linear..., tunes, tune_status=status)
end

"""
    analyze(a::RingIntegrationAnalysis, line, particles::Phase6DRep)

Measure a static Float64 `BeamLine` or `Lattice` on the CPU. Supply a
nonempty set of finite initial particles. The bare compiled map is used
for both tracking and complex-step linearization. Thin RF cavities use the
bare, zero-survey convention of [`one_turn_matrix`](@ref). Turn programs,
task hooks, apertures, radiation and collision tracking are outside this
comparison. Use lattice magnets (including drifts), thin multipoles,
markers and thin RF cavities, optionally inside alignment and roll frames.

For every curved magnet with a normal dipole kick, move that kick into
the exact sector map. Retain order, step count, other multipoles and
faces. An active multipole fringe that uses the kick dipole prevents
matching and is refused. The reference still splits a gradient. Check
its convergence independently. The analysis requires at least one replaced dipole.

Newton iterations starting at the origin seek a periodic point of each
map in six dimensions with active RF and four at fixed pz = 0 otherwise.
The latter leaves the path slip free. The result reports the evidence
without imposing a tune tolerance or changing a single-magnet warning.
"""
function analyze(a::RingIntegrationAnalysis, line::ElementSpec{:line}, initial::Phase6DRep)
    initial.x isa StridedVector{Float64} || throw(ArgumentError(
        "RingIntegrationAnalysis particles must be Float64 host vectors"))
    length(initial) > 0 && count_live(initial) == length(initial) || throw(ArgumentError(
        "RingIntegrationAnalysis needs a nonempty set of finite particles"))
    _has_turn_value(line) && _ring_requires_static()
    op = compile_runtime(line)
    bends = NamedTuple[]
    twin = _ring_twin(op, bends)
    isempty(bends) && throw(ArgumentError("RingIntegrationAnalysis found no curved magnet with a normal dipole kick"))
    candidate = _ring_arm(op, initial, a.turns, :candidate)
    reference = _ring_arm(twin, initial, a.turns, :reference)
    c = candidate.first_loss !== nothing
    r = reference.first_loss !== nothing
    survival = c ? (r ? :both_lose : :candidate_loss) : (r ? :reference_loss : :both_survive)
    shift = candidate.tunes === nothing || reference.tunes === nothing ? nothing :
            rem2pi.(candidate.tunes .- reference.tunes, RoundNearest)
    config = [ConfigurationEntry(:turns, a.turns, a.turns, :resolved, "", _RING_INTEGRATION_SCHEMA.turns.consumer)]
    return RingIntegrationResult(a, length(initial), bends, candidate, reference, survival, shift, config)
end
analyze(a::RingIntegrationAnalysis, lattice::Lattice, particles::Phase6DRep) =
    analyze(a, lattice.line, particles)

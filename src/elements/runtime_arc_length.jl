"""
    _runtime_arc_length(op) -> Union{Float64,Nothing}

The design arc length, in metres, of a compiled runtime object, or `nothing`
where the object defines none (plan step 9 part (c), the owner's answer 3 of
2026-12-09). The one accessor every arc walk advances by when it meets a
runtime object instead of a spec (`_collect_spec_s!`'s `AbstractTrackOp` arm,
src/tasks/Tasks.jl): the aperture positions (`/losses` `aperture_s`), the RF
cavity survey (`ds_turn`, the circumference), the reference chain, and the
stamped walks of the probes, the weak-strong luminosity channels and the
strong-strong collision markers. Until this batch no accessor existed: the
stamped walks left every later position unknown, and the aperture walk and
the survey advanced nothing, silently (a compiled 2 m drift ahead of a
`ThinRFCavitySpec` gave the cavity `ds_turn` 3 m short of 5).

The answer is derived from what the runtime object holds, and it is the
number the spec walk reads for the spec that compiles to it
(`_placement_length(spec)`, `getparam(spec, :L, 0.0)`), to the bit where the
compiled type is the spec's own (the suite compares them for every registered
kind's runtime example, wrapped and kept whole):

- a kind whose compile keeps its length, `Float64(op.L)`: the lattice magnets
  (drift, quadrupole, sextupole, octupole, multipole, sbend), the solenoid, the
  PTC corrector and cavities, and the two thin cavities, whose `L` buys drift
  space around the kick;
- a zero-length kind, `0.0`: the thin kicks, the marker, the aperture, the
  linear maps (`Linear6D`, `ParticleLinear6D`, the dispersion and coupling
  maps, the chromaticity kick), the boosts, the lumped radiation, the strong
  beams, the phase-space reset, and the patch, whose path length the spec walk
  omits too (`dz` is a frame displacement, not arc; `s_positions`);
- a container answers through its contents: a `CompositeLine` (a kept-whole
  line) the sum of its ops, `nothing` if any op has none; a `MisalignedElement`
  or a `RefTilted` its inner element; a `TurnModulated` its nominal element.

`nothing` (this generic method) is the answer of a runtime type that declares
no length: a type defined outside Octopus. A position after it is unknown: the
stamped walks stamp no `s` there, and a position-dependent spec that would read
it (a `ThinRFCavitySpec`, whose slip-corrected kick reads the survey; a
recording aperture, whose `aperture_s` the artifact writes) is refused by name
before anything runs (`_refuse_unknown_arc`, src/tasks/Tasks.jl). The remedy
the refusal prints: hand the element as its spec, or declare the type's length,
`Octopus._runtime_arc_length(op::MyOp) = <metres>`.

A new runtime type of Octopus declares its answer here; the suite's tripwire
("Every runtime type answers its arc length ...", test/suite/elements_tracking.jl)
enumerates `_concrete_octopus_subtypes(AbstractTrackOp)` and refuses a type that
falls to this generic method.
"""
_runtime_arc_length(op) = nothing

"""
    _runtime_arc_step(op) -> Float64

The arc step of one runtime object in a walk: its `_runtime_arc_length`, NaN
where it has none, so every position after it reads unknown (NaN) and no
consumer can take it for a number.
"""
_runtime_arc_step(op) = (len = _runtime_arc_length(op); len === nothing ? NaN : len)

# The kinds whose compile keeps the spec's length in an `L` field.
_runtime_arc_length(op::Union{LatticeMagnet,Solenoid,Corrector,RFCavity,CrabCavity,
                              ThinRFCavity,ThinAcceleratingCavity}) = Float64(op.L)

# The zero-length kinds: their specs declare no `L` (the spec walk reads 0.0).
# The aperture's method is in src/elements/aperture.jl, which is included after
# this file (its runtime needs the loss record).
_runtime_arc_length(::Union{Marker,ThinMultipole,ThinCrabCavity,Linear6D,ParticleLinear6D,
                            CrabDispersion,MomentumDispersion,XYCoupling,ChromaticityKick,
                            LorentzBoost,RevLorentzBoost,LumpedRad,ThinStrongBeam,
                            GaussianStrongBeam,PhaseSpaceReset,Patch}) = 0.0

# The containers answer through their contents.
_runtime_arc_length(op::Union{MisalignedElement,RefTilted}) = _runtime_arc_length(op.inner)
_runtime_arc_length(op::TurnModulated) = _runtime_arc_length(op.base)
function _runtime_arc_length(op::CompositeLine)
    total = 0.0
    for o in op.ops
        len = _runtime_arc_length(o)
        len === nothing && return nothing
        total += len
    end
    return total
end

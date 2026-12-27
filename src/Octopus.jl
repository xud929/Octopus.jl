module Octopus

using LinearAlgebra
using Random
using JLD2
using HDF5
using FFTW
using NVTX
using TOML
using SHA

export AbstractExecutionBackend, CPUThreadsBackend, CUDABackend,
       AbstractPhaseRep, track!

"""
Root of the execution-backend TAG types. A backend tag names WHERE compute
runs and dispatches the kernel implementations; the policy types in
`src/policies/` say HOW (threads, launch shapes, devices).
"""
abstract type AbstractExecutionBackend end
"""CPU tag: multithreaded kernels over the Julia thread pool."""
struct CPUThreadsBackend <: AbstractExecutionBackend end
"""CUDA tag: device kernels; requires CUDA.jl and a functional device."""
struct CUDABackend <: AbstractExecutionBackend end

"""
Root of phase-space representations. `Phase6DRep` is the current concrete
one; runtime representations are implementation details (AGENTS.md) and may
change.
"""
abstract type AbstractPhaseRep end

function track! end

# Include order is the dependency order. Keep this file as the only module
# boundary; source files should not create Octopus submodules.

# Architecture and metadata.
include("knowledge/Knowledge.jl")
include("knowledge/Methods.jl")
# The shared linear-optics value object (EdwardsTengTwiss, CanonicalDispersion,
# LinearOptics): spec-layer vocabulary the element constructors, Beam and the
# Twiss analysis flatten into their own parameters; needs nothing below it.
include("knowledge/LinearOptics.jl")

# Shared constants and math helpers.
include("constants/Constants.jl")
include("math/SpecialMath.jl")
include("math/counter_rng.jl")

# AST-based knob control: deferred parameter expressions resolved by
# compile_runtime. See docs/knob_control.md.
include("knobs/Knobs.jl")
include("knobs/symbolic.jl")

# Policies, validation, analysis, and example descriptors.
include("policies/Policies.jl")
include("contracts/Contracts.jl")
include("analysis/Analysis.jl")
# The analysis object's type only (stage 5): the element specs declare it in their
# `analyses` field at include time, so it precedes elements/Elements.jl; the
# constructor, schema, `analyze` and result tree follow the elements below.
include("analysis/twiss_dispersion_type.jl")
# Pure symplectic matrix algebra for the analyses; no element dependency.
include("analysis/symplectic_linear_algebra.jl")
# Mode clusters, Krein classification and the resolution chord (stage 3, Part A); pure matrix algebra, used by eigenmodes_4d.jl.
include("analysis/mode_clusters.jl")
# The dispersion ambiguity set of a definite degenerate group (stage 3, Part B;
# plain frame or (P_c, G_c) inputs, plus thin methods on ModeCluster; after mode_clusters.jl).
include("analysis/degenerate_dispersion.jl")
# The 4D eigenmode route of the Twiss analysis (stage 2, Part A); pure matrix algebra.
include("analysis/eigenmodes_4d.jl")
# Mais-Ripken and Edwards-Teng parameterizations (stage 2, Part B; plain inputs
# plus thin methods on the Part A frame).
include("analysis/coupled_parameterizations.jl")
# The 6D dispersion routes, the coasting branch and the mode labels (stage 4a, Part A);
# consumes the clusters (mode_clusters.jl) and the stage 1 kernel; before canonical_separation.jl.
include("analysis/dispersion_routes.jl")
# Canonical separation, the 6D normalizer, projected optics, matched covariance and the
# Ohmi factor (stage 4a, Part B), plus the thin chaining methods on DispersionRoutes and
# the 4D frame (Part C); after every file it consumes.
include("analysis/canonical_separation.jl")
include("examples/Examples.jl")

# Generic tracking interface.
include("track/Track.jl")
# Longitudinal conventions and the exact conversions between them (theory note
# Section 2). Before the elements, because a map may be written in whichever
# pair makes it simplest and conjugated back into the tracking one.
include("track/longitudinal.jl")

# Element specs, runtime maps, and element-local tracking implementations.
include("elements/Elements.jl")

# The reference particle, then the beam that holds one (API migration stage 4,
# ruling 18 of docs/design/api_reference_and_task_interfaces.md): the order
# reads reference, Beam, Lattice, the lattice records holding a reference too
# and naming `Beam` in no signature.
include("beam/reference.jl")
# Particle/beam representations and backend tracking kernels.
include("beam/Beam.jl")

# The machine description (design note docs/design/machine_description.md):
# the `Lattice` record with its `ReferenceParticle`, the `Machine` namespace
# of lattices, the derived lattice (`with_overrides`), the TOML snapshot's
# writer and reader, the overlay files applied on a machine (`apply_overlay`),
# and the `@elements` block macro. Records over the line layer,
# not Core Objects; after the elements they wrap and the beam, before the
# one-turn-matrix helper and the tasks, which accept them.
include("lattice/Lattice.jl")
include("lattice/Machine.jl")
include("lattice/composition.jl")
include("lattice/overrides.jl")
include("lattice/toml.jl")
include("lattice/saved_data.jl")
include("lattice/files.jl")
include("lattice/tools.jl")
include("lattice/overlay.jl")
include("lattice/elements_macro.jl")
# Standalone MAD-X source translation: parser and semantic/physics converter,
# followed by native Julia emission; no external accelerator-code dependency.
include("lattice/madx_parser.jl")
include("lattice/madx_translate.jl")

# The aperture is an element, but it is the only one that owns beam-scale
# storage: its loss record is sized by particle count and allocated on the
# beam's backend. So it loads after `Beam.jl` rather than with the other
# elements, which need nothing beyond the spec layer.
include("elements/aperture.jl")

include("track/phase6d_track.jl")
include("track/radiation_track.jl")
include("track/strong_beam_track.jl")

# The one-turn-matrix helper of the analysis layer (design note
# docs/design/twiss_dispersion_analysis.md, "Input boundary"). It sits here
# rather than beside analysis/Analysis.jl because it calls `compile_runtime`
# on element specs and lines and describes their runtime maps, so it must
# follow every element include (the aperture's included after Beam.jl) and
# the tracking files; it defines only tag types and a helper, nothing the
# tasks below consume, so it precedes them. The ForwardDiff route's method is
# added by ext/OctopusForwardDiffRules.jl, which both load routes include
# after this file.
include("analysis/one_turn_matrix.jl")
# Stage 4b: the analysis object's constructor, schema, analyze and the result tree
# (dispatches on LinearizedMap and calls one_turn_matrix; before Tasks). The struct
# itself is in analysis/twiss_dispersion_type.jl above (stage 5).
include("analysis/twiss_dispersion_analysis.jl")
include("analysis/ring_integration.jl")

# Workflow composition, schedules, observers, and actions. The run artifact
# loads first so the task structs can carry a typed RunArtifact field; its
# functions late-bind the observer-registry helper defined after it.
include("tasks/RunArtifact.jl")
include("tasks/Tasks.jl")
include("tasks/BeamObservers.jl")
include("tasks/PhaseSpaceResetTrials.jl")
include("tasks/PhaseSpaceReset.jl")
include("tasks/ParticleTunes.jl")
# The reference ramp (docs/theory/reference_ramp.md): after the hook types and
# the two state-bound features it refuses to share a line with.
include("tasks/reference_program.jl")
include("tasks/turn_plan.jl")
include("tasks/turn_segments.jl")
include("tasks/BPMObserver.jl")
include("tasks/StrongStrong.jl")
# The execution measurement (plan step 8): copies of both task kinds, so after them.
include("tasks/ExecutionMeasurement.jl")
# The snapshot codec's methods for the objects a line holds beside its elements
# (hooks, markers, solvers, schedules, rules): after the tasks, whose types they
# name; the format and the element rules are in lattice/toml.jl.
include("lattice/toml_hooks.jl")
# The rounding reader (G, X, the untouched check, the declared classes; docs/design/rounding_simplification.md):
# a contract-layer judgement beside the contracts it serves, after the tasks and the elements because it names
# `DeclaredClass` (src/track/Track.jl) in its signatures and drives `TrackingTask`; before Registry, which reads
# nothing of it.
include("contracts/rounding_reader.jl")
# Stage 4b: the analysis option effectiveness contract (needs
# validate_configuration_metadata from tasks/strongstrong; before Registry so
# the registry discovers it).
include("contracts/analysis_effectiveness.jl")
# Stage 6: the physics identity contract of the analysis (runs manufactured
# and lattice fixtures through analyze; needs the analysis, one_turn_matrix,
# compile_runtime and the element specs above; before Registry so the
# registry discovers it and the snapshot gains its Contracts line).
include("contracts/twiss_dispersion_identity.jl")
# Stage 8: the light suite contract on the committed external twiss tables
# (MAD-X, PTC, xtrack): re-runs the convention rows through analyze; needs the
# analysis; before Registry so the registry discovers it.
include("contracts/twiss_external_reference.jl")

# Generated registry/introspection helpers. Keep this last.
include("registry/Registry.jl")

# Binding docstrings for two exported beam-line accessors defined in
# src/elements/beam_line.jl. Attached here because the 2026-08-05 U13-5
# docstring pass could not edit that file (a concurrent audit pass owned it);
# fold them onto the definitions at the next beam_line.jl edit.
@doc """
    entry_tags(entry::LineEntry)

The placement's cross-cutting tag labels, as a `Set{Symbol}`. Tags accumulate
from every enclosing `BeamLine(...; tags=...)` during expansion, and a
`Symbol` selector matches entries by them.
""" entry_tags

@doc """
    line_name(spec)

The `:line` spec's `name` parameter as a `String`; empty when the line is
unnamed.
""" line_name

# Script mode: a module built by `include("src/Octopus.jl")` never triggers
# the package-extension loader, so the ForwardDiff derivative rules (the
# OctopusForwardDiffExt weakdep extension, audit U7-1) are included here when
# ForwardDiff is importable from the load path (the active project and the
# environments stacked after it) -- the same arrangement as the Symbolics
# adapter (src/knobs/symbolic.jl), and through the same gate,
# `_script_mode_weakdep_gate`: it closes quietly on the import's own
# not-available verdict (package mode, where ForwardDiff is a weak, not
# strong, dependency and the extension takes over) and warns by name on a
# ForwardDiff that is importable but fails to load, where the bare `try ...
# catch false end` this replaced reported every failure as "not installed"
# (fix batch 3 integrator notes; hygiene batch, owner decision 18). Both
# routes include one shared rules file, so neither can drift from the other.
const _HAS_FORWARDDIFF_SCRIPT_MODE =
    _script_mode_weakdep_gate(:ForwardDiff, () -> @eval import ForwardDiff)
_HAS_FORWARDDIFF_SCRIPT_MODE && include("../ext/OctopusForwardDiffRules.jl")

# The counter-RNG registry's holder memory describes THIS process. The
# `@element_spec` examples are constructed while the package precompiles
# (`LumpedRadSpec(...; rng_id = 1)` among them) and claim their streams in
# the precompile process; the memory they leave is serialised with the image
# and would otherwise arrive in every session as holders an explicit claim
# collides with (every `Beam(...; rng_id = 1)` would warn against an example
# nobody built). The counter itself is left as the image carries it. The
# design memo (`_DESIGN_MEMO`, fix unit FX2 of plan step 9d) and the large-step
# warning's verdicts and designs (`_DK_SURVIVAL_MEMO`, `_DK_SURVIVAL_DESIGNS`, the
# simplification batch's unit U6)
# start empty in every session: an entry a precompile process formed is not
# carried in its image (a key's hash need not survive the serialisation).
function __init__()
    _forget_rng_id_holders!()
    _design_memo_reset!()
    _design_memo_reset!(_DK_SURVIVAL_MEMO)
    _design_memo_reset!(_DK_SURVIVAL_DESIGNS)
    # MPFR's constant caches at the designs' working precision before any threaded compile forms one
    # (`_warm_design_mpfr_caches`, src/elements/lattice_magnets.jl; lead RV-10)
    _warm_design_mpfr_caches()
    return nothing
end

end # module Octopus

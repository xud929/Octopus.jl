# `Vector{Type}`, not `Vector{DataType}`. Most of this repository's own Core
# Objects are parametric -- `StrongStrongTask`, `Beam`, `ElementSpec`,
# `PICPoissonSolver` -- and a bare parametric name is a `UnionAll`, which does
# not convert to `DataType`. So the field as declared could not hold the objects
# an example is FOR, which is part of why these three types went years without
# ever being instantiated (2026-08-05_b audit, U12-16). Strictly widening: a
# caller still passing `DataType[...]` converts.

export ReferenceExample, BenchmarkExample, ResearchStudyExample,
       example_catalog, example_script_path

"""
    ReferenceExample(title, summary, objects)

Curated architectural precedent that agents may use as implementation guidance.
"""
struct ReferenceExample <: AbstractExample
    title::String
    summary::String
    objects::Vector{Type}
end

"""
    BenchmarkExample(title, summary, objects)

Performance or scaling example associated with a set of architectural objects.
"""
struct BenchmarkExample <: AbstractExample
    title::String
    summary::String
    objects::Vector{Type}
end

"""
    ResearchStudyExample(title, summary, objects)

Research-oriented example. These are useful context but should be treated as
less normative than `ReferenceExample`.
"""
struct ResearchStudyExample <: AbstractExample
    title::String
    summary::String
    objects::Vector{Type}
end

# ---------------------------------------------------------------------------
# The catalogue.
#
# `Example` is one of AGENTS.md's seven Core Objects, and its entire runtime
# realisation used to be the three struct definitions above -- never
# instantiated anywhere, so `summarize_registry().examples` answered "which
# examples should an agent imitate?" with three empty type NAMES, and the
# registry snapshot listed the same three under "## Examples". The curated
# precedents actually live as scripts in `examples/`, which the registry did
# not know about (2026-08-05_b audit, U12-16).
#
# `path` is a repository-relative string rather than a resolved path so the
# entry stays valid in a snapshot; `example_script_path` resolves it.
# ---------------------------------------------------------------------------

"""
    example_catalog() -> Vector{AbstractExample}

The curated example scripts, as `Example` objects the registry can answer with.

Each entry names a committed script under `examples/`, the Core Objects it
demonstrates, and what it is a precedent FOR. Resolve an entry's script with
[`example_script_path`](@ref).
"""
function example_catalog()
    return AbstractExample[
        ReferenceExample(
            "examples/machine_description.jl",
            "Complete machine-description workflow: retained cells and physical assemblies, " *
            "shared knobs and two lattices, generic saved optics/beam keywords/results, " *
            "registered data codecs, include bundles and definition sources, recursive " *
            "inspection and occurrence overrides, model comparison, CPU tracking and " *
            "the self-contained machine embedded in the artifact. The companion TOML " *
            "shows the complete output and its split source form.",
            Type[Machine, Lattice, LinearOptics, ReferenceParticle, Beam, TrackingTask, RunArtifact]),
        ReferenceExample(
            "examples/strong_strong_tracking.jl",
            "Crab-crossing electron-proton collision with two live beams through a " *
            "Poisson solver, the two rings declared as the lattices of one " *
            "machine. The production-shaped precedent for a strong-strong " *
            "simulation: how to build the two beams (each from its species and " *
            "energy as one ReferenceParticle), the collision element, the " *
            "solver and its slicing, what to observe, and how to declare each " *
            "ring as a BeamLine with its Lattice (its name) and gather both in a " *
            "Machine, which saves each ring's design reference as data " *
            "(data[:design_references]), the task selecting them by name with " *
            "the machine as its provenance (StrongStrongTask(machine[:ESR], " *
            "machine[:HSR]; machine = machine)), each beam attached to its " *
            "ring's lattice as the run's default (lattice.beam, tracked by " *
            "execute!(task)), and how the machine's " *
            "TOML snapshot is written beside the run artifact (write_machine; " *
            "the artifact embeds the same text, read(out, :machine)). Its configurable " *
            "development harness is test/examples/strong_strong_tracking.jl.",
            Type[StrongStrongTask, StrongStrongCollision, PICPoissonSolver,
                     LongitudinalSlicing, Beam, LinearOptics, ReferenceParticle,
                     Machine, Lattice, BeamLine]),
        ReferenceExample(
            "examples/weak_strong_tracking.jl",
            "A live weak proton beam colliding with a fixed soft-Gaussian strong " *
            "beam (GaussianStrongBeamSpec as one element, its own parameters beside the slicing) through a crab crossing. The precedent for weak-strong work, " *
            "and the smaller of the two tracking examples to read first; its " *
            "linear optics are two LinearOptics points (the IP and the crab " *
            "cavities) that the beam, the transfer maps, the chromaticity kick " *
            "and the radiation element flatten alike, and its weak beam takes " *
            "its species and energy as one ReferenceParticle.",
            Type[TrackingTask, GaussianStrongBeamSpec, ThinCrabCavitySpec, Beam, LinearOptics,
                 ReferenceParticle]),
        ReferenceExample(
            "examples/crab_cavity_noise.jl",
            "The weak-strong crab-crossing case with turn-by-turn RF phase and " *
            "amplitude noise on both proton crab cavities -- white, pink, a " *
            "tabulated record or a spectral rule (SpectralNoise: a target " *
            "spectrum over a chosen band, fixed or Rayleigh amplitudes, resolved " *
            "into a table when the line compiles) through one switch, each cavity on independent " *
            "streams; the weak beam takes its species and energy as one " *
            "ReferenceParticle. The precedent for declaring turn modulation and reading " *
            "back its execution receipt, its artifact provenance and -- with the " *
            "artifact's record_turn_values option on, as its default run has " *
            "it -- the per-turn outputs and physical fields, whose realised " *
            "rms it prints against the requested rms. It supports " *
            "three verification questions: does the rule generate the specified " *
            "noise (provenance and the recorded series' realised rms, read from " *
            "the artifact rather than by replaying the rule), what is the beam-beam response " *
            "(emittance growth and luminosity against the noise-free run), and " *
            "how do the rules compare. Its configurable development harness is " *
            "test/examples/crab_cavity_noise.jl; the numerical study is " *
            "validation/crab_cavity_noise_response.jl.",
            Type[TrackingTask, ThinCrabCavitySpec, TurnValue, RunArtifact, LinearOptics, ReferenceParticle]),
        ReferenceExample(
            "examples/weak_strong_machine_description.jl",
            "The weak-strong crab-crossing case with its beam line and its " *
            "ReferenceParticle read from a TOML machine snapshot " *
            "(examples/weak_strong_machine_description.toml, read_machine), a " *
            "module that derives the run's Lattice from the file through " *
            "with_overrides -- a WhiteNoise rule on every active harmonic of " *
            "both crab cavities, each slot its own stream -- the strong beam " *
            "in its physics form (charge, npart), its kick and luminosity scales " *
            "derived at compile from the run's Beam and read back from the " *
            ":strong_beam_scale receipt, the weak Beam built from the file's " *
            "reference, saved IP LinearOptics and ordinary Beam keywords from Machine.data, " *
            "and the TrackingTask run on the derived " *
            "lattice with a RunArtifact. The precedent for a lattice whose " *
            "definition of record is a file, for the module as the authoring " *
            "layer that derives what a run changes, and for checking that the " *
            "artifact embeds the derived machine and selected saved data " *
            "(read_machine(out) equal to that machine); it offers the weak-strong example's four " *
            "execution modes, :multiprocess included. Its " *
            "noise-free reference run is the same file with both rms at zero.",
            Type[TrackingTask, Lattice, ReferenceParticle, LinearOptics, Beam,
                 RunArtifact, ThinCrabCavitySpec,
                 GaussianStrongBeamSpec]),
        ReferenceExample(
            "examples/knob_control.jl",
            "One knob driving many element parameters, in two production-shaped " *
            "scenarios built on the strong-strong example's constants. The " *
            "precedent for parameterising a lattice rather than editing it.",
            # The objects a script NAMES (the suite's catalogue tripwire reads
            # each script for them): its knobs are declared through `@knob` and
            # `@knob_expr`, so `KnobRef`, which it never names, is not listed
            # (2026-10-18 audit F-190/U27-7).
            Type[TrackingTask, ElementSpec, BeamLine]),
        ReferenceExample(
            "examples/ring_integration.jl",
            "Compare particle survival and periodic tunes at two bend step counts " *
            "against the matching exact-dipole ring.",
            Type[RingIntegrationAnalysis, BeamLine, Phase6DRep, SBendSpec]),
        ReferenceExample(
            "examples/twiss_dispersion_dba_ring.jl",
            "The coupled Twiss and canonical dispersion analysis of a DBA ring with " *
            "a thin RF cavity, declared in a module through @elements with the " *
            "focusing strength on a knob under the root `ring`, a ReferenceParticle " *
            "the cavity takes as its reference and a Lattice fed to analyze: " *
            "the default run is :degraded by " *
            "the uncertified longitudinal selection, the certified second run is " *
            ":passed and prints tunes, dispersions, normal modes, matched beam " *
            "sizes and the residual checks. The precedent for a lattice module " *
            "(declarations only: including it twice builds an equal lattice), for " *
            "running an analysis and reading its result (every undetermined " *
            "quantity by its reason), and for turning the result into the " *
            "LinearOptics point every consumer accepts (linear_optics).",
            # The objects the script NAMES (the suite's catalogue tripwire reads
            # the script for each): the @elements block spells kinds, not types,
            # so BeamLine, SBendSpec and ThinRFCavitySpec are named by the
            # comments that map `line`, `sbend` and `thin_rf_cavity` onto them.
            Type[TwissDispersionAnalysis, Lattice, ReferenceParticle, BeamLine,
                 ThinRFCavitySpec, SBendSpec, LinearOptics]),
    ]
end

"""
    example_script_path(example) -> String

Absolute path of an [`example_catalog`](@ref) entry's script, resolved against
the package root. Throws if the script is missing, so a catalogue entry that
has been renamed or deleted cannot go unnoticed.
"""
function example_script_path(example::AbstractExample)
    root = normpath(joinpath(@__DIR__, "..", ".."))
    path = joinpath(root, example.title)
    isfile(path) || throw(ArgumentError(
        "example catalogue entry $(repr(example.title)) names a script that " *
        "does not exist at $(path); the catalogue in src/examples/Examples.jl " *
        "has fallen behind the repository"))
    return path
end

# `description` methods for these three types live in `src/registry/Registry.jl`
# beside every other object's, and are not repeated here.

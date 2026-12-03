#=
Composable machine description: two lattices, shared knobs and definitions,
retained cells and a physical assembly, user-selected saved data, file bundles,
source locations, recursive inspection, one-occurrence trims and comparison.

Purpose: a complete example of the description APIs. The saved optics and
analysis record are user inputs, not a claim of periodic matching. Beam keyword
definitions remain ordinary NamedTuples and the live beam is made for a run.
Structure: config; @elements; facility Machine; split/read/source-map checks in
a temporary directory; occurrence variant; CPU tracking and artifact read-back.
Inputs: none beyond this file. The committed machine_description.toml and
machine_description_bundle.toml show the output and an include-bundle form.
Outputs: result/<seed>/<case_name>.toml and .h5 (paths printed for suite cleanup).
Temporary split bundles are removed on completion. No environment overrides.
Run: julia --project=. --threads=4 examples/machine_description.jl
The configurable physics harness is test/examples/strong_strong_tracking.jl;
before/after runtime measurements use profiling/benchmark_machine_description.jl.
=#
if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using TOML

config = (
    case_name = "machine_description",
    result_dir = joinpath(@__DIR__, "..", "result"),
    seed = 20261129,
    n_macro = 128,
    turns = 3,
    threads = 1,
    rng_id = 17,
)

set_global_rng!(seed=config.seed, method=:philox)
@knob machine_demo.k1 = 1.0
moments = ScheduledObserver(MomentObserver(; name="proton"))

@elements Float64 begin
    QF = quadrupole(L=0.2, k1=@knob_expr(machine_demo.k1))
    QD = quadrupole(L=0.2, k1=@knob_expr(-machine_demo.k1))
    D = drift(L=1.0)
    FODO = line(QF, D, QD, D; tags=(:arc_cell,))
    # This line has physical state and remains one rigid assembly at runtime.
    CRYO = line(QF, D, QD, D; tags=(:cryostat,), x_offset=1e-4)
    HSR = line(FODO, FODO, CRYO, moments; expand=false)
    ESR = line(FODO, FODO, FODO; expand=false)
end
# The macro's `line` form forwards to BeamLine; its keywords preserve the
# hierarchy exactly as the ordinary constructor's keywords do.

proton = ReferenceParticle(:proton; E0=275.0e9)
electron = ReferenceParticle(:electron; E0=10.0e9)
# A lattice carries no reference (API migration stage 4C): the beam does. Each
# ring's design reference is saved data, `data[:design_references][:NAME]`.
hsr = Lattice(HSR; knob_root=:machine_demo)
esr = Lattice(ESR; knob_root=:machine_demo)

ip = LinearOptics(; beta=(2.0, 3.0, 3.0), alpha=(0, 0, 0),
                    mu=(0.0, 0.0, 0.0), frame=:example_ip)
beam_definition = (
    distribution = :gaussian,
    npart = 6.881e10,
    # The rms emittances of the decoupled modes at `ip` (m rad, m rad, m): the
    # sizes (95 um, 8.5 um, 6 cm) as emit = sigma^2 / beta (API migration stage 3).
    emit = (95e-6, 8.5e-6, 0.06) .^ 2 ./ ip.twiss.beta,
    cutoff = 5.0,
)
model = Machine("EXAMPLE";
    lattices=(hsr, esr), knob_root=:machine_demo,
    data=Dict(
        :design_references => Dict{Symbol,Any}(:HSR => proton, :ESR => electron),
        :ip_optics => ip,
        :weak_beam => beam_definition,
        :notes => "Two rings share definitions; saved values are chosen by the user.",
        :analysis_snapshot => (label="historical calculation", beta_estimate=[4.0, 5.0],
                               valid_for_current_lattice=false),
        :user_dictionary => Dict{String,Any}("type"=>"ordinary user key", "kind"=>:diagnostic),
    ))

println("Facility: ", model)
println("HSR hierarchy:\n", line_tree(model[:HSR]))
println("HSR physical placements (path, kind, s [m], length [m]):")
for row in placement_table(model[:HSR])
    println("  ", (row.path, row.kind, row.s, row.L))
end
@assert length(find_placements(model[:HSR], QuadrupoleSpec)) == 6
@assert length(find_placements(model[:HSR], :arc_cell)) == 8

# Both split modes are complete source descriptions. Reverse include order to
# demonstrate that forward references are resolved after collecting definitions.
mktempdir() do dir
    for split in (:lattice, :section)
        entry = joinpath(dir, "$(split).toml")
        write_machine(entry, model; split=split)
        loaded, receipt = read_machine(entry; receipt=true)
        @assert isempty(machine_diff(model, loaded))
        println("  ", split, " bundle: ", length(receipt.files), " source files")
        println("  QF source: ", source_location(receipt, "lattices.HSR.elements.QF"))
        document = TOML.parsefile(entry)
        reverse!(document["include"])
        open(entry, "w") do io
            TOML.print(io, document; sorted=true)
        end
        @assert isempty(machine_diff(model, read_machine(entry)))
    end
end

# One occurrence changes; the source's family and the other ring are untouched.
variant = with_overrides(model, :HSR, "HSR/FODO[2]/QF" => (kn=(0.0, 1.05),))
@assert variant[:HSR].line[1].spec === model[:HSR].line[1].spec
@assert variant[:ESR] === model[:ESR]
@assert getparam(only(find_placements(model[:HSR], "HSR/FODO[2]/QF")).entry, :kn) != (0.0, 1.05)
println("Variant changes:")
foreach(println, machine_diff(model, variant))

# Extension example: no arbitrary Julia is evaluated by the reader. A custom
# type registers an explicit data payload and reconstruction function. The
# main output below uses built-in types, so it can also be read without this
# example-specific registration.
struct MachineDesignAnnotation
    label::String
    estimate::Vector{Float64}
end
register_machine_data_type!(MachineDesignAnnotation;
    name="MachineDesignExampleAnnotation",
    encode=x -> (label=x.label, estimate=x.estimate),
    decode=d -> MachineDesignAnnotation(d.label, d.estimate))
custom = Machine(hsr; data=(annotation=MachineDesignAnnotation("user result", [1.0, 2.0]),))
custom_readback = parse_machine(machine_toml(custom))
@assert custom_readback.data[:annotation].estimate == [1.0, 2.0]

outdir = joinpath(config.result_dir, string(config.seed))
mkpath(outdir)
snapshot_path = joinpath(outdir, config.case_name * ".toml")
artifact_path = joinpath(outdir, config.case_name * ".h5")
write_machine(snapshot_path, variant)
loaded = read_machine(snapshot_path)
@assert isempty(machine_diff(variant, loaded))

# Select the ring for this run and explicitly carry the chosen saved data: the task tracks the
# lattice selected by name, and `machine = run_model` keeps the machine (its name, roots and data)
# as the task's provenance, the snapshot its run artifact embeds.
run_model = Machine("HSR_RUN"; lattices=(loaded[:HSR],), knob_root=:machine_demo, data=loaded.data)
policy = CPUThreadsExecutionPolicy(threads=config.threads)
beam = Beam(config.n_macro, policy;
    reference=run_model.data[:design_references][:HSR],
    optics=run_model.data[:ip_optics],
    run_model.data[:weak_beam]...,
    rng_id=config.rng_id)
task = TrackingTask(run_model[:HSR]; machine=run_model, policy=policy, artifact=RunArtifact(artifact_path))
execute!(task, beam; turns=config.turns)
out = TaskOutput(artifact_path)
@assert isempty(machine_diff(run_model, read_machine(out)))
@assert read_machine(out).data[:analysis_snapshot].valid_for_current_lattice === false
println("artifact = ", normpath(artifact_path))
println("machine snapshot = ", normpath(snapshot_path))
println("MACHINE-DESCRIPTION-EXAMPLE-PASS turns=", config.turns, " particles=", length(beam.rep))

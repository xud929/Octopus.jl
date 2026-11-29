using Octopus, Test

@testset "Retained task placements read current overrides" begin
    drift = DriftSpec(; name="D", L=1.0)
    cell = BeamLine("CELL", drift)
    ring = BeamLine("RING", cell; expand=false)
    lattice = Lattice("RING"; line=ring)
    task = TrackingTask(lattice; policy=CPUThreadsExecutionPolicy(threads=1))
    cell[1].L = 2.0
    @test getparam(only(task.elements), :L) == 2.0
    original = Phase6DRep([0.0], [1e-4], [0.0], [0.0], [0.0], [0.0])
    control = Phase6DRep([0.0], [1e-4], [0.0], [0.0], [0.0], [0.0])
    execute!(task, original; turns=1)
    execute!(TrackingTask(lattice; policy=CPUThreadsExecutionPolicy(threads=1)), control; turns=1)
    @test coordinate_arrays(original) == coordinate_arrays(control)
end

@testset "Snapshot versions require integer tokens" begin
    text = machine_toml(Machine(Lattice("RING"; line=BeamLine("RING", DriftSpec(; L=1.0)))))
    for token in ("true", "1.0", "2.0")
        @test_throws ArgumentError parse_machine(replace(text, "format = 1" => "format = " * token))
    end
end

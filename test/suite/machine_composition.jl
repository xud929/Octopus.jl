using TOML
using Random
import CUDA

struct _MDCSavedResult
    label::String
    values::Vector{Float64}
end
Base.:(==)(a::_MDCSavedResult, b::_MDCSavedResult) = a.label == b.label && a.values == b.values
Base.isequal(a::_MDCSavedResult, b::_MDCSavedResult) = a == b
Base.hash(a::_MDCSavedResult, h::UInt) = hash((a.label, a.values), h)
_mdc_encode_result(r::_MDCSavedResult) = (label=r.label, values=r.values)
_mdc_decode_result(d) = _MDCSavedResult(d.label, d.values)

struct _MDCWrappedVector <: AbstractVector{Float64}
    values::Vector{Float64}
    label::String
end
_MDCWrappedVector(values) = _MDCWrappedVector(values, "default")
Base.size(v::_MDCWrappedVector) = size(v.values)
Base.IndexStyle(::Type{_MDCWrappedVector}) = IndexLinear()
Base.getindex(v::_MDCWrappedVector, i::Int) = v.values[i]
Base.isequal(a::_MDCWrappedVector, b::_MDCWrappedVector) = a.label == b.label && isequal(a.values, b.values)
Base.:(==)(a::_MDCWrappedVector, b::_MDCWrappedVector) = isequal(a, b)
Base.hash(v::_MDCWrappedVector, h::UInt) = hash((v.label, v.values), h)
_mdc_encode_vector(v::_MDCWrappedVector) = (values=v.values, label=v.label)
_mdc_decode_vector(d) = _MDCWrappedVector(d.values, d.label)

function _mdc_fixture(; data=Dict{Symbol,Any}())
    @elements Float64 begin
        QF = quadrupole(L=0.2, k1=1.0)
        QD = quadrupole(L=0.2, k1=-1.0)
        D = drift(L=1.0)
        FODO = line(QF, D, QD, D)
        RING = line(FODO, FODO; expand=false)
    end
    lattice = Lattice(RING)    # a lattice reference until API migration stage 4C; nothing here read it
    return (QF=QF, QD=QD, D=D, cell=FODO, ring=RING, lattice=lattice,
            machine=Machine(lattice; data=data))
end

function _mdc_rep(n=32)
    coords = ntuple(j -> [1.0e-5 * sin(j + 6i) for i in 1:n], 6)
    return Phase6DRep(coords...)
end

@testset "Machine composition: expansion is explicit and the default preserves legacy construction" begin
    f = _mdc_fixture()
    flat = BeamLine("RING", f.cell, f.cell)
    @test length(flat) == 8
    @test length(f.ring) == 2
    @test !hasparam(f.ring, :expand)
    @test f.ring[1].spec === f.ring[2].spec === f.cell
    @test [r.path for r in placement_table(f.ring)] == entry_path.(line_entries(flat))
    @test [r.path for r in placement_table(f.ring)] ==
        ["RING/FODO/QF", "RING/FODO/D", "RING/FODO/QD", "RING/FODO/D[2]",
         "RING/FODO[2]/QF", "RING/FODO[2]/D", "RING/FODO[2]/QD", "RING/FODO[2]/D[2]"]
    @test length(repeat(f.cell, 3)) == 12
    @test length(repeat(f.cell, 3; expand=false)) == 3
    # refused by name since plan step 5b, item (f) (a `::Bool` keyword's unnamed TypeError before it)
    @test_throws "BeamLine(\"BAD\"): expand must be true or false; got 1 of type Int64" BeamLine("BAD", f.cell; expand=1)
    @test_throws "repeat: expand must be true or false; got :no of type Symbol" repeat(f.cell, 2; expand=:no)
    @test_throws ArgumentError BeamLine(; name="BAD", entries=line_entries(f.ring), expand=false)
    @test_throws ArgumentError repeat(f.cell, 0; expand=false)
    assembly = BeamLine("ASSEMBLY", f.cell; x_offset=1e-4)
    @test length(BeamLine("OUTER", assembly; expand=true)) == 1
    @test length(BeamLine("OUTER", (f.cell, [f.cell]); expand=false)) == 2
    reversed = reverse(f.ring)
    @test reversed[1].spec === reversed[2].spec
    @test reversed[1].spec !== f.cell
    @test [r.path for r in placement_table(reversed)] == collect(entry_path.(line_entries(reverse(flat))))
    reversed[1].x_offset = 1e-4
    @test isempty(f.ring[2].overrides)
end

@testset "Machine composition: recursive inspection and overrides isolate one shared-cell occurrence" begin
    f = _mdc_fixture(data=(note="kept",))
    rows = placement_table(f.machine)
    @test length(rows) == 8
    @test length(placement_table(f.ring; leaves=false)) == 10
    @test rows[5].indices == [2, 1]
    @test rows[5].s ≈ 2.4
    @test sum(row.L for row in rows) ≈ 4.8
    @test length(find_placements(f.ring, QuadrupoleSpec)) == 4
    @test only(find_placements(f.ring, "RING/FODO[2]/QF")).indices == [2, 1]
    @test occursin("FODO[2]", line_tree(f.lattice))
    @test occursin("shared", line_tree(f.lattice))
    rows[1].entry.x_offset = 3e-4
    @test isempty(f.cell[1].overrides)
    changed = with_overrides(f.machine, :RING, "RING/FODO[2]/QF" => (kn=(0.0, 1.3),))
    ring = changed[:RING].line
    @test ring[1].spec === f.cell
    @test ring[2].spec !== f.cell
    @test getparam(ring[2].spec[1], :kn) == (0.0, 1.3)
    @test getparam(f.cell[1], :kn) == (0.0, 1.0)
    @test ring[2].spec[2].spec === f.D
    @test changed.data == f.machine.data
    changed.data[:note] = "variant"
    @test f.machine.data[:note] == "kept"
    shifted = with_overrides(f.lattice, "RING/FODO[2]" => (x_offset=2e-4,))
    @test shifted.line[1].spec === shifted.line[2].spec === f.cell
    @test shifted.line[2].x_offset == 2e-4
    @test_throws ArgumentError with_overrides(f.lattice, "RING/FODO[3]/QF" => (L=0.3,))
    @test_throws ArgumentError with_overrides(f.lattice, "RING/FODO[2]/QF" => (k1=1.3,))
    @test_throws ArgumentError with_overrides(f.lattice, "RING/FODO[2]/QF" => (typo=1.3,))
    @test_throws ArgumentError with_overrides(f.lattice, "RING/FODO[2]" => (L=0.3,))
    @test_throws ArgumentError with_overrides(f.lattice, "RING/FODO[2]" => (expand=false,))
    loop = BeamLine("LOOP")
    push!(line_entries(loop), LineEntry(loop, [("LOOP", 1), ("LOOP", 1)]))
    @test_throws ArgumentError placement_table(loop)
end

@testset "Machine composition: saved records preserve BigFloat precision and registered containers" begin
    point = setprecision(BigFloat, 256) do
        v = BigFloat("1.234567890123456789012345678901234567890123456789")
        LinearOptics{BigFloat}(; beta=(v, v + 1, v + 2), alpha=(v / 10, v / 20, v / 30),
            mu=(v, v / 2, v / 3), s=v, frame=:saved)
    end
    model = _mdc_fixture(data=(point=point,)).machine
    text = machine_toml(model)
    loaded = setprecision(BigFloat, 128) do
        parse_machine(text)
    end
    restored = loaded.data[:point]
    @test precision(restored.twiss.beta[1]) == 256
    @test isequal(restored.twiss.beta, point.twiss.beta)
    @test isequal(restored.mu, point.mu) && isequal(restored.s, point.s)
    @test model == loaded && hash(model) == hash(loaded)
    @test isempty(machine_diff(model, loaded))
    register_machine_data_type!(_MDCWrappedVector; name="MachineCompositionWrappedVector",
                               encode=_mdc_encode_vector, decode=_mdc_decode_vector)
    custom = _mdc_fixture(data=(vector=_MDCWrappedVector([1.0, 2.0]),)).machine
    result = parse_machine(machine_toml(custom)).data[:vector]
    @test result isa _MDCWrappedVector
    @test result.values == [1.0, 2.0]
    different = _mdc_fixture(data=(vector=_MDCWrappedVector([1.0, 2.0], "different"),)).machine
    @test custom != different
    @test !isempty(machine_diff(custom, different))
    for (i, T) in enumerate((Float64, Nothing, Type, Complex{Float16}, AbstractString, Union{Nothing,_MDCWrappedVector}))
        @test_throws ArgumentError register_machine_data_type!(T; name="OverrideIntrinsic$(i)", encode=identity, decode=identity)
    end
    for tag in keys(Octopus._MACHINE_DATA_FIELDS)
        message = try
            register_machine_data_type!(Ref{Float64}; name=tag, encode=identity, decode=identity)
            "ACCEPTED"
        catch err
            sprint(showerror, err)
        end
        @test occursin("reserved", message)
    end
    doc = TOML.parse(machine_toml(_mdc_fixture(data=(dictionary=Dict("key"=>1), character='x')).machine))
    doc["data"]["dictionary"]["entries"][1]["typo"] = 1
    @test_throws ArgumentError parse_machine(sprint(io -> TOML.print(io, doc)))
    delete!(doc["data"]["dictionary"]["entries"][1], "typo")
    doc["data"]["character"]["value"] = [7]
    @test_throws ArgumentError parse_machine(sprint(io -> TOML.print(io, doc)))
end

@testset "Machine composition: saved container shapes are strict and unsaved cyclic data stays reflexive" begin
    # A saved `ReferenceParticle` (API migration stage 4C) is a tag with a sequence field (`knob_roots`): the
    # coverage tripwire below derives the expected set from `_MACHINE_DATA_FIELDS`, so the model holds one.
    model = _mdc_fixture(data=(tuple=(), named=(a=1,), dictionary=Dict{String,Any}(), array=[7],
                               reference=ReferenceParticle(:proton; E0=275.0e9))).machine
    doc = TOML.parse(machine_toml(model))
    covered = Set{Tuple{String,String}}()
    for (key, payload) in doc["data"]
        tag = payload["type"]
        for field in Octopus._MACHINE_DATA_FIELDS[tag][3]
            malformed = deepcopy(doc)
            malformed["data"][key][field] = ""
            @test_throws ArgumentError parse_machine(sprint(io -> TOML.print(io, malformed)))
            push!(covered, (tag, field))
        end
    end
    expected = Set((tag, field) for (tag, schema) in Octopus._MACHINE_DATA_FIELDS for field in schema[3])
    @test covered == expected
    cycle = Dict{String,Any}()
    cycle["self"] = cycle
    cyclic = _mdc_fixture(data=(cycle=cycle,)).machine
    copied = Machine(cyclic[:RING]; data=cyclic.data)
    @test cyclic == cyclic && cyclic == copied
    @test hash(cyclic) == hash(copied)
    @test_throws ArgumentError machine_toml(cyclic)
end

@testset "Machine composition: selected data preserves types independently of physics validity" begin
    register_machine_data_type!(_MDCSavedResult; name="MachineCompositionTestResult",
                               encode=_mdc_encode_result, decode=_mdc_decode_result)
    ip = LinearOptics{Float32}(; beta=(1, 2, 3), alpha=(0.1, 0.2, 0.3),
                              R=(0.01, 0.02, -0.01, 0.03), frame=:stored, mu=(0, 0, 0))
    data = Dict{Symbol,Any}(
        :ip => ip, :beam => (distribution=:gaussian, npart=6.881e10, sigma=(95e-6, 8.5e-6, 0.06), cutoff=5.0),
        :numbers => (Int8(-2), UInt64(typemax(UInt64)), Float16(0.5), Float32(0.25),
                     BigInt(2)^100, BigFloat("1.25"; precision=128), 1.0f0 + 2.0f0im, 'q'),
        :dictionary => Dict{String,Any}("type" => "ordinary user key", "kind" => :anything,
                                        "sha256" => "not-a-table-digest"),
        :matrix => reshape(Float32.(1:12), 3, 4),
        :empty => Float32[], :nothing => nothing,
        :result => _MDCSavedResult("old calculation", [1.0, 2.0]))
    f = _mdc_fixture(data=data)
    text = machine_toml(f.machine)
    @test startswith(text, "format = 3")
    restored = parse_machine(text)
    @test isequal(restored.data, data)
    @test restored.data[:ip] isa LinearOptics{Float32}
    @test typeof(restored.data[:matrix]) === Matrix{Float32}
    @test typeof(restored.data[:empty]) === Vector{Float32}
    @test typeof.(restored.data[:numbers]) == typeof.(data[:numbers])
    @test precision(restored.data[:numbers][6]) == 128
    @test restored.data[:dictionary]["type"] == "ordinary user key"
    @test restored.data[:result] isa _MDCSavedResult
    @test isequal(restored.data[:ip], ip) # no comparison to the unrelated FODO optics
    @test hash(restored) == hash(f.machine)
    @test_throws ArgumentError Machine(f.lattice; data=Dict{Any,Any}(:a=>1, "a"=>2))
    @test_throws ArgumentError Machine(f.lattice; data=Dict(1=>2))
    @test_throws ArgumentError machine_toml(Machine(f.lattice; data=(callback=sin,)))
    loop = Dict{String,Any}()
    loop["self"] = loop
    @test_throws ArgumentError machine_toml(Machine(f.lattice; data=(loop=loop,)))
    @test_throws ArgumentError parse_machine(replace(text, "type = \"LinearOptics\"" => "type = \"UnknownOptics\""))
    @test_throws ArgumentError parse_machine(replace(text, "format = 3" => "format = 1"))
    @test isequal(parse_machine(replace(text, "format = 3" => "format = 2")).data, data)   # format 2 with [data] reads as before
    @test startswith(machine_toml(_mdc_fixture().machine), "format = 3")   # one current format (API migration stage 4C)
    plain = machine_toml(_mdc_fixture().machine)
    for token in ("true", "1.0", "2.0", "99")
        @test_throws ArgumentError parse_machine(replace(plain, "format = 3" => "format = " * token))
    end
end

@testset "Machine composition: includes resolve forward references and report definition sources" begin
    f = _mdc_fixture(data=(note="included",))
    mktempdir() do dir
        complete = joinpath(dir, "complete.toml")
        split = joinpath(dir, "split.toml")
        write_machine(complete, f.machine)
        write_machine(split, f.machine; split=:section)
        loaded, receipt = read_machine(split; receipt=true)
        @test isempty(machine_diff(f.machine, loaded))
        @test length(loaded[:RING].line) == 2
        @test loaded[:RING].line[1].spec === loaded[:RING].line[2].spec
        location = source_location(receipt, "lattices.RING.elements.QF")
        @test endswith(location.file, "elements.toml")
        @test location.table == "lattices.RING.elements.QF"
        @test all(length(digest) == 64 for digest in values(receipt.source_hashes))
        doc = TOML.parsefile(split)
        reverse!(doc["include"])
        open(split, "w") do io
            TOML.print(io, doc; sorted=true)
        end
        @test machine_toml(read_machine(split)) == machine_toml(f.machine)
        @test isempty(machine_diff(complete, split))
        @test read_lattice(split) == f.lattice
        @test_throws ArgumentError parse_machine(read(split, String))
        # Canonical-file duplicates are loaded once.
        push!(doc["include"], first(doc["include"]))
        open(split, "w") do io
            TOML.print(io, doc; sorted=true)
        end
        @test isempty(machine_diff(read_machine(split), f.machine))
        conflict = joinpath(dir, "conflict.toml")
        write(conflict, "[lattices.RING.elements.QF]\nL = 0.9\n")
        push!(doc["include"], "conflict.toml")
        open(split, "w") do io
            TOML.print(io, doc; sorted=true)
        end
        message = try
            read_machine(split)
            "did not refuse"
        catch err
            sprint(showerror, err)
        end
        @test occursin("conflicting definition", message)
        @test occursin("elements.toml", message) && occursin("conflict.toml", message)
        a, b = joinpath(dir, "a.toml"), joinpath(dir, "b.toml")
        write(a, "format = 2\ninclude = [\"b.toml\"]\n")
        write(b, "include = [\"a.toml\"]\n")
        @test_throws ArgumentError read_machine(a)
        write(b, "include = [\"missing.toml\"]\n")
        @test_throws ArgumentError read_machine(a)
        @test_throws ArgumentError write_machine(joinpath(dir, "invalid.toml"), f.machine; split=:bad)
        @test !isfile(joinpath(dir, "invalid.toml"))
    end
end

@testset "Machine composition: bulk saved data and split bundles retain the same values" begin
    f = _mdc_fixture(data=(table=reshape(Float32.(1:8192), 64, 128),
                           sha256=repeat("a", 64), type="ordinary user key"))
    mktempdir() do dir
        for split in (:none, :lattice, :section)
            path = joinpath(dir, "$(split).toml")
            write_machine(path, f.machine; split=split)
            restored = read_machine(path)
            @test restored.data[:table] == f.machine.data[:table]
            @test restored.data[:table] isa Matrix{Float32}
            @test restored.data[:sha256] == repeat("a", 64)
            @test isempty(machine_diff(f.machine, restored))
        end
        artifact = joinpath(dir, "saved_arrays.h5")
        # The lattice with its machine as provenance (API migration stage 5; `TrackingTask(f.machine)` is deprecated).
        execute!(TrackingTask(f.lattice; machine=f.machine, policy=CPUThreadsExecutionPolicy(threads=1), artifact=artifact),
                 _mdc_rep(); turns=1)
        embedded = read_machine(TaskOutput(artifact))
        @test embedded.data[:table] == f.machine.data[:table]
        @test embedded.data[:sha256] == repeat("a", 64)
    end
end

@testset "Machine composition: literal ref suffixes remain unique and mixed-version readers retain sources" begin
    objects = (DriftSpec(; name="QF", L=1.0), DriftSpec(; name="QF", L=2.0),
               DriftSpec(; name="QF#2", L=3.0), DriftSpec(; name="QF#3", L=4.0))
    original = Machine(Lattice(BeamLine("RING", objects...)))
    @test parse_machine(machine_toml(original)) == original
    a = Lattice(BeamLine("A", DriftSpec(; L=1.0)))
    b = Lattice(BeamLine("B", DriftSpec(; L=2.0)))
    mktempdir() do dir
        one, two = joinpath(dir, "one.toml"), joinpath(dir, "two.toml")
        write_machine(one, a)
        # The writer writes format 3 (API migration stage 4C); `one` restated as format 1 keeps the
        # mixed versions this testset reads.
        write(one, replace(read(one, String), "format = 3\n" => "format = 1\n"))
        write_machine(two, Machine(b; data=(note="saved",)); split=:section)
        model, receipt = read_machine(one, two; name="M", receipt=true)
        @test model.data[:note] == "saved"
        @test receipt.format == 3 && receipt.formats == [1, 3]
        @test source_location(receipt, "lattices.A.elements.DRIFT").file == realpath(one)
        @test endswith(source_location(receipt, "lattices.B.elements.DRIFT").file, "elements.toml")
    end
end

@testset "Machine composition: saved weak-strong initialization preserves the original beam" begin
    model = read_machine(joinpath(pkgdir(Octopus), "examples", "weak_strong_machine_description.toml"))
    lattice = model[:HSR]
    map = only(e.spec for e in line_entries(lattice) if entry_path(e) == "HSR/ONE_TURN")
    beta = getparam(map, :beta1)
    original_point = LinearOptics(; beta=beta, alpha=getparam(map, :alpha1),
        zeta=getparam(map, :zeta1), eta=getparam(map, :eta1),
        R=getparam(map, :R1), form=getparam(map, :form1))
    original_keywords = (npart=0.6881e11,
        emit=((95.0e-6)^2 / beta[1], (8.5e-6)^2 / beta[2], 6.0e-2 * 6.6e-4), cutoff=5.0)
    @test isequal(model.data[:ip_optics], original_point)
    @test isequal(model.data[:weak_beam], original_keywords)
    policy = CPUThreadsExecutionPolicy(threads=1)
    # The design reference is the snapshot's saved data (format 3; a lattice carried it until API migration stage 4C).
    reference = model.data[:design_references][:HSR]
    original = Beam(128, policy; reference=reference, optics=original_point,
                    original_keywords..., rng=Random.Xoshiro(1234))
    saved = Beam(128, policy; reference=reference, optics=model.data[:ip_optics],
                 model.data[:weak_beam]..., rng=Random.Xoshiro(1234))
    @test coordinate_arrays(original) == coordinate_arrays(saved)
    @test Octopus._beam_scalars(original) === Octopus._beam_scalars(saved) && original.reference == saved.reference &&
          original.npart === saved.npart
end

@testset "Machine composition: structural nesting reaches unchanged CPU tracking consumers" begin
    f = _mdc_fixture()
    flat = Lattice(BeamLine("RING", f.cell, f.cell))
    policy = CPUThreadsExecutionPolicy(threads=Threads.nthreads(:default))
    a, b = _mdc_rep(), _mdc_rep()
    ta, tb = TrackingTask(flat; policy=policy), TrackingTask(f.lattice; policy=policy)
    execute!(ta, a; turns=4)
    execute!(tb, b; turns=4)
    @test coordinate_arrays(a) == coordinate_arrays(b)
    @test typeof(Octopus._runtime_entries(ta, a)) === typeof(Octopus._runtime_entries(tb, b))
    # Hooks must be exposed at task level even when authored inside a cell.
    observer = ScheduledObserver(MomentObserver(; name="nested_moments"))
    observed_cell = BeamLine("OBS", f.D, observer)
    observed = Lattice(BeamLine("OBSERVED", observed_cell, observed_cell; expand=false))
    @test length(Octopus._element_tuple(observed)) == 4
    @test count(e -> e.spec === observer, Octopus._element_tuple(observed)) == 2
end

@testset "Machine composition: saved-data mutations reach each artifact window" begin
    f = _mdc_fixture(data=(note="initial", values=[1.0, 2.0]))
    mktempdir() do dir
        path = joinpath(dir, "windows.h5")
        task = TrackingTask(f.lattice; machine=f.machine, policy=CPUThreadsExecutionPolicy(threads=1),
                            artifact=RunArtifact(path; append=true))      # the explicit selection (API migration stage 5)
        rep = _mdc_rep()
        execute!(task, rep; turns=1)
        f.machine.data[:note] = "changed"
        f.machine.data[:values][1] = 3.0
        execute!(task, rep; turns=1)
        empty!(f.machine.data)
        execute!(task, rep; turns=1)
        out = TaskOutput(path)
        @test read_machine(out; slot=1).data[:note] == "initial"
        @test read_machine(out; slot=2).data[:note] == "changed"
        @test read_machine(out; slot=1).data[:values] == [1.0, 2.0]
        @test read_machine(out; slot=2).data[:values] == [3.0, 2.0]
        @test isempty(read_machine(out; slot=3).data)
    end
end

@testset "Machine composition: changed admitted assembly boundaries fail explicitly on both task kinds" begin
    cell = BeamLine("CELL", QuadrupoleSpec(; name="Q", L=0.4, k1=1.0))
    ring = BeamLine("RING", cell; expand=false)
    policy = CPUThreadsExecutionPolicy(threads=1)
    task = TrackingTask(ring; policy=policy)
    execute!(task, _mdc_rep(); turns=1)
    ring[1].x_offset = 1e-4
    message = try
        execute!(task, _mdc_rep(); turns=1)
        "ACCEPTED"
    catch err
        sprint(showerror, err)
    end
    @test occursin("RING/CELL", message) && occursin("rebuild the task", message)
    @test task.next_turn[] == 1
    @test execute!(TrackingTask(ring; policy=policy), _mdc_rep(); turns=1) isa Phase6DRep
    for setting in (1e-4,1e-4*TURN)
        flat = BeamLine("FLAT",DriftSpec(L=.5))
        one = TrackingTask(flat;policy)
        two = StrongStrongTask(flat,flat;policy)
        Octopus._runtime_entries(one)
        Octopus._strong_strong_runtime_blocks(two,1)
        flat.x_offset = setting
        @test_throws "gained assembly state" Octopus._runtime_entries(one)
        @test_throws "gained assembly state" Octopus._strong_strong_runtime_blocks(two,1)
    end
    source_cell = BeamLine("SOURCE", DriftSpec(; L=1.0))
    source_ring = BeamLine("SOURCE_RING", source_cell; expand=false)
    source_task = TrackingTask(source_ring; policy=policy)
    source_cell.x_offset = 0.0
    @test_throws ArgumentError execute!(source_task, _mdc_rep(); turns=1)
    replace_cell = BeamLine("REPLACE", DriftSpec(; name="D", L=1.0))
    replace_ring = BeamLine("REPLACE_RING", replace_cell; expand=false)
    replace_task = TrackingTask(replace_ring; policy=policy)
    execute!(replace_task, _mdc_rep(); turns=1)
    replace_cell.entries = line_entries(BeamLine("REPLACE", DriftSpec(; name="D", L=2.0)))
    @test_throws ArgumentError execute!(replace_task, _mdc_rep(); turns=1)
    ip = StrongStrongCollision(:boundary_ip)
    collision_cell = BeamLine("COLLISION", ip, DriftSpec(; L=1.0))
    a = BeamLine("A", collision_cell; expand=false)
    b = BeamLine("B", collision_cell; expand=false)
    paired = StrongStrongTask(a, b; policy=policy)
    Octopus._strong_strong_runtime_blocks(paired, 1)
    a[1].x_offset = 1e-4
    @test_throws ArgumentError Octopus._strong_strong_runtime_blocks(paired, 1)
end

@testset "Machine composition: reflection and knob reports follow full retained occurrences" begin
    @knob mdc_nested_report.k1 = 1.0
    q = QuadrupoleSpec(; name="Q", L=0.4, k1=@knob_expr(mdc_nested_report.k1))
    d = DriftSpec(; name="D", L=1.0)
    cell = BeamLine("CELL", q, d)
    flat = BeamLine("R", cell, cell)
    nested = BeamLine("R", cell, cell; expand=false)
    report = sprint(io -> knob_report(nested; io=io))
    @test occursin("R/CELL/Q", report) && occursin("R/CELL[2]/Q", report)
    a, b = _mdc_rep(), _mdc_rep()
    policy = CPUThreadsExecutionPolicy(threads=1)
    execute!(TrackingTask(reverse(flat); policy=policy), a; turns=2)
    execute!(TrackingTask(reverse(nested); policy=policy), b; turns=2)
    @test coordinate_arrays(a) == coordinate_arrays(b)
    physical = BeamLine("ASSEMBLY", cell; x_offset=1e-4)
    outer = BeamLine("OUTER", physical, d; expand=false)
    @test reverse(outer)[2].spec === physical
    # Existing expansion is one insertion level; a child's explicit retained
    # definition is preserved. Task admission still resolves every level.
    one_level = BeamLine("OUTER", nested; expand=true)
    @test length(one_level) == 2 && length(placement_table(one_level)) == 4
end

@testset "Machine composition: admitted nested placements observe source override mutations" begin
    cell = BeamLine("CELL", DriftSpec(; name="D", L=1.0))
    lattice = Lattice(BeamLine("RING", cell; expand=false))
    policy = CPUThreadsExecutionPolicy(threads=1)
    task = TrackingTask(lattice; policy=policy)
    # Compile once before the mutation to exercise the epoch invalidation.
    execute!(task, _mdc_rep(); turns=1)
    cell[1].L = 2.0
    @test getparam(only(task.elements), :L) == 2.0
    a, b = _mdc_rep(), _mdc_rep()
    execute!(task, a; turns=1)
    execute!(TrackingTask(lattice; policy=policy), b; turns=1)
    @test coordinate_arrays(a) == coordinate_arrays(b)
end

function _mdc_collision_case(policy)
    solver = GaussianPoissonSolver(; slicing=LongitudinalSlicing(method=:normal_quantile, nslices=3))
    ip = StrongStrongCollision(:mdc_ip; poisson_solver=solver)
    map1 = Linear6DSpec(; beta1=(0.55, 0.056, 12.7), beta2=(0.55, 0.056, 12.7),
                         dmu=2pi .* (0.08, 0.14, -0.069))
    map2 = Linear6DSpec(; beta1=(0.8, 0.072, 90.9), beta2=(0.8, 0.072, 90.9),
                         dmu=2pi .* (0.228, 0.210, -0.01))
    cell1, cell2 = BeamLine("ECELL", ip, map1), BeamLine("PCELL", ip, map2)
    e = Lattice(BeamLine("E", cell1; expand=false))
    p = Lattice(BeamLine("P", cell2; expand=false))
    model = Machine("COLLIDER"; lattices=(e, p), data=(note="runtime inert",))
    flat = StrongStrongTask((ip, map1), (ip, map2); policy=policy)
    nested = StrongStrongTask(model[:E], model[:P]; machine=model, policy=policy)
    contract = StrongStrongGaussianBackendConsistencyContract(n_particles=64, turns=2, nslices=3)
    a1, a2 = Octopus._strong_strong_contract_base_beams(contract, policy)
    b1, b2 = Octopus._strong_strong_contract_base_beams(contract, policy)
    before = map(a -> Array(a), coordinate_arrays(a1))
    execute!(flat, a1, a2; turns=2)
    execute!(nested, b1, b2; turns=2)
    return (a1=a1, a2=a2, b1=b1, b2=b2, before=before)
end

@testset "Machine composition: retained collision cells preserve strong-strong coordinates" begin
    result = _mdc_collision_case(CPUThreadsExecutionPolicy(threads=Threads.nthreads(:default)))
    @test coordinate_arrays(result.a1) == coordinate_arrays(result.b1)
    @test coordinate_arrays(result.a2) == coordinate_arrays(result.b2)
    @test coordinate_arrays(result.a1) != result.before
end

@testset "Machine composition: structural nesting preserves available CUDA consumers" begin
    if CUDA.functional()
        f = _mdc_fixture()
        flat = Lattice(BeamLine("RING", f.cell, f.cell))
        policy = CUDAExecutionPolicy()
        a = Octopus._contract_rep_for_backend(_mdc_rep(), CUDABackend)
        b = Octopus._contract_rep_for_backend(_mdc_rep(), CUDABackend)
        execute!(TrackingTask(flat; policy=policy), a; turns=3)
        execute!(TrackingTask(f.lattice; policy=policy), b; turns=3)
        @test map(Array, coordinate_arrays(a)) == map(Array, coordinate_arrays(b))
        result = _mdc_collision_case(policy)
        @test map(Array, coordinate_arrays(result.a1)) == map(Array, coordinate_arrays(result.b1))
        @test map(Array, coordinate_arrays(result.a2)) == map(Array, coordinate_arrays(result.b2))
    else
        @info "CUDA SKIP: machine-description tracking and strong-strong nesting parity require a visible CUDA device"
        @test_skip false
    end
end

@testset "BeamLine tags reach selected placements through composition and expansion" begin
    schema = machine_description_option_schema(:line)
    @test schema.tags.default === () && schema.tags.consumer === :beam_line_construction
    d = DriftSpec(L=0.1, name="D")
    cell = BeamLine("CELL", d; tags=(:inner,))
    @test isempty(entry_tags(only(line_entries(BeamLine("P", d)))))
    for line in (BeamLine("R", cell, d; tags=["outer"]), Lattice("R", cell, d; tags=(:outer,)).line)
        @test find_entries(line, :outer) == [1, 2] && find_entries(line, :inner) == [1]
        @test entry_tags(line_entries(line)[1]) == Set((:inner,:outer))
        @test entry_tags(line_entries(line)[2]) == Set((:outer,))
        @test !hasparam(line, :tags)
    end
    @test isempty(find_entries(BeamLine("R", nothing; tags=(:unused,)), :unused))
    @test_throws "tags" Lattice(cell; tags=())
    @test_throws "tags" BeamLine(; entries=line_entries(cell), tags=())
    for invalid in (nothing, :arc, "arc", (1,), (nothing,))
        @test_throws "tags" BeamLine("R", d; tags=invalid)
        @test_throws "tags" Lattice("R", d; tags=invalid)
    end
end

@testset "Machine composition: differences and option effectiveness observe real output" begin
    f = _mdc_fixture(data=(a=nothing,))
    changed = with_overrides(f.machine, :RING, "RING/FODO[2]/QF" => (kn=(0.0, 1.25),))
    changed.data[:a] = "value"
    changes = machine_diff(f.machine, changed)
    @test !isempty(changes)
    @test any(c -> occursin("overrides", c.path), changes)
    @test any(c -> startswith(c.path, "data.a"), changes)
    @test isempty(machine_diff(f.machine, parse_machine(machine_toml(f.machine))))
    result = Octopus._machine_description_effectiveness()
    @test result.passed
    @test result.metrics[:checked] == sum(length(machine_description_option_schema(s)) for s in Octopus._MACHINE_DESCRIPTION_SURFACES)
    @test isempty(Octopus._machine_description_metadata_errors())
end

@testset "Machine composition: file differences fold aliases without installing knobs and errors retain sources" begin
    model = _mdc_fixture().machine
    mktempdir() do dir
        canonical, authoring = joinpath(dir, "canonical.toml"), joinpath(dir, "authoring.toml")
        write_machine(canonical, model)
        doc = TOML.parsefile(canonical)
        qf = doc["lattices"]["RING"]["elements"]["QF"]
        qf["k1"] = pop!(qf, "kn")[2]
        write(authoring, sprint(io -> TOML.print(io, doc; sorted=true)))
        @test read_machine(canonical) == read_machine(authoring)
        @test isempty(machine_diff(canonical, authoring))
        @test isempty(machine_diff(authoring, model))
        # A file-only comparison must also work with knobs never installed in
        # this process. The saved expressions use the ordinary safe grammar.
        doc["knobs"] = Dict("mdc_saved_diff" => Dict("k1" => 1.0))
        qf["k1"] = Dict("expr" => "mdc_saved_diff.k1")
        write(authoring, sprint(io -> TOML.print(io, doc; sorted=true)))
        delete!(qf, "k1")
        qf["kn"] = Any[0.0, Dict("expr" => "mdc_saved_diff.k1")]
        write(canonical, sprint(io -> TOML.print(io, doc; sorted=true)))
        epoch = knob_epoch()
        @test isempty(machine_diff(canonical, authoring))
        @test knob_epoch() == epoch
        @test isempty(list_knobs("mdc_saved_diff"))

        # A structured expression goes through the same offline fold.
        # Keep the operator whitelist even with no live registry.
        tree = Dict("op"=>"+", "args"=>["mdc_saved_diff.k1","TURN"])
        qf["kn"] = Any[0.0, Dict("expr"=>tree)]
        write(canonical, sprint(io -> TOML.print(io, doc; sorted=true)))
        qf["k1"] = pop!(qf,"kn")[2]
        write(authoring, sprint(io -> TOML.print(io, doc; sorted=true)))
        @test isempty(machine_diff(canonical,authoring))
        tree["op"] = "unsupported"
        write(authoring, sprint(io -> TOML.print(io, doc; sorted=true)))
        @test_throws ArgumentError machine_diff(canonical,authoring)
        @test isempty(list_knobs("mdc_saved_diff")) && knob_epoch() == epoch

        typed = """
        format = 1
        [machine]
        name = "R"
        knob_roots = []
        lattices = ["R"]
        [lattices.R]
        eltype = "Float32"
        knob_roots = []
        line = "R"
        [lattices.R.elements.B]
        kind = "sbend"
        name = "B"
        numeric_type = "Float32"
        L = $(Float64(Float32(0.1)))
        angle = 0.01
        [lattices.R.lines.R]
        members = [{ref = "B", path = "R/B"}]
        """
        write(authoring, typed)
        typed_model = read_machine(authoring)
        write_machine(canonical, typed_model)
        @test isempty(machine_diff(authoring, canonical))
        @test isempty(machine_diff(authoring, typed_model))

        a = DriftSpec(; name="A.OK", L=1.0)
        b = DriftSpec(; name="Z.BAD", L=2.0)
        source = TOML.parse(machine_toml(Machine(Lattice(BeamLine("R", a, b)))))
        definitions = pop!(source["lattices"]["R"], "elements")
        definitions["Z.BAD"]["L"] = "bad length"
        source["format"] = 2
        source["include"] = ["a.toml", "b.toml"]
        entry, file_a, file_b = joinpath(dir, "entry.toml"), joinpath(dir, "a.toml"), joinpath(dir, "b.toml")
        write(entry, sprint(io -> TOML.print(io, source)))
        for (file, id) in ((file_a, "A.OK"), (file_b, "Z.BAD"))
            fragment = Dict("lattices" => Dict("R" => Dict("elements" => Dict(id => definitions[id]))))
            write(file, sprint(io -> TOML.print(io, fragment)))
        end
        message = try
            read_machine(entry)
            "ACCEPTED"
        catch err
            sprint(showerror, err)
        end
        @test occursin("Source: " * realpath(file_b), message)
        write(file_b, "[unterminated\n")
        syntax_error = try
            read_machine(entry)
            "ACCEPTED"
        catch err
            sprint(showerror, err)
        end
        @test occursin("not valid TOML", syntax_error) && occursin("b.toml", syntax_error)
    end
end

@testset "Machine composition: complete-file data definitions compare their saved representation" begin
    a = Lattice(BeamLine("A", DriftSpec(; name="D", L=1.0)))
    b = Lattice(BeamLine("B", DriftSpec(; name="D", L=2.0)))
    point = setprecision(BigFloat, 256) do
        LinearOptics{BigFloat}(; beta=(BigFloat("1.2345678901234567890123456789"), 2, 3))
    end
    @testset "Identical saved records merge" begin
        mktempdir() do dir
            first_file, second_file = joinpath(dir, "first.toml"), joinpath(dir, "second.toml")
            write_machine(first_file, Machine(a; data=(ip=point,)))
            write_machine(second_file, Machine(b; data=(ip=point,)))
            restored = read_machine(first_file, second_file; name="AB")
            @test restored == Machine("AB"; lattices=(a, b), data=(ip=point,))
            @test precision(restored.data[:ip].twiss.beta[1]) == 256
        end
    end
    @testset "Different saved scalar types conflict" begin
        mktempdir() do dir
            first_file, second_file = joinpath(dir, "first.toml"), joinpath(dir, "second.toml")
            write_machine(first_file, Machine(a; data=(value=1.0f0,)))
            write_machine(second_file, Machine(b; data=(value=1.0,)))
            error = try
                read_machine(first_file, second_file; name="AB")
                nothing
            catch err
                err
            end
            @test error isa ArgumentError
            message = error === nothing ? "ACCEPTED" : sprint(showerror, error)
            @test occursin(first_file, message) && occursin(second_file, message)
        end
    end
end


@testset "Machine composition: saved BigFloat values survive ambient arithmetic contexts" begin
    lattice = Lattice(BeamLine("R", DriftSpec(; L=1.0)))
    point, values = setprecision(BigFloat, 256) do
        delta = ldexp(one(BigFloat), -200)
        point = LinearOptics{BigFloat}(; beta=(1, 2, 3), R=(1, 0, 0, -one(BigFloat) + delta))
        point, [BigFloat(pi), exp(one(BigFloat)), BigFloat("1.1"), one(BigFloat) / 3]
    end
    @testset "Coupled record validation uses saved precision" begin
        text = machine_toml(Machine(lattice; data=(point=point,)))
        loaded = setprecision(BigFloat, 128) do
            result = parse_machine(text)
            @test precision(BigFloat) == 128
            result
        end
        @test isequal(loaded.data[:point].twiss.R, point.twiss.R)
    end
    @testset "Saved scalar parsing uses nearest rounding" begin
        text = machine_toml(Machine(lattice; data=(values=values,)))
        loaded = setrounding(BigFloat, RoundDown) do
            result = parse_machine(text)
            @test rounding(BigFloat) == RoundDown
            result
        end
        @test isequal(loaded.data[:values], values)
    end
end

@testset "Machine composition: concurrent saved optics keep task-local arithmetic settings" begin
    point = setprecision(BigFloat, 256) do
        LinearOptics{BigFloat}(; beta=(1, 2, 3), R=(1, 0, 0, -one(BigFloat) + ldexp(one(BigFloat), -200)))
    end
    text = machine_toml(_mdc_fixture(data=(point=point,)).machine)
    ready, start = Channel{Nothing}(4), Base.Event()
    tasks = map((64, 80, 96, 128)) do p
        Threads.@spawn setprecision(BigFloat, p) do
            setrounding(BigFloat, RoundDown) do
                put!(ready, nothing)
                wait(start)
                restored = parse_machine(text).data[:point]
                (expected=p, actual=precision(BigFloat), mode=rounding(BigFloat),
                 same=isequal(restored.twiss.R, point.twiss.R))
            end
        end
    end
    for _ in 1:4
        take!(ready)
    end
    notify(start)
    results = fetch.(tasks)
    @test all(r -> r.actual == r.expected && r.mode == RoundDown, results)
    @test all(r -> r.same, results)
end

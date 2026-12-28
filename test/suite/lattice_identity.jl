# API migration stage 2 (docs/design/api_reference_and_task_interfaces.md,
# "Normalize composition and lattice construction" and the coordinator rulings
# at stage 2): a `nothing` in any composition input is a hole the surviving
# sequence never sees, and a `Lattice` takes its name from its top line, built
# by one builder whose every input row and refusal is exercised here. Plan and
# red runs: result/api_migration_2026_12_01/stage2_plan.md and stage2/.

_li_paths(line) = String[entry_path(e) for e in line_entries(line)]

_li_msg(f) = try
    f()
    "ACCEPTED"
catch err
    sprint(showerror, err)
end

# Coordinates with some particles outside the 2 mm aperture of the fixture.
function _li_rep(n=24)
    x = [(i % 6 == 0 ? 4.0e-3 : 1.0e-4) * (1 + 0.01i) for i in 1:n]
    coords = (x, [2.0e-5 * cos(i) for i in 1:n], [3.0e-5 * sin(2i) for i in 1:n],
              [1.0e-5 * cos(3i) for i in 1:n], [1.0e-3 * sin(i) for i in 1:n],
              [1.0e-4 * cos(5i) for i in 1:n])
    return Phase6DRep(map(copy, coords)...)
end

# One composition authored in every hole-bearing spelling (`spelling`) or
# without holes (`:clean`): element tuples for a task, or a top line (`:line`,
# `:line_clean`). Fresh hooks every call, so two runs never share observer state.
function _li_track_input(spelling::Symbol)
    QF = QuadrupoleSpec(; name="QF", L=0.2, k1=1.2)
    QD = QuadrupoleSpec(; name="QD", L=0.2, k1=-1.1)
    D = DriftSpec(; name="D", L=0.5)
    AP = ApertureSpec(; x_limit=2.0e-3, y_limit=1.0, name="LI_AP")
    OBS = ScheduledObserver(MomentObserver(; name="li_m", orders=1:2))
    CELL = BeamLine("CELL", QF, D, QD, D)
    if spelling === :clean
        return (QF, D, CELL, AP, OBS, QD, D)
    elseif spelling === :tuple
        return (nothing, QF, (D, nothing), CELL, [AP, nothing], nothing, OBS, (nothing,), QD, D, nothing)
    elseif spelling === :vector
        return Any[QF, nothing, D, CELL, AP, OBS, Any[nothing], QD, D]
    elseif spelling === :nested
        return ((QF, (nothing, (D,))), Any[(CELL, nothing), Any[nothing, AP]], (OBS, nothing, (QD, D)))
    elseif spelling === :line
        return BeamLine("LI_R", nothing, QF, D, (nothing, CELL), AP, Any[OBS, nothing], QD, nothing, D)
    elseif spelling === :line_clean
        return BeamLine("LI_R", QF, D, CELL, AP, OBS, QD, D)
    end
    error("unknown spelling $(spelling)")
end

# One task run: the RNG reset, an in-memory artifact, losses allowed; returns
# the host coordinates, the loss accounting, the moment rows and the runtime types.
function _li_track_run(spelling::Symbol, policy)
    set_global_rng!(seed=0x5eed, method=:philox)
    art = RunArtifact(; storage=:memory)
    task = TrackingTask(_li_track_input(spelling); policy=policy, artifact=art)
    rep = _li_rep()
    policy isa CUDAExecutionPolicy && (rep = Octopus._contract_rep_for_backend(rep, CUDABackend))
    allow_lost_particles(; enabled=true) do
        execute!(task, rep; turns=3)
    end
    out = TaskOutput(art)
    losses = read(out, :losses)
    moments = read(out, :moments; name="li_m")
    return (coords=map(Array, coordinate_arrays(rep)), counts=losses.aperture_counts,
            dead=losses.summary.dead, moments=(; (k => v for (k, v) in pairs(moments) if v isa AbstractVector)...),
            runtime=map(typeof, Octopus._runtime_entries(task, rep)))
end

# The line fixture of the holes tests: a state-free cell placed twice (dissolved
# twice), a bend, an own-state girder, a state-free sub-line holding a cell
# retained twice (`expand=false`; the sub-line itself dissolves), a re-placed
# `LineEntry` carrying tags and an override, and a marker, all under a tagged
# parent. `holed=true` puts holes at the top level, in tuples, vectors, a tuple
# in a vector, and inside the girder's, the sub-line's and the cell's own children.
function _li_line_fixture(holed::Bool)
    QF = QuadrupoleSpec(; name="QF", L=0.2, k1=1.2)
    QD = QuadrupoleSpec(; name="QD", L=0.2, k1=-1.1)
    D = DriftSpec(; name="D", L=0.5)
    B = SBendSpec(; name="B", L=1.0, angle=0.1)
    MK = MarkerSpec(; name="MK")
    src = BeamLine("SRC", QF; tags=(:src,))
    entry = src[1]
    entry.x_offset = 2.0e-5
    if !holed
        CELL = BeamLine("CELL", QF, D, QD, D)
        GIRDER = BeamLine("GIRDER", QF, D; x_offset=1.0e-5)
        RCELL = BeamLine("RCELL", QD, D)
        SUB = BeamLine("SUB", RCELL, RCELL; expand=false)
        return BeamLine("LI_TOP", CELL, B, GIRDER, CELL, SUB, entry, MK; tags=(:arc,))
    end
    CELL = BeamLine("CELL", QF, nothing, D, QD, D)
    GIRDER = BeamLine("GIRDER", QF, nothing, D; x_offset=1.0e-5)
    RCELL = BeamLine("RCELL", nothing, QD, (D, nothing))
    SUB = BeamLine("SUB", RCELL, nothing, RCELL; expand=false)
    return BeamLine("LI_TOP", nothing, CELL, (nothing, B), Any[GIRDER, nothing], CELL,
                    (nothing, Any[nothing, (SUB, nothing)]), entry, (nothing,), MK, nothing; tags=(:arc,))
end

@testset "Composition holes: a line authored with holes equals the line authored without them, at every depth" begin
    holed, clean = _li_line_fixture(true), _li_line_fixture(false)
    @test _li_paths(holed) == _li_paths(clean)
    @test _li_paths(clean) == ["LI_TOP/CELL/QF", "LI_TOP/CELL/D", "LI_TOP/CELL/QD", "LI_TOP/CELL/D[2]",
                               "LI_TOP/B", "LI_TOP/GIRDER", "LI_TOP/CELL[2]/QF", "LI_TOP/CELL[2]/D",
                               "LI_TOP/CELL[2]/QD", "LI_TOP/CELL[2]/D[2]", "LI_TOP/SUB/RCELL",
                               "LI_TOP/SUB/RCELL[2]", "LI_TOP/QF", "LI_TOP/MK"]
    @test Octopus._lattice_structurally_equal(holed, clean)
    @test [entry_tags(e) for e in line_entries(holed)] == [entry_tags(e) for e in line_entries(clean)]
    @test [r.path for r in placement_table(holed; leaves=false)] == [r.path for r in placement_table(clean; leaves=false)]
    @test [r.path for r in placement_table(holed)] == [r.path for r in placement_table(clean)]
    # `find_entries` answers placement indices: the same indices, the same placements.
    picked = find_entries(clean, sel"LI_TOP/CELL[2]/QF")
    @test length(picked) == 1 && find_entries(holed, sel"LI_TOP/CELL[2]/QF") == picked
    @test find_entries(holed, :src) == find_entries(clean, :src) && _li_paths(clean)[only(find_entries(clean, :src))] == "LI_TOP/QF"
    @test survey(holed) == survey(clean)
    @test s_positions(holed) == s_positions(clean)
    @test Octopus.total_length(holed) == Octopus.total_length(clean)
    # A raw tuple reaches `survey` without a constructor: a hole there was already
    # geometry-free (floor_plan.jl, the non-spec arm); pinned so it stays so.
    q, d = QuadrupoleSpec(; name="Q", L=0.2, k1=1.0), DriftSpec(; name="D", L=0.5)
    @test survey((q, nothing, (d, nothing))) == survey((q, (d,)))
end

@testset "Composition holes: assemblies, retained lines, tags, overrides and expansion survive omission" begin
    for line in (_li_line_fixture(true), _li_line_fixture(false))
        es = line_entries(line)
        @test length(es) == 14
        girder, placed = es[6], es[13]
        @test girder.spec isa ElementSpec{:line} && Octopus._line_has_own_state(girder.spec)
        @test _li_paths(girder.spec) == ["GIRDER/QF", "GIRDER/D"]
        for retained in (es[11], es[12])
            @test retained.spec isa ElementSpec{:line} && !Octopus._line_has_own_state(retained.spec)
            @test _li_paths(retained.spec) == ["RCELL/QD", "RCELL/D"]
        end
        @test es[11].spec === es[12].spec
        @test placed.overrides == Dict{Symbol,Any}(:x_offset => 2.0e-5)
        @test entry_tags(placed) == Set([:src, :arc])
        @test all(e -> :arc in entry_tags(e), es)
    end
end

@testset "Composition holes: TrackingTask runs every holed spelling as the hole-free one, on CPU and CUDA" begin
    policies = Any[CPUThreadsExecutionPolicy(threads=Threads.nthreads(:default))]
    if CUDA_TESTS_ACTIVE
        push!(policies, CUDAExecutionPolicy())
    else
        @info "CUDA SKIP: the holes-versus-omitted TrackingTask arm needs a visible CUDA device"
        @test_skip false
    end
    for policy in policies
        # CUDA reductions may order their additions differently between runs (the
        # stage-0 instrument records such differences), so moment rows compare to
        # 1e-12 relative there; coordinates, loss counts and runtime types compare
        # exactly on both backends (`isequal`: a lost particle's coordinates are
        # NaN, which `==` never equates), moment rows exactly on the CPU.
        same(a, b) = policy isa CUDAExecutionPolicy ?
            keys(a) == keys(b) && all(k -> isapprox(a[k], b[k]; rtol=1e-12, atol=0), keys(a)) : a == b
        clean = _li_track_run(:clean, policy)
        @test clean.dead > 0 && sum(clean.counts) == clean.dead
        @test !isequal(clean.coords, map(Array, coordinate_arrays(_li_rep())))
        for spelling in (:tuple, :vector, :nested)
            r = _li_track_run(spelling, policy)
            @test isequal(r.coords, clean.coords)
            @test r.counts == clean.counts && r.dead == clean.dead
            @test same(r.moments, clean.moments)
            @test r.runtime == clean.runtime
        end
        holed_line, clean_line = _li_track_run(:line, policy), _li_track_run(:line_clean, policy)
        @test isequal(holed_line.coords, clean_line.coords)
        @test holed_line.counts == clean_line.counts && holed_line.dead == clean_line.dead
        @test same(holed_line.moments, clean_line.moments)
        @test holed_line.runtime == clean_line.runtime
    end
end

# The strong-strong twin of `_li_track_run`: two beams through a Gaussian
# collision, both lines spelled with or without holes, luminosity in memory.
function _li_ss_run(spelling::Symbol, policy)
    solver = GaussianPoissonSolver(; slicing=LongitudinalSlicing(method=:normal_quantile, nslices=3))
    ip = StrongStrongCollision(:li_ip; poisson_solver=solver)
    map1 = Linear6DSpec(; beta1=(0.55, 0.056, 12.7), beta2=(0.55, 0.056, 12.7), dmu=2pi .* (0.08, 0.14, -0.069))
    map2 = Linear6DSpec(; beta1=(0.8, 0.072, 90.9), beta2=(0.8, 0.072, 90.9), dmu=2pi .* (0.228, 0.210, -0.01))
    l1, l2 = spelling === :clean ? ((ip, map1), (ip, map2)) :
             spelling === :tuple ? ((nothing, ip, (map1, nothing)), Any[nothing, ip, (nothing,), map2]) :
             spelling === :line_clean ? (BeamLine("LI_E", ip, map1), BeamLine("LI_P", ip, map2)) :
             (BeamLine("LI_E", nothing, ip, (map1, nothing)), BeamLine("LI_P", ip, Any[nothing], map2))
    art = RunArtifact(; storage=:memory)
    task = StrongStrongTask(l1, l2; policy=policy, artifact=art)
    contract = StrongStrongGaussianBackendConsistencyContract(n_particles=64, turns=2, nslices=3)
    b1, b2 = Octopus._strong_strong_contract_base_beams(contract, policy)
    execute!(task, b1, b2; turns=2)
    lum = read(TaskOutput(art), :luminosity; name="li_ip")
    return (c1=map(Array, coordinate_arrays(b1)), c2=map(Array, coordinate_arrays(b2)),
            turn=lum.turn, value=lum.value)
end

@testset "Composition holes: StrongStrongTask runs holed lines as the hole-free pair, on CPU and CUDA" begin
    policies = Any[CPUThreadsExecutionPolicy(threads=Threads.nthreads(:default))]
    if CUDA_TESTS_ACTIVE
        push!(policies, CUDAExecutionPolicy())
    else
        @info "CUDA SKIP: the holes-versus-omitted StrongStrongTask arm needs a visible CUDA device"
        @test_skip false
    end
    for policy in policies
        for (holed, plain) in ((:tuple, :clean), (:line, :line_clean))
            a, b = _li_ss_run(holed, policy), _li_ss_run(plain, policy)
            @test isequal(a.c1, b.c1) && isequal(a.c2, b.c2)
            @test a.turn == b.turn == [0, 1]
            # Luminosity is a reduction: exact on the CPU, 1e-12 relative on CUDA (see above).
            @test policy isa CUDAExecutionPolicy ? isapprox(a.value, b.value; rtol=1e-12, atol=0) : a.value == b.value
            @test all(>(0), b.value)
        end
    end
end

@testset "Composition holes: an all-hole sequence is the empty one under the existing rules" begin
    empty = BeamLine("LI_EMPTY")
    for line in (BeamLine("LI_EMPTY", nothing), BeamLine("LI_EMPTY", (nothing, Any[nothing])),
                 BeamLine("LI_EMPTY", nothing; expand=false))
        @test isempty(line_entries(line)) && Octopus._lattice_structurally_equal(line, empty)
    end
    @elements begin
        LI_HOLLOW = line(nothing, (nothing,))
    end
    @test isempty(line_entries(LI_HOLLOW)) && line_name(LI_HOLLOW) == "LI_HOLLOW"
    policy = CPUThreadsExecutionPolicy(threads=1)
    reference = coordinate_arrays(execute!(TrackingTask((); policy=policy), _li_rep(); turns=2))
    for input in ((nothing,), Any[nothing, (nothing,)], (Any[], nothing))
        task = TrackingTask(input; policy=policy)
        @test isempty(Octopus._runtime_line_entries(task.elements))
        @test coordinate_arrays(execute!(task, _li_rep(); turns=2)) == reference
    end
    ss = StrongStrongTask((nothing,), Any[nothing]; policy=policy)
    @test ss.line1 === () && ss.line2 === ()
    @test typeof(ss) === typeof(StrongStrongTask((), (); policy=policy))
end

@testset "Composition holes: other invalid children are not omitted, and a lattice or a machine is refused as a child" begin
    q = QuadrupoleSpec(; name="QF", L=0.2, k1=1.0)
    @test _li_paths(BeamLine("LI_INV", q, 1.0)) == ["LI_INV/QF", "LI_INV/FLOAT64"]
    @test _li_paths(BeamLine("LI_INV", q, missing)) == ["LI_INV/QF", "LI_INV/MISSING"]
    @test _li_paths(BeamLine("LI_INV", q, "x")) == ["LI_INV/QF", "LI_INV/STRING"]
    @test occursin("in-line hook (Float64 at LI_INV/FLOAT64)", _li_msg(() -> compile_runtime(BeamLine("LI_INV", q, 1.0))))
    task = TrackingTask((q, missing); policy=CPUThreadsExecutionPolicy(threads=1))
    @test length(task.elements) == 2
    # Composition keeps invalid children visible for runtime admission.
    # Inspect the type first. Rendering a missing callee can recurse on 1.12.4.
    @test_throws ArgumentError execute!(task, _li_rep(); turns=1)
    calls = Ref(0)
    action = BeamSwapAction(() -> (calls[] += 1; _li_rep()))
    @test_throws ArgumentError execute!(TrackingTask((action, 3)), _li_rep())
    @test calls[] == 0
    # Coordinator ruling 2 (stage 2): a Lattice or a Machine given as a child is
    # refused by name where children are admitted, with `.line` as the remedy.
    # Two names, so this lattice builds on the tree before stage 2 as well.
    lat = Lattice("LI_LAT"; line=BeamLine("LI_INNER", q))
    for child in (lat, Machine(lat), (q, lat), Any[q, (lat,)])
        m = _li_msg(() -> BeamLine("LI_HOST", q, child))
        @test occursin("LI_LAT", m) && occursin(".line", m)
        m = _li_msg(() -> TrackingTask((q, child)))
        @test occursin("LI_LAT", m) && occursin(".line", m)
    end
    @test occursin(".line", _li_msg(() -> TrackingTask(Any[q, lat])))
    @test occursin(".line", _li_msg(() -> StrongStrongTask((lat,), ())))
    # The machine's second remedy names the explicit selection since API migration stage 7 removed the
    # `TrackingTask(machine)` route it used to name (the stage-7 review's lead U1-2).
    m = _li_msg(() -> BeamLine("LI_HOST", q, Machine(lat)))
    @test occursin("TrackingTask(machine[:NAME]; machine = machine)", m) && !occursin("where a task takes one", m)
    # D2: a hole among ready-made placements is omitted; their paths stay as given.
    src = BeamLine("LI_SRC", q, DriftSpec(; name="D", L=0.5))
    @test _li_paths(BeamLine(; name="LI_KW", entries=Any[src[1], nothing, src[2]])) == ["LI_SRC/QF", "LI_SRC/D"]
    # D1: a bare `nothing` is not a sequence; `()` is the empty task.
    for f in (() -> TrackingTask(nothing), () -> StrongStrongTask(nothing, ()), () -> StrongStrongTask((), nothing))
        m = _li_msg(f)
        @test occursin("no elements", m) && occursin("()", m)
    end
end

@testset "Lattice identity: every input row of the constructor table builds the top line it names" begin
    q, d = QuadrupoleSpec(; name="Q", L=0.2, k1=1.0), DriftSpec(; name="D", L=0.5)
    ring = BeamLine("LI_RING", q, d)
    ring_entries = line_entries(ring)
    # Rows A1, A2: adoption keeps the line itself, its name and its paths. (A
    # lattice reference was one of the options until API migration stage 4C: a
    # reference is the beam's, and a design reference is saved data.)
    a1 = Lattice(ring; knob_root=:li_root, eltype=Float64)
    a2 = Lattice(; line=ring, knob_root=:li_root)
    for l in (a1, a2)
        @test l.line === ring && l.name == "LI_RING" && Octopus.name(l) == "LI_RING"
        @test l.knob_roots == (:li_root,) && eltype(l) === Float64
    end
    @test a1 == a2 && hash(a1) == hash(a2)
    @test propertynames(a1) == (:name, :line, :knob_roots, :eltype, :beam) && !(:name in fieldnames(Lattice)) &&
          !(:reference in fieldnames(Lattice))     # no reference since API migration stage 4C (the beam's); the live
                                                   # `beam` attachment since stage 5 (ruling 28)
    @test startswith(sprint(show, a1), "Lattice(\"LI_RING\": 2 placements")
    # Rows C1-C10: an explicit name composes a new top line, never touching an input.
    rows = Dict{String,Any}(
        "C1" => Lattice("R", q, d; tags=(:li_t,)),
        "C2t" => Lattice("R", (q, d)), "C2v" => Lattice("R", [q, d]),
        "C3" => Lattice("R", q),
        "C4" => Lattice("R", ring), "C4r" => Lattice("R", ring; expand=false),
        "C5" => Lattice("R", ring, BeamLine("LI_RING2", d)),
        "C6a" => Lattice("R"), "C6b" => Lattice("R", ()), "C6c" => Lattice("R", nothing),
        "C7" => Lattice(q, d; name="R"), "C7c" => Lattice((q, d); name="R"), "C7l" => Lattice(ring; name="R"),
        "C8" => Lattice(; name="R", line=(q, d)), "C8l" => Lattice(; name="R", line=ring),
        "C9" => Lattice("R"; line=(q, d)), "C9l" => Lattice("R"; line=ring), "C9e" => Lattice("R"; line=q),
        "C9n" => Lattice("R"; line=nothing),
        "C10" => Lattice(; name="R"))
    paths = Dict(k => _li_paths(v.line) for (k, v) in rows)
    @test all(v -> v.name == "R" && line_name(v.line) == "R" && v.line !== ring, values(rows))
    @test paths["C1"] == paths["C2t"] == paths["C2v"] == paths["C7"] == paths["C7c"] == paths["C8"] == paths["C9"] == ["R/Q", "R/D"]
    @test paths["C3"] == paths["C9e"] == ["R/Q"]
    @test paths["C4"] == paths["C7l"] == paths["C8l"] == paths["C9l"] == ["R/LI_RING/Q", "R/LI_RING/D"]
    @test paths["C4r"] == ["R/LI_RING"] && line_entries(rows["C4r"].line)[1].spec === ring
    @test paths["C5"] == ["R/LI_RING/Q", "R/LI_RING/D", "R/LI_RING2/D"]
    @test all(k -> isempty(paths[k]), ("C6a", "C6b", "C6c", "C9n", "C10"))
    @test rows["C6a"] == rows["C6b"] == rows["C6c"] == rows["C9n"] == rows["C10"]
    @test rows["C2t"] == rows["C2v"] == rows["C7"] == rows["C7c"] == rows["C8"] == rows["C9"]
    @test rows["C4"] == rows["C7l"] == rows["C8l"] == rows["C9l"]
    @test rows["C1"] != rows["C2t"] && all(e -> :li_t in entry_tags(e), line_entries(rows["C1"].line))
    # An own-state line stays whole inside a composition, as BeamLine keeps it.
    @test _li_paths(Lattice("R", BeamLine("LI_G", q; x_offset=1.0e-5)).line) == ["R/LI_G"]
    @test line_entries(ring) === ring_entries && line_name(ring) == "LI_RING" && _li_paths(ring) == ["LI_RING/Q", "LI_RING/D"]
    f32 = Lattice("R32", DriftSpec{Float32}(L=0.5f0); eltype=Float32, knob_root=(:li_a, :li_b))
    @test eltype(f32) === Float32 && f32.knob_roots == (:li_a, :li_b)
end

# "" when `f()` throws an ArgumentError whose text holds every fragment, else
# the text and the missing fragments, so a failure prints what was said.
function _li_misses(f, fragments)
    m = _li_msg(f)
    missing_fragments = [fr for fr in fragments if !occursin(fr, m)]
    startswith(m, "ArgumentError: ") && isempty(missing_fragments) && return ""
    return string(m, "  [missing: ", join(missing_fragments, " | "), "]")
end

@testset "Lattice identity: every malformed construction is refused by name with its remedy" begin
    q, d = QuadrupoleSpec(; name="Q", L=0.2, k1=1.0), DriftSpec(; name="D", L=0.5)
    ring = BeamLine("LI_RING", q, d)
    lat = Lattice(ring)
    ref = ReferenceParticle(:proton; E0=1.0e10)
    cases = Any[
        # X1-X5: without an explicit name only a single BeamLine supplies identity.
        (() -> Lattice(), ("no name and no input", "Lattice(line)")),
        (() -> Lattice(; knob_root=:li_root), ("no name and no input",)),
        (() -> Lattice(q), ("only a single BeamLine", "bare ElementSpec{:quadrupole}", "Lattice(\"NAME\"")),
        (() -> Lattice(; line=q), ("only a single BeamLine", "bare ElementSpec{:quadrupole}")),
        (() -> Lattice((q, d)), ("only a single BeamLine", "Tuple of 2")),
        (() -> Lattice([q, d]), ("only a single BeamLine", "Vector of 2")),
        (() -> Lattice(; line=(q, d)), ("only a single BeamLine", "Tuple of 2")),
        (() -> Lattice(nothing), ("only a single BeamLine", "`nothing`", "Lattice(\"NAME\")")),
        (() -> Lattice(; line=nothing), ("only a single BeamLine", "`nothing`")),
        (() -> Lattice(ring, BeamLine("LI_B", d)), ("only a single BeamLine", "2 inputs")),
        # X6, X7: two names; children beside `line =`.
        (() -> Lattice("R"; name="R"), ("two explicit names",)),
        (() -> Lattice("R"; name="S"), ("two explicit names",)),
        (() -> Lattice("R", q; line=ring), ("together with `line",)),
        (() -> Lattice(q; line=ring), ("together with `line",)),
        # X8 (and coordinator ruling 2): another lattice, or a machine, is not an input.
        (() -> Lattice(lat), ("Lattice(\"LI_RING\")", "is not a child", ".line")),
        (() -> Lattice(; line=lat), ("is not a child", ".line")),
        (() -> Lattice("R", lat), ("is not a child", ".line")),
        (() -> Lattice("R", (q, lat)), ("is not a child", ".line")),
        (() -> Lattice("R"; line=lat), ("is not a child", ".line")),
        # ... the machine's second remedy names the explicit selection, not the removed `TrackingTask(machine)`
        # route (API migration stage 7, the review's lead U1-2).
        (() -> Lattice("R", Machine(lat)), ("Machine(\"LI_RING\")", "is not a child", ".line", "TrackingTask(machine[:NAME]; machine = machine)")),
        # X9, X10, D8: build options on adoption; unknown options; line parameters.
        (() -> Lattice(ring; expand=false), ("adoption", "`expand`", "Lattice(\"NAME\", line; expand")),
        (() -> Lattice(; line=ring, tags=(:a,)), ("adoption", "`tags`")),
        (() -> Lattice(ring; foo=1), ("unknown option `foo`", "a lattice takes knob_root, eltype,")),
        # API migration stage 4C (ruling 13): the former option, refused by name with both remedies on every spelling.
        (() -> Lattice(ring; reference=ref), ("`reference` is no longer a lattice option", "Beam(...; reference = ref)",
                                              "Machine(lattice; data = Dict(:design_references")),
        (() -> Lattice("R", q; reference=ref), ("Lattice(\"R\"): `reference` is no longer a lattice option",)),
        (() -> Lattice(; line=ring, reference=nothing), ("`reference` is no longer a lattice option",)),
        (() -> Lattice("R", q; foo=1), ("unknown option `foo`",)),
        (() -> Lattice("R", q; knob_roots=:x), ("unknown option `knob_roots`", "knob_root")),
        (() -> Lattice("R", q; x_offset=1.0e-3), ("`x_offset` is a parameter of the top line", "Lattice(BeamLine(")),
        (() -> Lattice(ring; numeric_type=Float32), ("`numeric_type` is a parameter of the top line",)),
        # X12 (D6): an empty name, given or adopted.
        (() -> Lattice(""), ("empty name",)),
        (() -> Lattice(; name=""), ("empty name",)),
        (() -> Lattice(BeamLine(; entries=line_entries(ring))), ("empty name",)),
        # X13 (D7): a Symbol name; a second positional string.
        (() -> Lattice(:R, q), ("is a String", "Lattice(\"R\"")),
        (() -> Lattice("R", "S"), ("one name",)),
        # Coordinator ruling 1: an explicit name equal to the single input line's own name.
        (() -> Lattice("LI_RING", ring), ("the line's own name", "Lattice(line)", "Lattice(BeamLine(\"LI_RING\", line))")),
        (() -> Lattice("LI_RING"; line=ring), ("the line's own name",)),
        (() -> Lattice(; name="LI_RING", line=ring), ("the line's own name",)),
        (() -> Lattice(ring; name="LI_RING"), ("the line's own name",)),
        # ... judged on the EFFECTIVE input: holes omitted and tuples and vectors
        # flattened as BeamLine places children, the one child left being the
        # same-named line (stage-2 review lead W5-1; RED on 9016ea1, the review's
        # P1: six of the first six spellings here composed R/R/... silently).
        (() -> Lattice("LI_RING", ring, nothing), ("the line's own name", "holes", "Lattice(line)")),
        (() -> Lattice("LI_RING", (ring,)), ("the line's own name", "Lattice(BeamLine(\"LI_RING\", line))")),
        (() -> Lattice("LI_RING", [ring]), ("the line's own name",)),
        (() -> Lattice("LI_RING"; line=(ring,)), ("the line's own name",)),
        (() -> Lattice((ring,); name="LI_RING"), ("the line's own name",)),
        (() -> Lattice("LI_RING", (nothing, ring)), ("the line's own name",)),
        (() -> Lattice("LI_RING", ring, ()), ("the line's own name",)),
        (() -> Lattice("LI_RING", [[ring], nothing]), ("the line's own name",)),
        # The two line parameters a composition computes from its children are
        # refused as such, not with a build-and-adopt remedy that BeamLine itself
        # refuses (stage-2 review lead W5-2; RED on 9016ea1, the review's P2).
        (() -> Lattice("R", q; L=1.0), ("`L` is computed from the children", "cannot be set")),
        (() -> Lattice("R", q; entries=()), ("`entries` is computed from the children", "cannot be set")),
        # `eltype` is judged before any line is built, so it precedes the identity
        # refusals (stage-2 review lead W5-3; RED on 9016ea1, the review's P8).
        (() -> Lattice("LI_RING", ring; eltype=String), ("Lattice(\"LI_RING\"): `eltype`", "String")),
        # X11: today's checks on both routes, with today's texts.
        (() -> Lattice(ring; eltype=String), ("`eltype`", "String", "Number")),
        (() -> Lattice("R", q; eltype=String), ("`eltype`", "Number")),
        (() -> Lattice("R", q; eltype=Number), ("abstract",)),
        (() -> Lattice(ring; knob_root=".a"), ("malformed",)),
        (() -> Lattice("R", q; knob_root="1abc"), ("\"1abc\" is not a knob name",)),
        (() -> Lattice("LI_F32", ElementSpec{:drift}(; L=0.5f0); eltype=Float32), ("LI_F32/DRIFT (drift) compiles in Float64",)),
        (() -> Lattice(BeamLine("LI_F32B", ElementSpec{:drift}(; L=0.5f0)); eltype=Float32), ("LI_F32B/DRIFT (drift) compiles in Float64",)),
    ]
    for (f, fragments) in cases
        @test _li_misses(f, fragments) == ""
    end
    # A deliberate same-name parent is spelled through BeamLine and composes.
    @test _li_paths(Lattice(BeamLine("LI_RING", ring)).line) == ["LI_RING/LI_RING/Q", "LI_RING/LI_RING/D"]
    # The effective-input rule refuses nothing else: another name over the one
    # line, and the same name over two children, compose as the table says.
    @test _li_paths(Lattice("LI_OTHER", (ring, nothing)).line) == ["LI_OTHER/LI_RING/Q", "LI_OTHER/LI_RING/D"]
    @test length(line_entries(Lattice("LI_RING", ring, q).line)) == 3
    # W5-2: the bad remedy is gone, and the build-and-adopt remedy that stays is
    # one BeamLine takes (while BeamLine itself refuses `L`).
    @test !occursin("children...; L =", _li_msg(() -> Lattice("R", q; L=1.0)))
    @test BeamLine("NAME", q; x_offset=1.0e-3) isa ElementSpec{:line}
    @test occursin("cannot be set", _li_msg(() -> BeamLine("NAME", q; L=1.0)))
end

function _li_big(n)
    cell = (QuadrupoleSpec(L=0.25, k1=0.8), DriftSpec(L=0.2), QuadrupoleSpec(L=0.25, k1=-0.8), DriftSpec(L=0.2))
    return ntuple(i -> cell[mod1(i, 4)], n)
end

# Bytes of the normalization and of the positional BeamLine admission, each
# measured after a warm call, as large_lattice_execution.jl measures its walks.
function _li_admission_bytes(t)
    Octopus._omit_nothing(t)
    BeamLine("LI_BIG", t...)
    return (omit=least_allocated(() -> Octopus._omit_nothing(t)), line=least_allocated(() -> BeamLine("LI_BIG", t...)))
end

@testset "Composition holes: normalization keeps admission linear and a hole-free input identical" begin
    small, big = _li_big(256), _li_big(512)
    @test Octopus._omit_nothing(small) === small && Octopus._omit_nothing(big) === big
    @test TrackingTask(big).elements === big
    @test Octopus._omit_nothing(Any[small...]) isa Vector && Octopus._omit_nothing((big..., nothing)) == big
    for (s, b) in ((small, big), ((small..., nothing), (big..., nothing)), ((nothing, small...), (nothing, big...)))
        bs, bb = _li_admission_bytes(s), _li_admission_bytes(b)
        @test bb.omit <= 2.5 * max(bs.omit, 1)
        @test bb.line <= 2.5 * max(bs.line, 1)
    end
end

@testset "Composition holes: the positional BeamLine refuses the name and entries keywords it overwrote, and the keyword form builds as before" begin
    # The positional form takes its name first and builds its entries from its
    # children; a `name` or `entries` keyword was overwritten without a word, and
    # `BeamLine("R"; entries = ...)`, which has no children, returned an EMPTY
    # line named R (found at the pair's correction batch beside the F3 funnel).
    # RED on 9016ea1: every refusal below was "ACCEPTED", the first one built
    # with zero placements (the control just below measures that drop).
    q, d = QuadrupoleSpec(; name="Q", L=0.2, k1=1.0), DriftSpec(; name="D", L=0.5)
    ready = line_entries(BeamLine("LI_SRC", q, d))
    dropped = try
        length(line_entries(BeamLine("LI_KW"; entries=ready)))
    catch
        nothing
    end
    @test dropped === nothing          # unfixed: 0, the caller's two placements dropped
    @test _li_misses(() -> BeamLine("LI_KW"; entries=ready),
                     ("`entries` is the keyword form's argument", "BeamLine(; name = \"LI_KW\", entries = ...)",
                      "positional children, BeamLine(\"LI_KW\", children...)", "not both")) == ""
    @test _li_misses(() -> BeamLine("LI_KW", q, d; entries=ready), ("`entries`", "not both")) == ""
    @test _li_misses(() -> BeamLine("LI_KW", q; name="LI_OTHER"),
                     ("given twice", "name = \"LI_OTHER\"", "give it once, as the first argument")) == ""
    @test _li_misses(() -> BeamLine("LI_KW", q; name="LI_KW"), ("given twice", "refused even when equal")) == ""
    # The keyword-only form takes ready-made placements as before, their paths kept.
    kw = BeamLine(; name="LI_KW", entries=ready)
    @test line_name(kw) == "LI_KW" && _li_paths(kw) == ["LI_SRC/Q", "LI_SRC/D"]
    # The positional form with any other keyword builds: a placement key of the
    # whole line, and an undeclared key stored as descriptive metadata.
    girder = BeamLine("LI_KW", q, d; x_offset=1.0e-5)
    @test _li_paths(girder) == ["LI_KW/Q", "LI_KW/D"] && Octopus.params(girder)[:x_offset] == 1.0e-5
    noted = BeamLine("LI_KW", q, d; li_kw_note="kept")
    @test _li_paths(noted) == ["LI_KW/Q", "LI_KW/D"] && Octopus.params(noted)[:li_kw_note] == "kept"
end

@testset "Lattice identity: the name follows a renamed top line and the machine revalidates its keys" begin
    q, d = QuadrupoleSpec(; name="Q", L=0.2, k1=1.0), DriftSpec(; name="D", L=0.5)
    l1, l2 = Lattice(BeamLine("LI_A", q)), Lattice(BeamLine("LI_B", d))
    m = Machine("LI_M"; lattices=(l1, l2))
    twin = Lattice(BeamLine("LI_A", q))
    @test l1 == twin && hash(l1) == hash(twin)
    l1.line.name = "LI_C"
    @test l1.name == "LI_C" && Octopus.name(l1) == "LI_C" && startswith(sprint(show, l1), "Lattice(\"LI_C\"")
    @test l1 != twin
    @test m[:LI_C] === l1 && m["LI_C"] === l1 && haskey(m, :LI_C) && !haskey(m, "LI_A")
    @test keys(m) == ("LI_C", "LI_B")
    @test occursin("no lattice named \"LI_A\"", _li_msg(() -> m[:LI_A]))
    l1.line.name = "LI_B"
    duplicate = ("Machine(\"LI_M\")", "both named \"LI_B\"", "rename")
    for f in (() -> m[:LI_B], () -> haskey(m, :LI_B), () -> keys(m), () -> machine_toml(m),
              () -> StrongStrongTask(m[:LI_B], m[:LI_B]; machine=m))
        @test _li_misses(f, duplicate) == ""
    end
    @test startswith(sprint(show, m), "Machine(\"LI_M\"")
    l1.line.name = ""
    @test _li_misses(() -> m[:LI_B], ("Machine(\"LI_M\")", "empty name")) == ""
    l1.line.name = "LI_A"
    @test m[:LI_A] === l1 && m[:LI_B] === l2
end

@testset "Lattice identity: a derived lattice renames a private top line, keeps the source root and leaves every source alone" begin
    q, d = QuadrupoleSpec(; name="Q", L=0.2, k1=1.0), DriftSpec(; name="D", L=0.5)
    source_line = BeamLine("LI_SRC", q, d, q)
    entries_before, params_before = line_entries(source_line), copy(getfield(source_line, :params))
    source = Lattice(source_line; knob_root=:li_src)
    variant = with_overrides(source, sel"LI_SRC/Q[2]" => (kn=(0.0, 1.5),); name="LI_VAR")
    @test variant.name == "LI_VAR" && line_name(variant.line) == "LI_VAR" && variant.line !== source_line
    @test _li_paths(variant.line) == _li_paths(source_line) == ["LI_SRC/Q", "LI_SRC/D", "LI_SRC/Q[2]"]
    @test variant.knob_roots == (:li_src,) && eltype(variant) === Float64
    @test line_entries(variant.line)[3].overrides == Dict{Symbol,Any}(:kn => (0.0, 1.5))
    @test line_entries(source_line) === entries_before && getfield(source_line, :params) == params_before
    @test all(e -> isempty(e.overrides), line_entries(source_line)) && source.name == "LI_SRC"
    # The source's selectors still select on the variant, whose name is kept.
    again = with_overrides(variant, sel"LI_SRC/Q[2]" => (kn=(0.0, 1.6),))
    @test again.name == "LI_VAR" && line_entries(again.line)[3].overrides[:kn] == (0.0, 1.6)
    @test with_overrides(source, sel"LI_SRC/Q[1]" => (kn=(0.0, 1.1),)).name == "LI_SRC"
    # Alias controls: one line object adopted by one lattice and composed into two
    # others; no call mutates it, and renaming one composition's top touches only that one.
    shared = BeamLine("LI_SHARED", q, d)
    shared_entries = line_entries(shared)
    la, lb, lc = Lattice(shared), Lattice("LI_P", shared), Lattice("LI_Q", shared; expand=false)
    @test la.line === shared && lb.line !== shared && lc.line !== shared
    @test line_entries(lc.line)[1].spec === shared
    lb.line.name = "LI_P2"
    @test lb.name == "LI_P2" && lc.name == "LI_Q" && la.name == "LI_SHARED" && line_name(shared) == "LI_SHARED"
    @test line_entries(shared) === shared_entries && _li_paths(shared) == ["LI_SHARED/Q", "LI_SHARED/D"]
    # The machine form keeps the variant's name, the machine's key.
    m = Machine("LI_MV"; lattices=(source, la))
    mv = with_overrides(m, :LI_SRC, sel"LI_SRC/Q[2]" => (kn=(0.0, 1.7),))
    @test keys(mv) == ("LI_SRC", "LI_SHARED") && mv[:LI_SRC].line !== source_line
end

@testset "Lattice identity: an admitted task keeps its rebuild rule, and a top-line rename is not structural" begin
    policy = CPUThreadsExecutionPolicy(threads=1)
    cell = BeamLine("LI_CELL", QuadrupoleSpec(; name="Q", L=0.4, k1=1.0))
    ring = BeamLine("LI_RING", cell, DriftSpec(; name="D", L=0.5); expand=false)
    art = RunArtifact(; storage=:memory)
    task = TrackingTask(Lattice(ring); policy=policy, artifact=art)
    reference = TrackingTask(Lattice(BeamLine("LI_TWIN", cell, DriftSpec(; name="D", L=0.5); expand=false)); policy=policy)
    a, b = _li_rep(8), _li_rep(8)
    # The in-memory artifact holds the latest execute!'s ledger row, so each
    # snapshot is read right after the execute! that wrote it.
    execute!(task, a; turns=1)
    execute!(reference, b; turns=1)
    @test occursin("[lattices.LI_RING]", read(TaskOutput(art), :machine))
    ring.name = "LI_RENAMED"
    execute!(task, a; turns=1)
    execute!(reference, b; turns=1)
    @test isequal(coordinate_arrays(a), coordinate_arrays(b))
    out = TaskOutput(art)
    text = read(out, :machine)
    @test occursin("[lattices.LI_RENAMED]", text) && occursin("name = \"LI_RING\"", text)   # the implicit machine keeps its admission-time name
    @test only(read_machine(out).lattices).name == "LI_RENAMED"
    @test _li_paths(only(read_machine(out).lattices).line) == ["LI_RING/LI_CELL", "LI_RING/D"]
    # A structural change after admission still asks for a rebuild.
    ring[1].x_offset = 1.0e-4
    @test occursin("rebuild the task", _li_msg(() -> execute!(task, _li_rep(8); turns=1)))
    # A rename that duplicates a key of a task's two-lattice machine: the snapshot
    # is refused at execute, which warns by name, and the row reads back refused.
    solver = GaussianPoissonSolver(; slicing=LongitudinalSlicing(method=:normal_quantile, nslices=3))
    ip = StrongStrongCollision(:li_dup_ip; poisson_solver=solver)
    map1 = Linear6DSpec(; beta1=(0.55, 0.056, 12.7), beta2=(0.55, 0.056, 12.7), dmu=2pi .* (0.08, 0.14, -0.069))
    map2 = Linear6DSpec(; beta1=(0.8, 0.072, 90.9), beta2=(0.8, 0.072, 90.9), dmu=2pi .* (0.228, 0.210, -0.01))
    le, lp = Lattice(BeamLine("LI_DE", ip, map1)), Lattice(BeamLine("LI_DP", ip, map2))
    dup_art = RunArtifact(; storage=:memory)
    pair = let mm = Machine("LI_DM"; lattices=(le, lp))
        StrongStrongTask(mm[:LI_DE], mm[:LI_DP]; machine=mm, policy=policy, artifact=dup_art)
    end
    contract = StrongStrongGaussianBackendConsistencyContract(n_particles=64, turns=2, nslices=3)
    b1, b2 = Octopus._strong_strong_contract_base_beams(contract, policy)
    lp.line.name = "LI_DE"
    @test_logs (:warn, r"could not be snapshotted") match_mode=:any execute!(pair, b1, b2; turns=1)
    @test occursin("recorded no machine snapshot", _li_msg(() -> read(TaskOutput(dup_art), :machine)))
end

@testset "Lattice identity: snapshots keep the top line's name, and a two-name snapshot is refused with both remedies" begin
    q, d = QuadrupoleSpec(; name="Q", L=0.2, k1=1.0), DriftSpec(; name="D", L=0.5)
    ring = BeamLine("LI_DBA", q, d)
    lattices = (Lattice(ring), Lattice("LI_C1", q, d; tags=(:t,)), Lattice("LI_C4", ring),
                Lattice("LI_C4R", ring; expand=false), Lattice("LI_C6"),
                Lattice(BeamLine("LI_NEST", BeamLine("LI_NEST", q; x_offset=1.0e-5))))
    for l in lattices
        back = only(parse_machine(machine_toml(Machine(l))).lattices)
        @test back == l && back.name == l.name && _li_paths(back.line) == _li_paths(l.line)
    end
    # Alias control: two compositions sharing one source line round-trip together.
    shared = Machine("LI_ALIAS"; lattices=(Lattice("LI_SA", ring), Lattice("LI_SB", ring; expand=false)))
    @test parse_machine(machine_toml(shared)) == shared
    mktempdir() do dir
        for split in (:none, :lattice, :section)
            path = joinpath(dir, "li_$(split).toml")
            write_machine(path, shared; split=split)
            @test read_machine(path) == shared
        end
    end
    # A snapshot written before stage 2 could key a lattice apart from its root
    # line; the reader refuses it in formats 1 and 2, renaming nothing, and
    # format 3 (API migration stage 4C, what the writer writes) by the same rule.
    text = machine_toml(Machine(Lattice(ring)))
    new3 = replace(text, "lattices.LI_DBA" => "lattices.T", "lattices = [\"LI_DBA\"]" => "lattices = [\"T\"]")
    old1 = replace(new3, "format = 3\n" => "format = 1\n")
    @test occursin("line = \"LI_DBA\"", old1) && occursin("[lattices.T.lines.LI_DBA]", old1) && startswith(old1, "format = 1\n")
    remedies = ("[lattices.T]", "top-level line", "LI_DBA", "name = \"T\"", "[lattices.T.lines.LI_DBA]",
                "[machine].lattices", "Nothing is renamed")
    @test _li_misses(() -> parse_machine(old1), remedies) == ""
    @test _li_misses(() -> parse_machine(new3), remedies) == ""
    old2 = replace(machine_toml(Machine(Lattice(ring); data=(li_note="saved",))),
                   "lattices.LI_DBA" => "lattices.T", "lattices = [\"LI_DBA\"]" => "lattices = [\"T\"]", "format = 3\n" => "format = 2\n")
    @test occursin("format = 2", old2)
    @test _li_misses(() -> parse_machine(old2), remedies) == ""
    # Remedy 1 keeps the lattice's name and the written paths; remedy 2 takes the line's name.
    kept = only(parse_machine(replace(old1, "[lattices.T.lines.LI_DBA]" => "[lattices.T.lines.LI_DBA]\nname = \"T\"")).lattices)
    @test kept.name == "T" && _li_paths(kept.line) == ["LI_DBA/Q", "LI_DBA/D"]
    @test only(parse_machine(text).lattices).name == "LI_DBA"
    # An include bundle written with the old key is refused by the same rule.
    mktempdir() do dir
        path = joinpath(dir, "li_old.toml")
        write_machine(path, Machine(Lattice(ring)); split=:lattice)
        for (root, _, files) in walkdir(dir), f in files
            endswith(f, ".toml") || continue
            p = joinpath(root, f)
            write(p, replace(read(p, String), "lattices.LI_DBA" => "lattices.T", "lattices = [\"LI_DBA\"]" => "lattices = [\"T\"]"))
        end
        @test _li_misses(() -> read_machine(path), ("[lattices.T]", "name = \"T\"")) == ""
    end
    # The suffixed-root branch (stage-2 review lead W6-1). No writer emits it:
    # the writer labels the top line first, so the root takes the plain id and a
    # nested line of its name the `#2` suffix, carrying its name (the control).
    nest = machine_toml(Machine(Lattice(BeamLine("LI_NEST", BeamLine("LI_NEST", q; x_offset=1.0e-5)))))
    nested_header = "[lattices.LI_NEST.lines.\"LI_NEST#2\"]"
    @test occursin("line = \"LI_NEST\"", nest) && occursin("[lattices.LI_NEST.lines.LI_NEST]", nest)
    @test occursin(nested_header, nest) && occursin("name = \"LI_NEST\"", split(split(nest, nested_header)[end], "\n[")[1])
    # A hand-written file can still give the root a suffixed id: without `name`
    # it is refused with the add-name remedy, its header quoted as TOML needs it
    # (an unquoted `#` starts a comment; RED on 9016ea1, the review's P3); with
    # `name = "R"` it loads under its key, the paths the line's.
    plain = machine_toml(Machine(Lattice(BeamLine("R", QuadrupoleSpec(; L=0.2, k1=1.0)))))
    @test occursin("line = \"R\"", plain) && occursin("[lattices.R.lines.R]", plain)
    hand = replace(plain, "line = \"R\"" => "line = \"R#2\"", "[lattices.R.lines.R]" => "[lattices.R.lines.\"R#2\"]")
    @test _li_misses(() -> parse_machine(hand), ("top-level line \"R#2\"", "name = \"R\"", "[lattices.R.lines.\"R#2\"]")) == ""
    named = replace(hand, "[lattices.R.lines.\"R#2\"]" => "[lattices.R.lines.\"R#2\"]\nname = \"R\"")
    back = only(parse_machine(named).lattices)
    @test back.name == "R" && _li_paths(back.line) == ["R/QUADRUPOLE"]
end

@testset "Lattice identity: the MAD-X translation emits and returns the adoption spelling" begin
    mktempdir() do dir
        path = joinpath(dir, "li_ring.madx")
        write(path, """
            BEAM, particle=proton, energy=275;
            q: quadrupole, l=0.4, k1=0.1;
            d: drift, l=1;
            li_ring: line=(q, d, q, d);
            USE, SEQUENCE=li_ring;
            """)
        t = translate_madx(path)
        @test t.lattice.name == "li_ring" && line_name(t.lattice.line) == "li_ring"
        @test occursin("lattice = Lattice(line; ", t.julia) && !occursin("Lattice(\"", t.julia)
        generated = Module(gensym(:LIMADX))
        restored = Base.include_string(generated, t.julia)
        @test restored isa Machine && isempty(machine_diff(t.machine, restored))
        @test Base.invokelatest(getfield, generated, :lattice) == t.lattice
    end
end

# ---------------------------------------------------------------------------
# The committed scripts as a whole: the `Example` core object and its
# catalogue, the lane-gated run of every example script against the current
# interface, and the sweeps that refuse retired spellings in the harnesses and
# committed scripts. A testset belongs here when its subject is the set of
# committed scripts rather than one feature. Peeled from `legacy.jl` on
# 2026-12-05 by `test/move_testsets.jl` for stage 1 of the parallel gate
# (owner decision 2 of docs/history/owner_decisions_2026_12_05.md). Selectable
# alone through `only=examples_validation`.
# ---------------------------------------------------------------------------

@testset "the Example core object answers with real scripts" begin
    # `Example` is one of AGENTS.md's seven Core Objects, and its entire runtime
    # realisation was three struct definitions that nothing ever instantiated --
    # so `summarize_registry().examples` answered "which examples should an
    # agent imitate?" with three empty type NAMES while the curated precedents
    # sat in `examples/`, unknown to the registry (2026-08-05_b audit, U12-16).
    cat = example_catalog()
    @test length(cat) >= 3
    @test all(e -> e isa Octopus.AbstractExample, cat)
    for e in cat
        # Resolves, or the catalogue has fallen behind the repository. This is
        # the tripwire: a renamed or deleted script fails here rather than
        # leaving a dangling entry in the snapshot.
        @test isfile(example_script_path(e))
        @test !isempty(e.summary)
        @test !isempty(e.objects)
        # The objects an example is FOR are mostly PARAMETRIC, which is why the
        # field had to widen from `Vector{DataType}`: a bare parametric name is
        # a UnionAll and does not convert.
        @test e.objects isa Vector{Type}
        # Every object the entry is a precedent FOR is named in its script
        # (2026-10-18 audit F-190/U27-7: `knob_control.jl` was listed for
        # `KnobRef`, which it names nowhere -- its knobs are declared through
        # `@knob` and `@knob_expr`). Word-boundary match on the type's name,
        # so `Beam` is not satisfied by `BeamLine`. The `objects` field is a
        # hand list; this is its tripwire against the scripts.
        script = read(example_script_path(e), String)
        for T in e.objects
            @test occursin(Regex("\\b" * string(nameof(T)) * "\\b"), script)
        end
    end
    # Every committed script under examples/ is catalogued, derived rather than
    # listed: a new example that nobody registers fails here.
    scripts = sort(filter(f -> endswith(f, ".jl"),
                          readdir(joinpath(pkgdir(Octopus), "examples"))))
    @test sort([basename(e.title) for e in cat]) == scripts
    # The legacy construction still works, so the widening is not a break.
    @test ReferenceExample("t", "s", DataType[Int]) isa ReferenceExample
end
if _lane_gate("Every example script runs against the current interface")
@testset "Every example script runs against the current interface" begin
    # Examples are the precedents agents and users imitate (AGENTS.md), and
    # none was executed by this suite -- which is how a refactor that renamed
    # an internal broke examples/knob_control.jl silently through six green
    # suite runs. Each script runs in a subprocess at its small config
    # defaults (the weak-strong pair at 2 turns / 10k macroparticles;
    # knob_control at 1 turn / 4 particles; strong-strong at 200/beam;
    # twiss_dispersion_dba_ring at its fixed DBA ring, two analyze runs;
    # crab_cavity_noise at 2 turns / 10k macroparticles -- the harnesses on
    # CPU threads, the clean examples on whatever their `:auto` device line
    # finds), so this also enforces "update examples when public APIs
    # change". Costs one package load per script; exit 0 is the assertion,
    # with the output tail surfaced on failure.
    #
    # WHICH scripts run is derived, not listed (AGENTS.md Invariants: derive
    # from one source and add a coverage tripwire). Until 2026-10-14 this
    # block hand-listed four examples and two harnesses, so a fifth example
    # -- catalogued, documented, with a harness of its own -- would have
    # shipped without this suite ever executing it. The clean examples come
    # from `example_catalog()`, the one source the registry answers with (an
    # entry's `title` is its repo-relative script path); the harnesses are
    # every `.jl` under test/examples/, a directory with no catalogue, so the
    # directory is the source. The tripwire holds the catalogue to examples/
    # in both directions and names the offender: a script nobody registered
    # fails here instead of going unrun.
    root = pkgdir(Octopus)
    catalogued = sort([basename(e.title) for e in example_catalog()])
    on_disk = sort(filter(f -> endswith(f, ".jl"), readdir(joinpath(root, "examples"))))
    uncatalogued = setdiff(on_disk, catalogued)
    dangling = setdiff(catalogued, on_disk)
    isempty(uncatalogued) || @info "TRIPWIRE: scripts under examples/ that example_catalog() (src/examples/Examples.jl) does not name -- register them, or this testset never runs them" uncatalogued
    isempty(dangling) || @info "TRIPWIRE: example_catalog() entries whose script is not under examples/" dangling
    @test uncatalogued == String[]
    @test dangling == String[]
    harnesses = sort(filter(f -> endswith(f, ".jl"), readdir(joinpath(root, "test", "examples"))))
    # Floors at the 2026-10-14 population, so an empty derivation (a moved
    # directory, a catalogue that stopped resolving) cannot pass vacuously.
    @test length(catalogued) >= 5
    @test length(harnesses) >= 3
    # Every script is a process of its own and they share nothing a run
    # writes -- the clean examples write distinct names under result/<seed>/,
    # each harness into a directory of its own (below) -- so they run side by
    # side, `_subprocess_slots()` at a time, the CUDA arm's rule (stage 1 of the
    # parallel gate, 2026-12-05): the testset waits for its slowest scripts, not
    # for the sum. A script that hangs is killed after 1800 s and fails. The
    # @test calls run in this task once every process has ended: a @test inside
    # an asyncmap task would report to the fallback testset, not to this one.
    launch((script, env)) = begin
        base = `$(Base.julia_cmd()) --startup-file=no --project=$(root) $(script)`
        cmd = isempty(env) ? base : addenv(base, env...)
        buf = IOBuffer()
        t0 = time()
        p = run(pipeline(cmd, stdout=buf, stderr=buf); wait=false)
        waited = wait_or_kill(p, 1800; label=relpath(script, root), out=buf)
        (; script, ok=waited.ok, exitcode=p.exitcode, dt=time() - t0, text=String(take!(buf)))
    end
    check_run(r) = begin
        # One line per script in the suite's log, so a gate's record names
        # the scripts that ran: a derived set is only as visible as its run.
        println(string("    ", relpath(r.script, root), ": exit ", r.exitcode, ", ", round(r.dt; digits=1), " s"))
        r.ok || @info "example script failed" script=r.script last(r.text, 2000)
        @test r.ok
        return r.text
    end
    # Artifacts. The clean examples take no environment by design and write
    # under result/<seed>/<case_name>.h5 beside the repository (each writer's
    # header, OUTPUTS; gitignored, but every Pkg.test left them behind,
    # 2026-08-05 audit, U18-3). Which files they create is derived from what
    # each run RECORDED: every writing script prints the one line
    # `artifact = <path>`, and a script that writes its machine's snapshot
    # beside the artifact (design D13; the strong-strong and the
    # machine-description examples) prints `machine snapshot = <path>` for
    # it, and exactly those files are removed, with a seed directory the runs
    # created once it is empty, and nothing else in result/ -- no fixed
    # names, which is how the cleanup stayed two files long while a third
    # writer landed. The tripwire for a file a run wrote without saying so is
    # the seed directories' listing: taken before the runs, it must be what
    # remains after the cleanup, and a leftover fails here by name (CI run
    # 502, 2026-11-28: the machine-description example's snapshot, declared
    # as `snapshot = `, was the leftover; the strong-strong example's was not
    # only because an earlier testset had already written it, so the listing
    # taken before the runs held it -- a check that passes by ordering). The
    # layout, <digits>/<file> directly under result/, is the scan's one
    # assumption, so every recorded path is held to it and a path outside it
    # is left alone and reported rather than removed.
    result_root = normpath(joinpath(root, "result"))
    seed_dirs(dir) = isdir(dir) ? filter(d -> all(isdigit, d) && isdir(joinpath(dir, d)), readdir(dir)) : String[]
    seed_files(dir) = Set(joinpath(d, f) for d in seed_dirs(dir) for f in readdir(joinpath(dir, d)))
    in_layout(path) = dirname(dirname(normpath(path))) == result_root &&
                      all(isdigit, basename(dirname(normpath(path))))
    dirs_before = Set(seed_dirs(result_root))
    files_before = seed_files(result_root)
    # The harnesses take OCTOPUS_RESULT_DIR (their documented switch, and the
    # MPI testset's answer to the same problem), so each runs into a
    # directory of its own, removed with the run, and never races or deletes
    # a developer's own harness run into test/result.
    harness_dirs = Dict(h => mktempdir() for h in harnesses)
    jobs = vcat([(joinpath(root, "examples", name), Pair{String,String}[]) for name in catalogued],
                [(joinpath(root, "test", "examples", h), ["OCTOPUS_RESULT_DIR" => harness_dirs[h]]) for h in harnesses])
    t_all = time()
    runs = asyncmap(launch, jobs; ntasks=_subprocess_slots())
    println(string("    ", length(jobs), " scripts, ", _subprocess_slots(), " at a time: ",
                   round(time() - t_all; digits=1), " s wall, their own times summing to ",
                   round(sum(r.dt for r in runs); digits=1), " s"))
    texts = map(check_run, runs)
    recorded = String[]
    for text in texts[1:length(catalogued)]
        append!(recorded, String(strip(m.captures[1]))
                for m in eachmatch(r"^(?:artifact|machine snapshot) = (.+)$"m, text))
    end
    # The three writers of 2026-10-14 (weak_strong, strong_strong,
    # crab_cavity_noise); an empty list would mean the cleanup had nothing to
    # go on and the scan below checks only what it can see.
    @test length(recorded) >= 3
    for path in recorded
        in_layout(path) || @info "an example recorded an artifact outside result/<seed>/, which this cleanup does not reach" path
        @test in_layout(path)
        in_layout(path) && rm(path; force=true)
    end
    for d in setdiff(Set(seed_dirs(result_root)), dirs_before)
        path = joinpath(result_root, d)
        isempty(readdir(path)) && rm(path)
    end
    leftover = sort(collect(setdiff(seed_files(result_root), files_before)))
    isempty(leftover) || @info "TRIPWIRE: files the example runs left under result/<seed>/ that no run recorded as its artifact" leftover
    @test leftover == String[]
    @test isempty(setdiff(Set(seed_dirs(result_root)), dirs_before))
    # A harness's redirect must have been READ -- a configuration you set is
    # not a configuration the code read -- so each harness is required to have
    # written under its OCTOPUS_RESULT_DIR: one that ignored the variable
    # wrote into test/result instead and fails by name.
    for harness in harnesses
        outdir = harness_dirs[harness]
        wrote = any(!isempty(files) for (_, _, files) in walkdir(outdir))
        wrote || @info "harness wrote nothing under OCTOPUS_RESULT_DIR" harness outdir
        @test wrote
        rm(outdir; recursive=true, force=true)
    end
end
end # _lane_gate("Every example script runs against the current interface")
@testset "The harnesses refuse the retired OCTOPUS_MP spelling" begin
    # `docs/history/production_benchmark_2026_09_06.md` is frozen, as every
    # record under history/ is, and it names an `OCTOPUS_MP`/`OCTOPUS_RANKS`
    # branch as the thing to add to these harnesses -- the spelling the
    # throwaway scratch copies behind that measurement used. The shipped switch
    # is `OCTOPUS_USE_MPI`, matching `OCTOPUS_USE_GPU`.
    #
    # Nothing in `env_bool`'s grammar catches a variable that is simply never
    # read, so an operator following that record would have set `OCTOPUS_MP=1`,
    # got a threads-only run, and reported it as MPI -- a non-default request
    # silently ignored, the defect class this repository names first. Every
    # harness refuses the dead spelling BY NAME; this says they still do.
    #
    # Cheap on purpose: the refusal sits above the Octopus load, so each of
    # these subprocesses is a bare Julia startup, not a package load.
    root = pkgdir(Octopus)
    # Every harness in the directory, derived as the example-script testset
    # derives it (2026-10-18 audit F-214/U33-3: two of the three were listed
    # by hand, and the third's refusal was verified by nothing).
    harnesses = sort(filter(f -> endswith(f, ".jl"), readdir(joinpath(root, "test", "examples"))))
    @test length(harnesses) >= 3
    for harness in harnesses
        script = joinpath(root, "test", "examples", harness)
        # Presence, not truthiness: `OCTOPUS_MP=0` also means the reader
        # believes the switch exists, so both values must be refused.
        for value in ("1", "0")
            buf = IOBuffer()
            cmd = addenv(`$(Base.julia_cmd()) --startup-file=no --project=$(root) $(script)`,
                         "OCTOPUS_MP" => value)
            p = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
            waited = wait_or_kill(p, 600; label=string(harness, " under OCTOPUS_MP=", value), out=buf)
            text = String(take!(buf))
            @test !waited.timed_out && !waited.ok
            @test occursin("OCTOPUS_USE_MPI", text)
        end
    end
end
@testset "No committed script constructs a retired observer or task spelling" begin
    # Three committed scripts died on the 2026-08-18 retirement of the
    # standalone `MomentObserver(path)` writer and nothing executing noticed
    # for two months (comprehensive audit 2026-10-18: A-4, F-200, F-236; a
    # fourth, profiling/cuda_device_profile.jl, under F-201). CI has no GPU,
    # the gate's heavyweight sections run neither validation/ nor profiling/,
    # and a retired constructor or keyword is kept only to THROW a message
    # naming its replacement -- so a script that still spells the old form is
    # dead at its first call and nothing says so until someone runs it. A
    # syntax-only include of those scripts is not available (they run on
    # load), so this scans their TEXT for every retired spelling and pins that
    # none remains.
    #
    # Two directions, so the table cannot age silently:
    # - each row's `probe` IS the retired call, run live: it must still throw
    #   a message naming the retirement, or the row is stale (the spelling
    #   came back) and the scan would be refusing a valid form;
    # - the retirement literals of `src/` ("the ... was/were retired") are
    #   derived by grep, and every one must be produced by some probe, so a
    #   new retirement that lands without a scanner row fails here by name.
    # Each row also carries a `sample` of the dead spelling the scan must
    # catch, and the current valid forms below must pass it: a scanner that
    # cannot fire is not a scanner.
    #
    # What it cannot see: a call built through a variable or a splat, a
    # retirement that does not throw, a shell script, and every OTHER way a
    # script can be dead (a renamed internal, a changed default). Those are
    # caught only by running the script -- for the CUDA-requiring ones that
    # is the gate's CUDA arm, which CI cannot stand in for.
    root = pkgdir(Octopus)
    script_dirs = ("validation", "profiling", "examples", joinpath("test", "examples"))
    scripts = sort!([joinpath(root, d, f) for d in script_dirs
                     for f in readdir(joinpath(root, d)) if endswith(f, ".jl")])
    @test length(scripts) >= 40            # the four directories hold scripts
    # Comments go -- every script's header is a `#= =#` block and may name the
    # old forms in prose -- and so do `# ...` line tails. Strings stay: a
    # docstring quoting a dead form trips the scan, and none does today.
    strip_comments(text) = replace(replace(text, r"#=.*?=#"s => " "), r"#[^\n]*" => "")
    # The argument text of every `name(` call, by paren matching, so a call
    # that spans lines or nests `Moment(; x = 1)` is read whole. A call left
    # unbalanced ends the walk for that file: nothing after it is scanned.
    function call_arguments(text, name)
        out = String[]
        for m in eachmatch(Regex("\\b" * name * "\\("), text)
            i = m.offset + ncodeunits(m.match)
            depth = 1
            j = i
            while j <= ncodeunits(text) && depth > 0
                c = text[j]
                depth += c == '(' ? 1 : c == ')' ? -1 : 0
                j = nextind(text, j)
            end
            depth == 0 || break
            # `j` sits one past the closing paren; the arguments end before it.
            push!(out, text[i:prevind(text, prevind(text, j))])
        end
        return out
    end
    positional_first(args) = (s = lstrip(args); !isempty(s) && first(s) != ';')
    has_keyword(args, kw) = occursin(Regex("(^|[;,\\s(])" * kw * "\\s*="), args)
    rows = (
        (what = "MomentObserver(path, ...): the standalone moment file writer",
         scan = text -> any(positional_first, call_arguments(text, "MomentObserver")),
         sample = "obs = ScheduledObserver(\n    MomentObserver(path1; orders = 1:1), schedule)",
         probe = () -> MomentObserver("probe.h5")),
        (what = "MomentObserver(...; capacity = ...): the per-observer capacity",
         scan = text -> any(a -> has_keyword(a, "capacity"), call_arguments(text, "MomentObserver")),
         sample = "MomentObserver(; name = \"electron\",\n    capacity = moment_capacity)",
         probe = () -> MomentObserver(; name = "probe", capacity = 4)),
        (what = "CoordinateSnapshotObserver(path, ...): the standalone snapshot file",
         scan = text -> any(positional_first, call_arguments(text, "CoordinateSnapshotObserver")),
         sample = "CoordinateSnapshotObserver(joinpath(dir, \"snap.h5\"); npart = 10)",
         probe = () -> CoordinateSnapshotObserver("probe.h5")),
        (what = "BPMObserver(...; path = ...): the BPM TSV path output",
         scan = text -> any(a -> has_keyword(a, "path"), call_arguments(text, "BPMObserver")),
         sample = "BPMObserver(\"bpm_01\"; x_offset = 1e-4, path = \"bpm.tsv\")",
         probe = () -> BPMObserver("probe"; path = "probe.tsv")),
        (what = "BPMObserver(...; capacity = ...): the per-observer capacity",
         scan = text -> any(a -> has_keyword(a, "capacity"), call_arguments(text, "BPMObserver")),
         sample = "BPMObserver(\"bpm_01\", capacity = 64)",
         probe = () -> BPMObserver("probe"; capacity = 4)),
        (what = "StrongStrongTask(...; luminosity_path = / luminosity_append = / luminosity = ...): the standalone luminosity outputs",
         scan = text -> any(a -> any(kw -> has_keyword(a, kw),
                                     ("luminosity_path", "luminosity_append", "luminosity")),
                            call_arguments(text, "StrongStrongTask")),
         sample = "StrongStrongTask((ip,), (ip,); luminosity_path=luminosity_path)",
         probe = () -> StrongStrongTask((), (); luminosity_path = "probe.lum")),
        (what = "StrongStrongTask(...; seed = ...): the task seed keyword",
         scan = text -> any(a -> has_keyword(a, "seed"), call_arguments(text, "StrongStrongTask")),
         sample = "StrongStrongTask(line1, line2; policy = policy, seed = 12345)",
         probe = () -> StrongStrongTask((), (); seed = 1)),
        (what = "TrackingTask(...; luminosity = ...): the standalone luminosity outputs",
         scan = text -> any(a -> has_keyword(a, "luminosity"), call_arguments(text, "TrackingTask")),
         sample = "TrackingTask(line; hooks = [obs],\n    luminosity = joinpath(dir, \"run.lum\"))",
         probe = () -> TrackingTask((); luminosity = "probe.lum")),
        (what = "TrackingTask(...; loss_log = ...): the standalone loss log",
         scan = text -> any(a -> has_keyword(a, "loss_log"), call_arguments(text, "TrackingTask")),
         sample = "TrackingTask(line; loss_log = \"losses.tsv\")",
         probe = () -> TrackingTask((); loss_log = "probe.tsv")),
        (what = "TrackingTask(...; seed = ...): the task seed keyword",
         scan = text -> any(a -> has_keyword(a, "seed"), call_arguments(text, "TrackingTask")),
         sample = "TrackingTask(line; seed = 7, artifact = path)",
         probe = () -> TrackingTask((); seed = 1)),
    )
    # The scanner can fire, and does not fire on the live forms or on a
    # commented-out dead one.
    valid_forms = """
        obs = MomentObserver(; name = "proton", orders = 1:2,
                             extra = (Moment(; pz = 4),), exclude = (Moment(; z = 2),))
        snap = CoordinateSnapshotObserver(; name = "inj", npart = 100)
        bpm = BPMObserver("bpm_01"; x_offset = 1.0e-4, x_noise = 5.0e-6, artifact = true)
        task = StrongStrongTask(line1, line2; policy = policy,
                                artifact = RunArtifact(path; capacity = 64))
        wtask = TrackingTask(line; hooks = [ScheduledObserver(obs)], artifact = path,
                             luminosity_tracking = :isolated)
        rng_seed = 5; set_global_rng!(seed = rng_seed)
        # MomentObserver(old_path; capacity = 8)
        #= TrackingTask(line; loss_log = "x", seed = 1) =#
        """
    for row in rows
        @testset let what = row.what
            @test row.scan(row.sample)
            @test !row.scan(strip_comments(valid_forms))
        end
    end
    # Each row's retired call still throws, and names the retirement.
    retirement(f) = try
        f()
        ""
    catch err
        sprint(showerror, err)
    end
    messages = Dict{String,String}()
    for row in rows
        @testset let what = row.what
            msg = retirement(row.probe)
            @test occursin("retired", msg)
            messages[what] = msg
        end
    end
    # Every retirement literal in src/ is produced by some probe: the table's
    # coverage is derived from the source, not remembered.
    src_root = joinpath(root, "src")
    src_files = [joinpath(r, f) for (r, _, fs) in walkdir(src_root) for f in fs if endswith(f, ".jl")]
    literals = Set{String}()
    for file in src_files, m in eachmatch(r"\"(the [^\"]*? (?:was|were) retired)", read(file, String))
        push!(literals, m.captures[1])
    end
    @test length(literals) >= 7
    produced = join(values(messages), "\n")
    for lit in sort!(collect(literals))
        @testset let literal = lit
            @test occursin(lit, produced)
        end
    end
    # The scan itself.
    offenders = String[]
    for script in scripts
        text = strip_comments(read(script, String))
        for row in rows
            row.scan(text) && push!(offenders, relpath(script, root) * " -- " * row.what)
        end
    end
    println("retired-spelling scan: ", length(scripts), " scripts, ", length(rows),
            " rows, ", length(literals), " src literals, ", length(offenders), " offenders")
    foreach(o -> println("  RETIRED SPELLING: ", o), offenders)
    @test isempty(offenders)
end

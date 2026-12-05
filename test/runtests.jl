# ---------------------------------------------------------------------------
# The suite's driver (docs/design/testing_lanes.md, sections 1 and 4).
#
# `Pkg.test` runs this file. It parses the lane and the `only=` selection,
# loads the test-only dependencies and what every suite file may reach for
# (`suite/common.jl`), runs the layout tripwire on the suite's own files,
# includes those files in the order `_SUITE_FILES` states, and ends with the
# accounting banner. The testsets live under `test/suite/` (since 2026-11-27,
# when the single file was split): `core.jl` holds the structural sweeps every
# run executes, each other file is an area selectable alone, and `legacy.jl`
# is the single-file suite's body, peeled into area files one at a time by
# `test/move_testsets.jl`.
#
# Lanes. Default is the FULL suite; `Pkg.test(test_args=["lane=fast"])`
# selects the development-checkpoint lane, which skips the sections the suite
# files register through `_lane_gate`, printing one loud LANE SKIP line per
# section and an accounting banner at the end. The fast lane is a checkpoint,
# never a finish line: the full-suite gate at CI settings remains the bar
# before any PUSH (owner decision 2026-09-04, AGENTS.md "Definition of Done";
# it was before any commit until then), and the design note's matrix lists
# the change classes for which the full gate (with CUDA active) is mandatory.
#
# Selection. `Pkg.test(test_args=["only=<file>[,<file>]"])`, the basenames of
# `test/suite/` without `.jl`, runs `core.jl` and the named files only (so
# `only=core` is the structural smoke run) and ends by naming every file it
# did not run. An `only=` run is a checkpoint exactly as the fast lane is; it
# earns no authority anywhere else, and the two combine (`lane=fast` inside
# the selected files).
#
# Parallel. `Pkg.test(test_args=["parallel=<N>"])` runs the same suite files
# as worker processes, at most N at a time, slowest first, each in a
# directory and `TMPDIR` of its own, with this process's flags, threads and
# load path (stage 1 of the parallel gate, 2026-12-05; docs/design/
# testing_lanes.md, section 6; the driver is `test/parallel_driver.jl`). A
# worker runs its one file through the driver's include (`worker=<file>
# report=<path>`, the driver's own arguments to its workers, never typed by
# hand), without `core.jl` in front of it: `core.jl` is a worker of its own,
# so every testset runs exactly once. This process runs the layout tripwire,
# the workers, then the accounting: each worker's end, its settings against
# this process's, and every testset of the selected files reported exactly
# once. It combines with `lane=` and `only=`. `idle_limit=<seconds>` (with
# `parallel=` only) replaces the default limit on a worker's silence, for a
# demonstration of the stop; the banner prints the limit in force.
# `keep_going=true` (with `parallel=` only) is a DIAGNOSTIC: each worker runs
# its file on past its red testsets, recording each, so one run names every
# red unit of every file; the run still ends red, and it is never a gate.
#
# An unknown lane, an unknown file name, or any other argument is an error,
# never a silent fallback to full -- a typo must not produce a vacuous verdict.
# ---------------------------------------------------------------------------
const _TEST_LANE = let
    lanes = [split(a, '='; limit=2)[2] for a in ARGS if startswith(a, "lane=")]
    length(lanes) > 1 && error("multiple lane= arguments: $(lanes)")
    lane = isempty(lanes) ? "full" : String(lanes[1])
    lane in ("full", "fast") ||
        error("unknown test lane $(repr(lane)); valid: lane=full, lane=fast")
    lane
end
const _ONLY_FILES = let
    onlys = [split(a, '='; limit=2)[2] for a in ARGS if startswith(a, "only=")]
    length(onlys) > 1 && error("multiple only= arguments: $(onlys)")
    isempty(onlys) ? nothing : String.(filter(!isempty, strip.(split(onlys[1], ','))))
end
_one_arg(key) = let vals = [String(split(a, '='; limit=2)[2]) for a in ARGS if startswith(a, key * "=")]
    length(vals) > 1 && error("multiple $(key)= arguments: $(vals)")
    isempty(vals) ? nothing : vals[1]
end
const _PARALLEL = let p = _one_arg("parallel")
    n = p === nothing ? nothing : tryparse(Int, p)
    p === nothing || (n !== nothing && n >= 1) ||
        error("parallel= takes a worker count of at least 1, got $(repr(p))")
    n
end
const _IDLE_LIMIT_ARG = let v = _one_arg("idle_limit")
    x = v === nothing ? nothing : tryparse(Float64, v)
    v === nothing || (x !== nothing && x > 0) || error("idle_limit= takes a positive number of seconds, got $(repr(v))")
    x
end
const _KEEP_GOING = let v = _one_arg("keep_going")
    v === nothing || v in ("true", "false") || error("keep_going= takes true or false, got $(repr(v))")
    v == "true"
end
const _WORKER_FILE = _one_arg("worker")
const _WORKER_REPORT = _one_arg("report")
const _WORKER_PARENT = let v = _one_arg("parent")
    n = v === nothing ? nothing : tryparse(Int, v)
    v === nothing || n !== nothing || error("parent= takes a process id, got $(repr(v))")
    n
end
for a in ARGS
    any(k -> startswith(a, k * "="), ("lane", "only", "parallel", "idle_limit", "keep_going", "worker", "report", "parent")) ||
        error("unknown test argument $(repr(a)); valid: lane=full|fast, only=<suite file>[,<suite file>], parallel=<workers>, idle_limit=<seconds>, keep_going=true")
end
(_WORKER_FILE === nothing) == (_WORKER_REPORT === nothing) == (_WORKER_PARENT === nothing) ||
    error("worker=, report= and parent= come together: they are the parallel driver's arguments to a worker")
_WORKER_FILE === nothing || (_PARALLEL === nothing && _ONLY_FILES === nothing) ||
    error("worker= runs one file as the parallel driver's worker; it takes no parallel= or only=")
_IDLE_LIMIT_ARG === nothing || _PARALLEL !== nothing ||
    error("idle_limit= limits a parallel worker's silence; it needs parallel=")
!_KEEP_GOING || _PARALLEL !== nothing || _WORKER_FILE !== nothing ||
    error("keep_going=true lets a parallel worker run past its red testsets; it needs parallel=")
const _LANE_SKIPPED = String[]
_lane_full() = _TEST_LANE == "full"
function _lane_gate(name::AbstractString)
    _lane_full() && return true
    push!(_LANE_SKIPPED, String(name))
    printstyled("LANE SKIP [$(_TEST_LANE)]: $(name)\n"; color=:yellow, bold=true)
    return false
end

using Test
using Octopus
using LinearAlgebra
# Seeded sweeps whose sample values must not be dyadic (see the TSC weight
# testset -- a dyadic-only grid cannot fail on the defect it names, audit U20-1).
using Random
# Capturing warnings as evidence: a testset that asserts a solver did NOT clip
# charge has to be able to see the warning it must not find (audit U19-2).
using Logging
# Test-only: Octopus takes no runtime dependency on any AD package.
using ForwardDiff
# Test-only: loading Symbolics activates the OctopusSymbolicsExt weak-dep
# extension, so the suite exercises the adapter the way a user reaches it.
# Before the extension existed the adapter was dead in package mode and the
# round-trip test silently took its unavailable branch forever (part 6, R3).
using Symbolics
# Test-only, and deliberately NOT `using MPI`: this process must stay a
# serial-passthrough one so the passthrough assertions below mean what they
# say. MPICH_jll is here only for its `mpiexec`, which the multi-process
# section launches; loading a jll triggers no package extension.
using MPICH_jll

include(joinpath(@__DIR__, "suite_structure.jl"))
include(joinpath(@__DIR__, "parallel_driver.jl"))
include(joinpath(@__DIR__, "suite", "common.jl"))

# Every package image this process has mapped, by file (2026-11-28; record
# docs/history/ci_segfault_root_cause_2026_11_28.md, the closed "CI segfault" row).
# Julia's package images carry no .eh_frame_hdr, so libunwind re-opens an
# image's FILE for every unwind lookup into it: an image replaced on disk while
# this process runs is unwound against the new build's layout, which garbles
# every backtrace through it and, when the walk meets unmapped memory, kills the
# process with every signal blocked (signal 11 and no Julia banner). The last
# testset of the run requires every one still in place; the precompile probe in
# core.jl was the replacer until it got a depot of its own. A file is known by
# inode and size, not mtime: loading a cache `touch`es its .ji (loading.jl, "so
# that it is the first to be tried"), while a rewrite lands under a new inode.
_package_image_files() = Dict(path => (stat(path).inode, stat(path).size)
    for origin in values(Base.pkgorigins) if origin.cachepath !== nothing
    for path in (origin.cachepath, splitext(origin.cachepath)[1] * "." * Base.Libc.Libdl.dlext)
    if isfile(path))
const _PACKAGE_IMAGES_AT_START = _package_image_files()

# The files this run includes: every one, or `core.jl` plus the selection; a
# parallel worker, its one file.
const _SELECTED_FILES = if _WORKER_FILE !== nothing
    _WORKER_FILE in _SUITE_FILES ||
        error("worker=$(repr(_WORKER_FILE)) is not a suite file; valid: " * join(_SUITE_FILES, ", "))
    [_WORKER_FILE]
elseif _ONLY_FILES === nothing
    copy(_SUITE_FILES)
else
    valid = [f[1:end-3] for f in _SUITE_FILES]
    for o in _ONLY_FILES
        o in valid || error("unknown suite file $(repr(o)) in only=; valid: " * join(valid, ", "))
    end
    [f for f in _SUITE_FILES if f == "core.jl" || f[1:end-3] in _ONLY_FILES]
end

# The facts a parallel worker shares with its parent beyond the process's own
# (`pw_process_facts`): where Octopus was loaded from, and whether CUDA is
# active -- a worker without the device would skip the CUDA testsets the
# parent's run claims.
_octopus_facts() = vcat(pw_process_facts(),
                        ["pathof(Octopus)" => string(pathof(Octopus)),
                         "CUDA_TESTS_ACTIVE" => string(CUDA_TESTS_ACTIVE)])

# The layout the split rests on, checked before any suite file runs, in every
# lane and every selection: the directory IS the include list (a file nobody
# includes is a check that never runs, the F2 failure mode); every block
# title and every column-0 helper name is unique across the files (the mover
# and the extracted runner address blocks by title); and no file reaches for
# a helper another file defines, `common.jl` excepted -- the property that
# lets an `only=` run execute a file in the state the full lane gives it. The
# rule is shown failing on a synthetic pair before it is applied to the tree.
# A parallel worker skips it: its parent ran it on the same tree.
if _WORKER_FILE === nothing
@testset "Suite files: the directory is the include list, titles and helpers are unique, and no file reaches for another file's helpers" begin
    files = vcat("common.jl", _SUITE_FILES)
    on_disk = sort(filter(f -> endswith(f, ".jl"), readdir(_suite_dir())))
    @test on_disk == sort(files)
    @test allunique(_SUITE_FILES) && _SUITE_FILES[1] == "core.jl" && !("common.jl" in _SUITE_FILES)
    let pair = Dict("a.jl" => suite_units("helper(x) = x\n@testset \"T\" begin\n    @test helper(1) == 1\nend\n"; filename="a.jl"),
                    "b.jl" => suite_units("@testset \"U\" begin\n    @test helper(2) == 2\nend\n"; filename="b.jl"),
                    "common.jl" => suite_units("shared() = 3\n"; filename="common.jl"))
        @test suite_cross_references(pair) == ["b.jl uses helper of a.jl"]
        pair["b.jl"] = suite_units("@testset \"T\" begin\n    @test shared() == 3\nend\n"; filename="b.jl")
        @test suite_cross_references(pair) == ["title \"T\" appears in a.jl, b.jl"]
        pair["b.jl"] = suite_units("helper(x) = 2x\n@testset \"U\" begin\n    @test helper(2) == 4\nend\n"; filename="b.jl")
        @test suite_cross_references(pair) == ["helper is defined in both a.jl and b.jl"]
    end
    units = Dict(f => suite_units(read(joinpath(_suite_dir(), f), String); filename=f) for f in files)
    violations = suite_cross_references(units)
    isempty(violations) || @info "SUITE LAYOUT: the files below are not self-contained" violations
    @test isempty(violations)
end
end # _WORKER_FILE === nothing

# A worker of the parallel gate is stopped when its log and report have not
# moved for this long: the report moves with every testset unit it starts or
# ends, the log within five seconds of every line it prints (its housekeeping
# flushes it), so the limit bounds SILENCE, not length. Two hours: the longest
# silent stretch a top-level testset has (the MPI seam's launches, 1800 s each
# under their own watchdog; the CUDA arm's scripts, 900 s each) several times
# over, for the three- to fourfold stretch a saturated NFS mount has put on a
# healthy gate (docs/experiences.md, "A gate's wall time is not the suite's
# time"). A worker is also stopped after six hours whatever it prints (a hang
# that keeps printing; `legacy.jl`, the longest, takes under one). A stop is a
# red verdict naming the testset it was in.
const _PW_IDLE_LIMIT = something(_IDLE_LIMIT_ARG, 2 * 3600.0)
const _PW_WALL_LIMIT = 6 * 3600.0

# The parallel parent: every selected file as a worker, slowest first, each
# with this process's flags (`Base.julia_cmd()` plus the two Pkg.test sets
# that it does not reproduce, `--warn-overwrite` and the threads), this
# process's environment and working directory, and a TMPDIR of its own; then
# the workers' logs in include order and a summary. The accounting is asserted
# by the testset after the call.
function _pw_parent_run()
    run_dir = mktempdir(; prefix="octopus_parallel_gate_", cleanup=false)
    units = Dict(f => suite_units(read(joinpath(_suite_dir(), f), String); filename=f) for f in _SELECTED_FILES)
    # Slowest first. The lane-gated blocks are the suite's own record of its
    # measured heavyweight sections (docs/design/testing_lanes.md, section 2),
    # so a file's count of them orders it and its size breaks ties.
    order = sort(_SELECTED_FILES; rev=true,
                 by=f -> (count(u -> u.kind === :gated, units[f]), filesize(joinpath(_suite_dir(), f))))
    # The settings `Base.julia_cmd()` does not carry, from this process's own
    # options: what `Pkg.test` sets (the overwrite warnings, the threads) and
    # what a caller's `julia_args` may (the GC threads, the heap hint, a
    # project); the workers' facts are held equal to this process's below.
    opts = Base.JLOptions()
    flags = String[]
    opts.warn_overwrite == 1 && push!(flags, "--warn-overwrite=yes")
    push!(flags, "--threads=$(Threads.nthreads(:default)),$(Threads.nthreads(:interactive))")
    (opts.nmarkthreads > 0 || opts.nsweepthreads > 0) && push!(flags, "--gcthreads=$(opts.nmarkthreads),$(opts.nsweepthreads)")
    opts.heap_size_hint > 0 && push!(flags, "--heap-size-hint=$(opts.heap_size_hint)")
    opts.project == C_NULL || push!(flags, "--project=$(unsafe_string(opts.project))")
    # Every file the workers read, by content, to hold them unchanged while the
    # gate runs (a queued worker reads its file up to an hour after the start).
    read_files = vcat(@__FILE__, joinpath(@__DIR__, "parallel_driver.jl"), joinpath(@__DIR__, "suite_structure.jl"),
                      joinpath(_suite_dir(), "common.jl"), [joinpath(_suite_dir(), f) for f in _SELECTED_FILES])
    content_at_start = Dict(f => hash(read(f)) for f in read_files)
    items = PWItem[]
    for (i, f) in enumerate(order)
        dir = joinpath(run_dir, string(lpad(i, 2, '0'), "_", f[1:end-3]))
        args = ["worker=$(f)", "report=$(joinpath(dir, "report.tsv"))", "parent=$(getpid())", "lane=$(_TEST_LANE)"]
        _KEEP_GOING && push!(args, "keep_going=true")
        cmd = addenv(Cmd(`$(Base.julia_cmd()) $(flags) $(@__FILE__) $(args)`; dir=pwd()),
                     "TMPDIR" => joinpath(dir, "tmp"))
        push!(items, PWItem(f, cmd, dir))
    end
    printstyled("\n=== PARALLEL GATE: $(length(items)) suite files, at most $(_PARALLEL) workers at a time, lane=$(_TEST_LANE) ===\n";
                bold=true)
    println("  order (slowest first): ", join(order, ", "))
    println("  a worker silent for ", _PW_IDLE_LIMIT, " s is stopped", _IDLE_LIMIT_ARG === nothing ? "" : " (idle_limit=)",
            ", and one running for ", _PW_WALL_LIMIT, " s")
    _KEEP_GOING && printstyled("  keep_going=true: a DIAGNOSTIC run, each worker past its red testsets; it is never a gate\n";
                               color=:yellow, bold=true)
    println("  run directory: ", run_dir)
    t0 = time()
    results = pw_run(items; slots=_PARALLEL, idle_limit=_PW_IDLE_LIMIT, max_wall=_PW_WALL_LIMIT)
    wall = time() - t0
    byname = Dict(r.item.name => r for r in results)
    # The logs, whole, in include order: the gate's log reads as a sequential
    # one does, every testset's summary row in it.
    for f in _SELECTED_FILES
        r = byname[f]
        printstyled("\n===== worker log: $(f) ($(pw_verdict(r)), $(_pw_minutes(r.finished - r.started))) =====\n"; bold=true)
        isfile(pw_log_path(r.item)) && write(stdout, read(pw_log_path(r.item)))
        printstyled("===== end of worker log: $(f) =====\n"; bold=true)
    end
    printstyled("\n=== PARALLEL GATE SUMMARY: $(length(results)) workers, at most $(_PARALLEL) at a time, wall $(_pw_minutes(wall)) ===\n";
                bold=true)
    println("  ", rpad("file", 28), rpad("verdict", 9), lpad("wall", 10), lpad("done", 6), lpad("skip", 6),
            lpad("fail", 6), lpad("pass", 9), lpad("failed", 8), lpad("errored", 9), lpad("broken", 8))
    for f in _SELECTED_FILES
        r = byname[f]
        o = pw_outcomes(r)
        println("  ", rpad(f, 28), rpad(string(pw_verdict(r)), 9), lpad(_pw_minutes(r.finished - r.started), 10),
                lpad(o.done, 6), lpad(o.skip, 6), lpad(o.fail, 6), lpad(o.pass, 9), lpad(o.failed, 8),
                lpad(o.errored, 9), lpad(o.broken, 8))
        isempty(o.red) || println("      failed in: ", o.red)
        isempty(o.open) || println("      ended inside: ", o.open)
        r.stopped && println("      stopped by the driver: ", r.stop_reason)
        r.leftover && println("      left processes in its process group, stopped")
    end
    expected = pw_expected_units(units)
    violations = pw_exactly_once(expected, results; lane_full=_lane_full(),
                                 totals=Dict(f => length(u) for (f, u) in units))
    for f in read_files
        hash(read(f)) == content_at_start[f] || push!(violations, "$(f) changed on disk while the gate ran")
    end
    parent_facts = _octopus_facts()
    mismatches = Dict(r.item.name => pw_fact_mismatches(parent_facts, r) for r in results
                      if any(l -> l[1] == "worker", r.report))
    println("  testset units expected: ", length(expected), "; exactly-once violations: ", length(violations))
    tmpdirs = [pw_tmpdir(r) for r in results]
    tmp_ok = all(r -> pw_tmpdir(r) == joinpath(r.item.dir, "tmp"), results) && allunique(tmpdirs) && !(tempdir() in tmpdirs)
    clean = all(r -> pw_verdict(r) === :ok, results) && isempty(violations) && all(isempty, values(mismatches)) && tmp_ok
    if clean
        rm(run_dir; recursive=true, force=true)
        println("  every worker ok: run directory removed (the logs are above)")
    else
        println("  run directory KEPT for diagnosis: ", run_dir)
    end
    return (; results, expected, violations, mismatches, parent_facts, wall, run_dir)
end

# The included files: every selected one in order; a worker's one file through
# the driver's include, its testset units bracketed in its report; the parallel
# parent none, its workers include them.
if _WORKER_FILE !== nothing
    _PW_WORKER = pw_open_report(_WORKER_REPORT, _WORKER_FILE, _octopus_facts())
    pw_worker_housekeeping(_WORKER_PARENT)
    _PW_WORKER_COUNTS = pw_include(joinpath(_suite_dir(), _WORKER_FILE), _PW_WORKER; keep_going=_KEEP_GOING)
elseif _PARALLEL !== nothing
    _PW = _pw_parent_run()
else
    for f in _SELECTED_FILES
        include(joinpath(_suite_dir(), f))
    end
end

# The parallel gate's accounting (docs/design/testing_lanes.md, section 6):
# each worker ended cleanly (no failure, no signal, not stopped for silence,
# not missing its report), under this process's settings and a TMPDIR of its
# own; every testset unit of the selected files was reported exactly once by
# the worker of its file; and one worker ran per selected file. Its rows name
# the file, so a red one says which worker.
if _PARALLEL !== nothing
@testset "Parallel gate: every worker ran its file to the end under this process's settings, and every testset ran exactly once" begin
    for r in _PW.results
        @testset let file = r.item.name
            verdict = pw_verdict(r)
            verdict === :ok || @info "PARALLEL GATE: a worker did not end cleanly" file verdict exitcode=r.exitcode termsignal=r.termsignal stopped=r.stopped stop_reason=r.stop_reason left_processes=r.leftover failed_in=pw_outcomes(r).red ended_inside=pw_outcomes(r).open log=pw_log_path(r.item) run_dir=_PW.run_dir
            @test verdict === :ok
            if haskey(_PW.mismatches, file)
                mism = _PW.mismatches[file]
                isempty(mism) || @info "PARALLEL GATE: a worker ran under other settings than this process" file mism
                @test isempty(mism)
                @test pw_tmpdir(r) == joinpath(r.item.dir, "tmp")
            end
        end
    end
    tmpdirs = [t for t in pw_tmpdir.(_PW.results) if t !== nothing]
    @test allunique(tmpdirs) && !(tempdir() in tmpdirs)
    isempty(_PW.violations) || @info "PARALLEL GATE: testset units not reported exactly once" n=length(_PW.violations) first_fifty=first(_PW.violations, 50)
    @test isempty(_PW.violations)
    @test sort([r.item.name for r in _PW.results]) == sort(_SELECTED_FILES)
    @test length(_PW.expected) > 0
end
end # _PARALLEL !== nothing

# The class pin of the package-image snapshot taken above: nothing this run did
# -- a testset, a probe, a child process -- may replace or remove, on disk, an
# image this process has mapped. Runs in every lane and every selection, and in
# every process of a parallel run.
@testset "The run left every package image this process mapped in place" begin
    @test any(p -> occursin(joinpath("compiled", "v$(VERSION.major).$(VERSION.minor)", "Octopus"), p),
              keys(_PACKAGE_IMAGES_AT_START))                     # the snapshot holds Octopus's own image
    now_images = _package_image_files()
    moved = sort!([p for (p, s) in _PACKAGE_IMAGES_AT_START if get(now_images, p, nothing) != s])
    isempty(moved) || @info "package images replaced or removed on disk while the suite ran" moved
    @test isempty(moved)
end

# A worker's last line: its file ran to the end and its image pin held. A
# keep-going worker whose file had red testsets ends red all the same.
if _WORKER_FILE !== nothing
    for name in _LANE_SKIPPED                     # nested gates too: the parent's banner names them all
        pw_write(_PW_WORKER.io, "lane-skip", _WORKER_FILE, name)
    end
    pw_write(_PW_WORKER.io, "complete", _WORKER_FILE)
    close(_PW_WORKER.io)
    _PW_WORKER_COUNTS[2] > 0 && (println("KEEP GOING: ", _PW_WORKER_COUNTS[2], " red testset unit(s) in ", _WORKER_FILE); exit(1))
end

# Lane and selection accounting (docs/design/testing_lanes.md, section 4): a
# skipped check only stops counting when the skip is visible. Silence here
# would be the F2 failure mode. A parallel parent names what its workers
# skipped; a worker leaves the banners to its parent.
_PARALLEL === nothing || append!(_LANE_SKIPPED, [l[3] for r in _PW.results for l in r.report if l[1] == "lane-skip"])
if !_lane_full() && _WORKER_FILE === nothing
    printstyled("\n=== $(uppercase(_TEST_LANE)) LANE: $(length(_LANE_SKIPPED)) heavyweight sections SKIPPED ===\n";
                color=:yellow, bold=true)
    for name in _LANE_SKIPPED
        println("  skipped: ", name)
    end
    printstyled("This lane is a development checkpoint, not a finish line: the full-suite\n" *
                "gate at CI settings is still owed before any push (owner decision 2026-09-04).\n"; color=:yellow)
end
if _ONLY_FILES !== nothing
    not_run = [f for f in _SUITE_FILES if !(f in _SELECTED_FILES)]
    printstyled("\n=== ONLY $(join(_ONLY_FILES, ",")): $(length(not_run)) suite files NOT RUN ===\n"; color=:yellow, bold=true)
    for f in not_run
        println("  not run: ", f)
    end
    printstyled("An only= run is a development checkpoint, not a finish line: the full-suite\n" *
                "gate at CI settings is still owed before any push (owner decision 2026-09-04).\n"; color=:yellow)
end

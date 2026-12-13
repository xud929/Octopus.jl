# ---------------------------------------------------------------------------
# The suite's driver (docs/design/testing_lanes.md, sections 1 and 4).
#
# `Pkg.test` runs this file. It parses the lane and the `only=` selection,
# loads the test-only dependencies and what every suite file may reach for
# (`suite/common.jl`), runs the layout tripwire on the suite's own files,
# runs those files -- each as a worker process of its own (the default), or
# one after another in this process (`parallel=off`) -- and ends with the
# accounting. The testsets live under `test/suite/` (since 2026-11-27, when
# the single file was split; the last of its body, `legacy.jl`, was peeled
# into area files on 2026-12-05 by `test/move_testsets.jl`): `core.jl` holds
# the structural sweeps every run executes, each other file is an area
# selectable alone.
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
# Parallel, the default (stage 2 of the parallel gate, 2026-12-05; stage 1
# made it opt-in the same day; docs/design/testing_lanes.md, section 6; the
# driver is `test/parallel_driver.jl`). The suite files run as worker
# processes, at most N at a time, slowest first by the measured minutes of
# `test/suite_minutes.tsv`, each in a directory and `TMPDIR` of its own, with
# this process's flags, threads and load path. N is `parallel=<N>`, or by
# default derived from this machine (`_default_workers`, printed in the
# banner). A worker runs its one file through the driver's include
# (`worker=<file> report=<path> parent=<pid>`, the driver's own arguments to
# its workers, never typed by hand), without `core.jl` in front of it:
# `core.jl` is a worker of its own, so every testset runs exactly once. This
# process runs the layout tripwire, the workers, then the accounting: each
# worker's end, its settings against this process's, and every testset of the
# selected files reported exactly once. It combines with `lane=` and `only=`.
# `idle_limit=<seconds>` replaces the default limit on a worker's silence,
# for a demonstration of the stop; the banner prints the limit in force.
# `keep_going=true` is a DIAGNOSTIC: each worker runs its file on past its
# red testsets, recording each, so one run names every red unit of every
# file; the run still ends red, and it is never a gate.
#
# Sequential. `parallel=off` includes the selected files one after another in
# this process: the form every gate before 2026-12-05 ran, kept as the
# reference an equivalence run holds the parallel form equal to, and a gate
# of equal standing.
#
# Shards. `shard=<k>/<n>` runs the k-th of n shards of the parallel full
# gate: the suite files split by `pw_shards` (a deterministic function of the
# files and their measured minutes on this process's device), so CI runs the
# gate as n parallel jobs. `shard_report=<path>` writes the shard's report,
# which `test/join_shard_reports.jl` (CI's last job) reads with the other
# shards' to hold every testset exactly once across them. A shard alone is a
# part of the gate, never the gate; its banner names the files it did not run.
#
# The bracket. In both forms every testset unit starts from the same
# process-wide RNG state: the driver saves Octopus's global counter-RNG seed
# and method and `Random`'s default RNG before each unit and restores them
# after it (`_SUITE_BRACKET`; audit lead U33-5), so no unit inherits the seed
# another unit set, whatever the order or the grouping into workers.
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
const _PARALLEL_ARG = let p = _one_arg("parallel")
    n = p === nothing ? nothing : tryparse(Int, p)
    p === nothing || p == "off" || (n !== nothing && n >= 1) ||
        error("parallel= takes a worker count of at least 1 or off, got $(repr(p))")
    p
end
const _SHARD = let v = _one_arg("shard")
    m = v === nothing ? nothing : match(r"^([0-9]+)/([0-9]+)$", v)
    ok = m !== nothing && 1 <= parse(Int, m[1]) <= parse(Int, m[2])
    v === nothing || ok || error("shard= takes <k>/<n> with 1 <= k <= n, got $(repr(v))")
    v === nothing ? nothing : (k=parse(Int, m[1]), n=parse(Int, m[2]))
end
const _SHARD_REPORT = _one_arg("shard_report")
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
    any(k -> startswith(a, k * "="), ("lane", "only", "parallel", "shard", "shard_report", "idle_limit", "keep_going",
                                      "worker", "report", "parent")) ||
        error("unknown test argument $(repr(a)); valid: lane=full|fast, only=<suite file>[,<suite file>], " *
              "parallel=<workers>|off, shard=<k>/<n>, shard_report=<path>, idle_limit=<seconds>, keep_going=true")
end
(_WORKER_FILE === nothing) == (_WORKER_REPORT === nothing) == (_WORKER_PARENT === nothing) ||
    error("worker=, report= and parent= come together: they are the parallel driver's arguments to a worker")
_WORKER_FILE === nothing || (_PARALLEL_ARG === nothing && _ONLY_FILES === nothing && _SHARD === nothing) ||
    error("worker= runs one file as the parallel driver's worker; it takes no parallel=, only= or shard=")

# How many workers run at a time when `parallel=` does not say: half this
# machine's hardware threads over each worker's threads (a worker's child
# processes -- the MPI launches, the example and CUDA-arm scripts -- take the
# other half), at most one per 6 GiB of memory, at most the count past which
# the slowest selected file bounds the wall (the selected files' measured
# minutes in `test/suite_minutes.tsv`, the run's device column, summed over
# the slowest one's and rounded up: more workers than that only wait on it),
# and at least 1. Computed at the run from the files it selected, and printed
# in the banner (AGENTS.md, the matrix). A fixed cap of 8 held the third place
# until 2026-12-13: set when the suite summed to less than 8 times its slowest
# file (the parallel gate's stage 2, 2026-12-05), it became the gate's limit
# once the suite outgrew that (291.7 worker-minutes against a slowest file of
# 29.0 on the 2026-12-12 gate: 8 workers took 37.6 min, the slowest file 29.0).
_default_workers_terms(files, minutes; cuda::Bool) =
    let m = Float64[pw_minutes_of(minutes, f; cuda=cuda) for f in files], longest = isempty(m) ? 0.0 : maximum(m)
        (threads=Sys.CPU_THREADS ÷ (2 * Threads.nthreads()), memory=Int(Sys.total_memory() ÷ (6 * 2^30)),
         critical=longest > 0 ? ceil(Int, sum(m) / longest) : max(length(m), 1), total=sum(m; init=0.0), longest=longest)
    end
_default_workers(files, minutes; cuda::Bool) = let t = _default_workers_terms(files, minutes; cuda=cuda)
    max(min(t.threads, t.memory, t.critical), 1)
end

# The run's form: the number of workers at a time `parallel=<N>` set, or
# `:default` (the parallel form at the count `_default_workers` derives at the
# run from the selected files), or `nothing` (the sequential form,
# `parallel=off`, and a worker, which runs its one file).
const _PARALLEL = _WORKER_FILE !== nothing || _PARALLEL_ARG == "off" ? nothing :
                  _PARALLEL_ARG === nothing ? :default : parse(Int, _PARALLEL_ARG)
_IDLE_LIMIT_ARG === nothing || _PARALLEL !== nothing ||
    error("idle_limit= limits a parallel worker's silence; parallel=off runs no workers")
!_KEEP_GOING || _PARALLEL !== nothing || _WORKER_FILE !== nothing ||
    error("keep_going=true lets a parallel worker run past its red testsets; parallel=off runs no workers")
_SHARD === nothing || (_PARALLEL !== nothing && _ONLY_FILES === nothing) ||
    error("shard= runs one part of the parallel full gate; it takes no only= and no parallel=off")
_SHARD_REPORT === nothing || _SHARD !== nothing ||
    error("shard_report= writes a shard's report for the join; it needs shard=")
const _LANE_SKIPPED = String[]
_lane_full() = _TEST_LANE == "full"
function _lane_gate(name::AbstractString)
    _lane_full() && return true
    push!(_LANE_SKIPPED, String(name))
    printstyled("LANE SKIP [$(_TEST_LANE)]: $(name)\n"; color=:yellow, bold=true)
    return false
end

# The driver first (it needs no package but the standard library's Test and
# SHA), so that a worker has the kernel watch its parent from here, BEFORE the
# package loads below (`pw_worker_parent_watch`): a load does not yield, so the
# housekeeping task, started after the loads, cannot watch during one, and a
# worker still loading when its parent died used to run its whole load first
# (seen when a gate chain was stopped by hand,
# docs/history/parallel_gate_stage2_2026_12_05.md, section 6). The signal is
# SIGKILL, for the worker's whole life, which needs nothing from Julia (CI run 515:
# a loading worker outlived its dead parent by more than 30 s under SIGTERM). The
# driver's self-test in core.jl holds this order and the watch's effect.
include(joinpath(@__DIR__, "suite_structure.jl"))
include(joinpath(@__DIR__, "parallel_driver.jl"))
_WORKER_PARENT === nothing || pw_worker_parent_watch(_WORKER_PARENT)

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

include(joinpath(@__DIR__, "suite", "common.jl"))

# The bracket every testset unit runs in, both forms: `_SUITE_BRACKET`, defined
# in suite/common.jl (the state it saves and restores, and why).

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

# The files this run includes: every one, or `core.jl` plus the selection, or
# the shard's share; a parallel worker, its one file.
const _SELECTED_FILES = if _WORKER_FILE !== nothing
    _WORKER_FILE in _SUITE_FILES ||
        error("worker=$(repr(_WORKER_FILE)) is not a suite file; valid: " * join(_SUITE_FILES, ", "))
    [_WORKER_FILE]
elseif _SHARD !== nothing
    let share = pw_shards(_SUITE_FILES, _SUITE_MINUTES, _SHARD.n; cuda=CUDA_TESTS_ACTIVE)[_SHARD.k]
        [f for f in _SUITE_FILES if f in share]
    end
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
# parent's run claims -- the commit checked out, and the digest of the test
# environment's manifest (each of CI's shard jobs resolves the test-only
# dependencies on its own; the join holds the shards to one resolution).
_octopus_facts() = vcat(pw_process_facts(),
                        ["pathof(Octopus)" => string(pathof(Octopus)),
                         "CUDA_TESTS_ACTIVE" => string(CUDA_TESTS_ACTIVE),
                         "commit" => pw_commit(pkgdir(Octopus)),
                         "test_manifest_sha256" => pw_manifest_digest()])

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
    # The measured minutes name exactly the suite files: a new file is ordered and
    # sharded by a number someone wrote, never by a silent default.
    unmeasured = setdiff(_SUITE_FILES, keys(_SUITE_MINUTES))
    stale = setdiff(keys(_SUITE_MINUTES), _SUITE_FILES)
    isempty(unmeasured) && isempty(stale) ||
        @info "SUITE LAYOUT: test/suite_minutes.tsv does not name exactly the suite files (test/suite_minutes.jl rewrites it from a gate log)" unmeasured stale
    @test isempty(unmeasured) && isempty(stale)
    # No statement that runs as a file loads moves the RNG state the bracket
    # restores: it would run outside the bracket (pw_rng_escapes).
    escapes = pw_rng_escapes(units)
    isempty(escapes) || @info "SUITE LAYOUT: top-level statements outside every testset unit move the global RNG" escapes
    @test isempty(escapes)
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
# that keeps printing; the longest file takes under one). A stop is a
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
    nworkers = _PARALLEL isa Int ? _PARALLEL : _default_workers(_SELECTED_FILES, _SUITE_MINUTES; cuda=CUDA_TESTS_ACTIVE)
    run_dir = mktempdir(; prefix="octopus_parallel_gate_", cleanup=false)
    units = Dict(f => suite_units(read(joinpath(_suite_dir(), f), String); filename=f) for f in _SELECTED_FILES)
    # Slowest first, by the minutes each file measured as a worker on this
    # process's device (`test/suite_minutes.tsv`): the longest jobs start first,
    # so the wall approaches the slowest file's own time (stage 1 ordered by a
    # proxy, the count of lane-gated blocks and the file's size).
    order = pw_order(_SELECTED_FILES, _SUITE_MINUTES; cuda=CUDA_TESTS_ACTIVE)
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
                      joinpath(@__DIR__, "suite_minutes.tsv"),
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
    printstyled("\n=== PARALLEL GATE: $(length(items)) suite files, at most $(nworkers) workers at a time, lane=$(_TEST_LANE) ===\n";
                bold=true)
    if _PARALLEL_ARG === nothing
        t = _default_workers_terms(_SELECTED_FILES, _SUITE_MINUTES; cuda=CUDA_TESTS_ACTIVE)
        println("  workers at a time: the default for this machine and these files, max(min($(Sys.CPU_THREADS) threads ÷ (2 × ",
                Threads.nthreads(), " per worker) = $(t.threads), $(round(Sys.total_memory() / 2^30; digits=1)) GiB ÷ 6 GiB = ",
                "$(t.memory), ⌈$(round(t.total; digits=1)) min ÷ the slowest file's $(t.longest)⌉ = $(t.critical)), 1) = ",
                "$(nworkers); parallel=<N> sets it, parallel=off runs the sequential form")
    else
        println("  workers at a time: parallel=$(_PARALLEL_ARG)")
    end
    _SHARD === nothing || println("  shard $(_SHARD.k)/$(_SHARD.n) of the suite files (pw_shards, the ",
                                  CUDA_TESTS_ACTIVE ? "cuda" : "cpu", " minutes): ", join(_SELECTED_FILES, ", "))
    println("  order (slowest first, measured ", CUDA_TESTS_ACTIVE ? "cuda" : "cpu", " minutes): ",
            join(("$(f) $(pw_minutes_of(_SUITE_MINUTES, f; cuda=CUDA_TESTS_ACTIVE))" for f in order), ", "))
    println("  a worker silent for ", _PW_IDLE_LIMIT, " s is stopped", _IDLE_LIMIT_ARG === nothing ? "" : " (idle_limit=)",
            ", and one running for ", _PW_WALL_LIMIT, " s")
    _KEEP_GOING && printstyled("  keep_going=true: a DIAGNOSTIC run, each worker past its red testsets; it is never a gate\n";
                               color=:yellow, bold=true)
    println("  run directory: ", run_dir)
    t0 = time()
    results = pw_run(items; slots=nworkers, idle_limit=_PW_IDLE_LIMIT, max_wall=_PW_WALL_LIMIT)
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
    printstyled("\n=== PARALLEL GATE SUMMARY: $(length(results)) workers, at most $(nworkers) at a time, wall $(_pw_minutes(wall)) ===\n";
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
    if _SHARD_REPORT !== nothing
        pw_write_shard_report(_SHARD_REPORT, _SHARD.k, _SHARD.n, _TEST_LANE, pw_suite_digest(@__DIR__, _SUITE_FILES),
                              parent_facts, results)
        println("  shard report written: ", _SHARD_REPORT)
    end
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
    pw_worker_housekeeping(_WORKER_PARENT)      # the kernel's SIGKILL stays for life; the group watch takes the children
    _PW_WORKER_COUNTS = pw_include(joinpath(_suite_dir(), _WORKER_FILE), _PW_WORKER; keep_going=_KEEP_GOING,
                                   bracket=_SUITE_BRACKET)
elseif _PARALLEL !== nothing
    _PW = _pw_parent_run()
else
    printstyled("\n=== SEQUENTIAL: $(length(_SELECTED_FILES)) suite files in this process, one after another (parallel=off) ===\n";
                bold=true)
    for f in _SELECTED_FILES
        pw_include_sequential(joinpath(_suite_dir(), f); bracket=_SUITE_BRACKET)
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
if _SHARD !== nothing
    not_run = [f for f in _SUITE_FILES if !(f in _SELECTED_FILES)]
    printstyled("\n=== SHARD $(_SHARD.k)/$(_SHARD.n): $(length(not_run)) suite files NOT RUN here ===\n"; color=:yellow, bold=true)
    for f in not_run
        println("  run by another shard: ", f)
    end
    printstyled("A shard is one part of the full gate: the gate is every shard green and the join of\n" *
                "their reports (test/join_shard_reports.jl) green, as CI runs it.\n"; color=:yellow)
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

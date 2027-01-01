#=
The parallel gate's driver: every suite file of a run as a worker process of
its own, at most `slots` at a time (stage 1 of the parallel gate, 2026-12-05;
docs/design/testing_lanes.md, section 6; owner decision 2 of
docs/history/owner_decisions_2026_12_05.md). `test/runtests.jl` includes this
file in every mode, after `test/suite_structure.jl`, so the self-test in
`core.jl` drives these functions with synthetic workers on every run: the
failure paths below are the least-run code of the gate, and they run first.

Three parts, no dependency on Octopus (a plain `include`):

- WORKER. `pw_include(path, report)` includes a suite file as `include`
  does, each testset UNIT -- a top-level `@testset`, a lane-gated
  `if _lane_gate("...")` block, or any other top-level block that runs a
  `@testset` (an `if CUDA_TESTS_ACTIVE` block, a `for` over backends;
  `pw_testset_unit`) -- made three top-level statements: a `start` line in
  the worker's REPORT, the unit itself, evaluated exactly as `include`
  evaluates it, and its outcome line: `done` with its pass/fail/error/broken
  counts, summed over every testset it runs at the top of the testset stack,
  `skip` (a lane gate that answered false), or `fail` (those sums with the
  counts of the `TestSetException` that stopped the file, which is rethrown,
  so a worker stops at its first red testset exactly as the sequential suite
  does). The unit is never put inside a `try` or a call: that would turn its
  assignments, definitions and `const`s from global to local (the 2026-12-05
  review, F1). Only each `@testset` call inside it is wrapped, in a counting
  call, and a lane gate's condition, in a call recording its answer. Every
  top-level expression is counted, and the count is written when the file
  ends (`file-complete`). The report is a file of tab-separated, escaped
  fields, one event per line, flushed as written: a worker that dies leaves
  everything up to its death on disk, and nothing travels through a merged
  stdout ("A launcher's merged stdout is not a data channel",
  docs/experiences.md). The worker also records the facts of its process
  (`pw_process_facts`) for the parent to hold equal to its own, and runs a
  housekeeping task (`pw_worker_housekeeping`): its output flushed every
  few seconds, its group stopped if its parent dies. The kernel watches the
  parent for it the whole life (`pw_worker_parent_watch`, SIGKILL; from
  before its package loads, which do not yield to that task), and after the
  loads a shell process stops the worker's group, its children, once the
  parent is gone (`_pw_start_group_watch`).
- PARENT. `pw_run(items; slots, idle_limit, max_wall)` starts the workers in
  the order given (the caller orders them slowest first), each in a process
  group of its own (`detach = true`) with its own directory (log, report,
  and the `TMPDIR` the caller's command sets), watches each worker's report
  and log for progress, and stops a worker whose files have not moved for
  `idle_limit` seconds or that has run for `max_wall`: SIGTERM to its whole
  group, SIGKILL after `grace`. What a worker leaves in its group when it
  ends is stopped the same way and reported. An interrupted or exiting
  parent takes its live workers' groups down with it, SIGTERM first. One
  `PWResult` per item, in item order.
- ACCOUNTING. `pw_verdict(result)`: `:ok`, `:failed` (non-zero exit),
  `:crashed` (a signal the driver did not send), `:hung` (stopped by the
  driver), `:missing` (never started, or exited 0 without a complete
  report). `pw_exactly_once(expected, results; lane_full, totals)`: every
  testset unit of every file the run selected is reported exactly once, by
  the worker of its own file, under its own title and kind, nothing else is,
  and a file that ended evaluated every one of its top-level expressions.
  Exactly once is a property of the top-level expressions: a testset inside
  a block may run zero times (no device) or several (a loop), so it is
  counted into its block, and the log comparison (`test/compare_gate_logs.jl`)
  holds the printed rows of two runs equal one by one.
- STAGE 2 (2026-12-05). The BRACKET (`pw_bracket`): the process-wide state
  `test/runtests.jl` names (Octopus's global counter RNG and `Random`'s
  default RNG, audit lead U33-5) saved before every testset unit and
  restored after it, in the sequential form (`pw_include_sequential`) and in
  a worker alike. The ORDER: workers start slowest first by the measured
  minutes of `test/suite_minutes.tsv` (`pw_read_minutes`, `pw_order`). The
  SHARDS of CI's parallel jobs (`pw_shards`, a deterministic split of the
  suite files by those minutes), each shard's REPORT
  (`pw_write_shard_report`), and the JOIN of every shard's report
  (`pw_join_shards`, run by `test/join_shard_reports.jl` in CI's last job):
  exactly-once across the shards, under one suite digest and one set of
  settings.
=#

isdefined(@__MODULE__, :suite_units) ||
    error("include test/suite_structure.jl before test/parallel_driver.jl")

using Test
using SHA            # the shard reports' suite digest (a standard library; Octopus depends on it too)

# ---- the report: one event per line, tab-separated, every field escaped ----

const _PW_EVENTS = ("worker", "fact", "tmpdir", "start", "done", "skip", "fail", "file-complete", "lane-skip", "complete",
                     "shard", "shard-fact", "shard-worker")

"""
    pw_write(io, event, fields...)

One report line: the event, then the fields, each `escape_string`ed (so no
field carries a raw tab or newline), tab-separated, flushed at once.
"""
function pw_write(io::IO, event::AbstractString, fields...)
    event in _PW_EVENTS || error("unknown report event $(repr(event))")
    println(io, join((escape_string(string(x)) for x in (event, fields...)), '\t'))
    flush(io)
    return nothing
end

"""
    pw_read_report(path) -> Vector{Vector{String}}

A report's lines, each split at its tabs and unescaped. A last line without
its newline (a write cut short by a killed worker), or a line whose fields do
not unescape, is kept with the event `"torn"` and its raw text, so a reader
counts it rather than skipping it. A missing file is an empty report.
"""
function pw_read_report(path::AbstractString)
    isfile(path) || return Vector{Vector{String}}()
    text = read(path, String)
    raw = split(text, '\n')        # a final newline leaves "" last; a cut line is last otherwise
    complete = raw[1:end-1]
    cut = endswith(text, '\n') || isempty(text) ? nothing : raw[end]
    out = Vector{Vector{String}}()
    for l in complete
        isempty(l) && continue
        fields = try
            [unescape_string(f) for f in split(l, '\t')]
        catch
            ["torn", String(l)]
        end
        push!(out, fields)
    end
    cut === nothing || push!(out, ["torn", String(cut)])
    return out
end

# ---- worker side ----

"""
    pw_process_facts() -> Vector{Pair{String,String}}

What a worker must share with its parent, as strings in a fixed order: the
julia binary and version, every integer field of `Base.JLOptions` (bounds
checks, deprecation and overwrite warnings, inlining, optimisation and debug
levels, coverage, the thread pools...) with the image and CPU target it
loaded, the thread layout, the load and depot paths, the active project and
the working directory. Everything is compared, so a future option that
changes a test's meaning is held equal by default rather than forgotten.
`TMPDIR` is not a fact: it differs by design (`"tmpdir"` lines).
"""
function pw_process_facts()
    o = Base.JLOptions()
    facts = Pair{String,String}["julia" => joinpath(Sys.BINDIR, Base.julia_exename()),
                                "VERSION" => string(VERSION)]
    for f in fieldnames(Base.JLOptions)
        v = getfield(o, f)
        if v isa Integer
            push!(facts, "JLOptions.$(f)" => string(v))
        elseif v isa Ptr{UInt8} && f in (:image_file, :cpu_target, :julia_bindir, :julia_bin, :project)
            push!(facts, "JLOptions.$(f)" => v == C_NULL ? "" : unsafe_string(v))
        end
    end
    push!(facts, "threads" => "$(Threads.nthreads(:default)),$(Threads.nthreads(:interactive))")
    push!(facts, "LOAD_PATH" => join(LOAD_PATH, ":"))
    push!(facts, "DEPOT_PATH" => join(DEPOT_PATH, ":"))
    push!(facts, "active_project" => string(Base.active_project()))
    push!(facts, "pwd" => pwd())
    return facts
end

mutable struct PWReport
    io::IOStream
    file::String
    k::Int                 # the open unit: its position among the file's top-level expressions,
    kind::Symbol           # its kind and title (`suite_units`'s)
    title::String
    open::Bool
    gate::Any              # what a lane-gated unit's `_lane_gate` returned (`nothing` before it ran)
    t0::Float64
    acc::Vector{Int}       # the open unit's pass, fail, error, broken, over its top-level testsets
    ran::Int               # the testsets the open unit has run to the end at the top of the stack
    red::Int               # the open unit's red testsets a keep-going worker ran past
    failed::Int            # the file's units that ended red
end

"""
    pw_open_report(path, file, facts) -> PWReport

Create the worker's report: a `worker` line (the file, the pid), one `fact`
line per fact, and the `tmpdir` this process resolves.
"""
function pw_open_report(path::AbstractString, file::AbstractString, facts)
    io = open(path, "w")
    pw_write(io, "worker", file, getpid())
    for (k, v) in facts
        pw_write(io, "fact", k, v)
    end
    pw_write(io, "tmpdir", tempdir())
    return PWReport(io, String(file), 0, :none, "", false, nothing, time(), zeros(Int, 4), 0, 0, 0)
end

# The counts a top-level testset produced: a `DefaultTestSet` (its own and its
# children's), the vector a `@testset for` returns, else `nothing`.
function _pw_counts(v)
    if v isa Test.DefaultTestSet
        c = Test.get_test_counts(v)
        return (c.passes + c.cumulative_passes, c.fails + c.cumulative_fails,
                c.errors + c.cumulative_errors, c.broken + c.cumulative_broken)
    elseif v isa AbstractVector && !isempty(v) && all(x -> x isa Test.DefaultTestSet, v)
        return reduce((a, b) -> a .+ b, map(_pw_counts, v))
    end
    return nothing
end

function _pw_unit_start(rep::PWReport, k::Int, kind::Symbol, title::String)
    pw_write(rep.io, "start", rep.file, k, kind, title)
    rep.k, rep.kind, rep.title, rep.open, rep.gate = k, kind, title, true, nothing
    rep.t0 = time()
    fill!(rep.acc, 0)
    rep.ran = 0
    rep.red = 0
    return nothing
end

# What a lane-gated unit's gate returned, recorded as the unit runs: the
# unit's `skip` is the gate's answer, not a guess from what the block printed.
_pw_gate(rep::PWReport, open) = (rep.gate = open; open)

# A testset of the open unit ended: its counts join the unit's when it ran at
# the top of the testset stack (a `@testset` in a function the unit defines and
# another testset calls is counted inside that testset, not twice).
function _pw_add_counts(rep::PWReport, value)
    Test.get_testset_depth() == 0 || return value
    c = _pw_counts(value)
    if c !== nothing
        rep.acc .+= c
        rep.ran += 1
    end
    return value
end

# A keep-going worker's red testset at the top of the stack: its counts join
# the unit's, the unit will end red, and the file runs on. Anything else is
# not handled here (the caller rethrows).
function _pw_red_testset(rep::PWReport, err)
    (err isa Test.TestSetException && Test.get_testset_depth() == 0) || return false
    rep.acc .+= (err.pass, err.fail, err.error, err.broken)
    rep.red += 1
    return true
end

function _pw_unit_done(rep::PWReport)
    dt = round(time() - rep.t0; digits=2)
    if rep.red > 0
        pw_write(rep.io, "fail", rep.file, rep.k, rep.kind, rep.title, rep.acc..., dt, rep.ran)
        rep.failed += 1
    elseif rep.kind === :gated && rep.gate === false
        pw_write(rep.io, "skip", rep.file, rep.k, rep.kind, rep.title, 0, 0, 0, 0, dt, 0)
    else
        pw_write(rep.io, "done", rep.file, rep.k, rep.kind, rep.title, rep.acc..., dt, rep.ran)
    end
    rep.open = false
    return nothing
end

# The file stopped inside the open unit (its red testset's `TestSetException`,
# or any other error, wrapped by `include` in a `LoadError`). On the failure
# path, so it renders nothing: an error is recorded by type (docs/experiences.md,
# "Code that runs only on the failure path is the least-tested code").
function _pw_unit_failed(rep::PWReport, err)
    rep.open || return nothing
    rep.open = false
    rep.failed += 1
    e = err
    while e isa LoadError
        e = e.error
    end
    dt = round(time() - rep.t0; digits=2)
    if e isa Test.TestSetException
        pw_write(rep.io, "fail", rep.file, rep.k, rep.kind, rep.title,
                 (rep.acc .+ (e.pass, e.fail, e.error, e.broken))..., dt, rep.ran)
    else
        pw_write(rep.io, "fail", rep.file, rep.k, rep.kind, rep.title, rep.acc..., dt, rep.ran, "threw $(typeof(e))")
    end
    return nothing
end

# The `@testset` calls an expression holds outside any other `@testset` call,
# quoted code left alone (it is data). `pw_testset_unit` asks whether there is
# one; the worker wraps each in a counting call -- a call argument, which opens
# no scope -- and, keep going, in a `try` that records a red one and runs on.
_pw_is_testset_call(ex) = ex isa Expr && ex.head === :macrocall && ex.args[1] === Symbol("@testset")
_pw_holds_testset(ex) = _pw_is_testset_call(ex) ||
    (ex isa Expr && ex.head !== :quote && any(_pw_holds_testset, ex.args))
function _pw_wrap_testsets(ex, rep::PWReport, keep_going::Bool)
    if _pw_is_testset_call(ex)
        call = :($(_pw_add_counts)($rep, $ex))
        keep_going || return call
        return :(try
                     $call
                 catch _pw_err
                     $(_pw_red_testset)($rep, _pw_err) || rethrow()
                     nothing
                 end)
    end
    (ex isa Expr && ex.head !== :quote) || return ex
    return Expr(ex.head, (_pw_wrap_testsets(a, rep, keep_going) for a in ex.args)...)
end

"""
    pw_testset_unit(kind, ex) -> Bool

Whether a top-level expression of kind `kind` (`suite_units`'s, from
`_su_classify`) is a testset unit the worker brackets: a `@testset`, a
lane-gated block, or any other expression that runs a `@testset` at the top
of the testset stack. Definitions are not units: a `@testset` inside a
function body runs when the function is called, from a unit.
"""
pw_testset_unit(kind::Symbol, ex) = kind in (:testset, :gated) || (kind in (:block, :other) && _pw_holds_testset(ex))

# ---- the bracket: process-wide state restored after every testset unit ----

"""
    pw_bracket(save, restore) -> NamedTuple

The pair of functions the driver runs around every testset unit, in the
sequential form (`pw_include_sequential`) and in a worker (`pw_include`)
alike: `save()` before the unit, `restore(saved)` after it, so that the
process-wide state they name is the same at the start of every unit whatever
ran before it, in any order and in any grouping of units into files and
workers (the suite's RNG save and restore, audit lead U33-5; `test/runtests.jl`
names the state). A unit that stops its file is not restored: its file, and in
the sequential form the run, ends there.
"""
pw_bracket(save, restore) = (save=save, restore=restore)

# The states saved by the bracket, a stack (a unit's own `include` of a suite
# file would nest; none does today).
const _PW_BRACKET_SAVED = Any[]

# A unit as the statements that save, run and restore: top-level statements
# side by side, so the unit is evaluated exactly as `include` evaluates it.
_pw_bracketed(unit, ::Nothing) = (unit,)
_pw_bracketed(unit, b) = (:(push!($(_PW_BRACKET_SAVED), $(b.save)())), unit,
                          :($(b.restore)(pop!($(_PW_BRACKET_SAVED)))))

"""
    pw_include_sequential(path; into = Main, bracket = nothing) -> expressions

Include the suite file at `path` into `into` exactly as `include` does, each
testset unit (`pw_testset_unit`) bracketed by `bracket`'s save and restore
statements and nothing else: no report, no counting call, no wrapper. The
sequential form's include, the reference the parallel form is held equal to.
Returns the number of top-level expressions evaluated.
"""
function pw_include_sequential(path::AbstractString; into::Module=Main, bracket=nothing)
    k = Ref(0)
    Base.include(into, path) do ex
        k[] += 1
        kind, _ = _su_classify(ex)
        (bracket === nothing || !pw_testset_unit(kind, ex)) && return ex
        return Expr(:toplevel, _pw_bracketed(ex, bracket)...)
    end
    return k[]
end

"""
    pw_include(path, rep; into = Main, keep_going = false) -> (expressions, red units)

Include the suite file at `path` into `into` as `include` does. A testset unit
becomes three top-level statements -- its `start` line, the unit itself, its
outcome line -- so the unit is evaluated exactly as `include` evaluates it (its
own scope, its globals, its definitions, a `return` in it), with only each
`@testset` call inside it wrapped in a counting call, and a lane gate's
condition in a call that records its answer. A unit that stops the file is
recorded from the `LoadError` `include` throws, and the error is rethrown, so a
worker stops at its first red testset as the sequential suite does. Returns the
number of top-level expressions evaluated, which `suite_units` counts the same
way (it and `include` both walk `Meta.parseall`'s top level), written on a
`file-complete` line, and the number of units that ended red. With
`keep_going`, a red testset at the top of the stack is recorded and the file
runs on: a diagnostic that names every red unit of a file in one run (the
caller must still end the process red); any other error still stops the file.
With `bracket` (`pw_bracket`'s pair), the unit is also preceded by a statement
saving the process-wide state the pair names and followed by one restoring it,
as `pw_include_sequential` does for the sequential form.
"""
function pw_include(path::AbstractString, rep::PWReport; into::Module=Main, keep_going::Bool=false,
                    bracket=nothing)
    k = Ref(0)
    try
        Base.include(into, path) do ex
            k[] += 1
            kind, title = _su_classify(ex)
            pw_testset_unit(kind, ex) || return ex
            unit = _pw_wrap_testsets(ex, rep, keep_going)
            if kind === :gated
                unit = Expr(:if, :($(_pw_gate)($rep, $(unit.args[1]))), unit.args[2:end]...)
            end
            return Expr(:toplevel,
                        :($(_pw_unit_start)($rep, $(k[]), $(QuoteNode(kind)), $title)),
                        _pw_bracketed(unit, bracket)...,
                        :($(_pw_unit_done)($rep)))
        end
    catch err
        _pw_unit_failed(rep, err)
        rethrow()
    end
    pw_write(rep.io, "file-complete", rep.file, k[])
    return (k[], rep.failed)
end

"""
    pw_worker_housekeeping(parent; interval = 5.0) -> Task

A worker's background task: every `interval` seconds it flushes `stdout` and
`stderr` (block-buffered to the log file, so without it a crash loses what the
worker printed last and the log does not move while the worker prints), and
when its parent is gone -- its parent process id is no longer `parent`, the
parent having died without stopping it (SIGKILL, SIGHUP, a crash) -- it stops
its own process group, SIGTERM, then SIGKILL one interval later. On the
interactive thread when there is one, so a busy main task cannot hold it up.
The task is the watch off Linux; on Linux the kernel's (`pw_worker_parent_watch`)
stops the worker first, and its timer fires only when the main task yields.

Called after the package loads, on Linux it also starts the group watch
(`_pw_start_group_watch`): a shell process in a session of its own that, once
the parent is gone, sends SIGKILL to the worker's process group, where the
children it starts run (the suite starts none in a group of its own outside
the driver's self-test). The kernel's SIGKILL takes only the worker; the group
watch takes its children, with no Julia code in the path. An MPI launch's
`mpiexec` is in the group; MPICH's hydra starts its proxy and the ranks in
sessions of their own and its proxy SIGKILLs them once `mpiexec` dies (within
a second, ranks that ignore SIGTERM included: measured, plan step 5b's review
lead R2-1); a launcher that does not is not covered (the owner's answer of 2026-12-06 to plan step 4's question 10: the
watch for the worker's whole life, its children stopped with it). An exit hook
cannot do this: Julia reaches its exit hooks through the graceful exit a
SIGTERM starts, and that exit stalled before the hooks on this host under
load (plan step 5b; CI run 515 saw a worker outlive its parent by more than
30 s).
"""
function pw_worker_housekeeping(parent::Integer; interval::Real=5.0)
    p, dt = Int(parent), Float64(interval)
    _pw_start_group_watch(p)
    return Threads.nthreads(:interactive) > 0 ? Threads.@spawn(:interactive, _pw_housekeeping(p, dt)) :
                                                 Threads.@spawn(_pw_housekeeping(p, dt))
end
function _pw_housekeeping(parent::Int, interval::Float64)
    stopping = false
    while true
        sleep(interval)
        try
            flush(stdout)
            flush(stderr)
        catch
        end
        if ccall(:getppid, Cint, ()) != parent
            ccall(:kill, Cint, (Cint, Cint), 0, stopping ? Base.SIGKILL : Base.SIGTERM)
            stopping = true
        end
    end
end

# The group watch (Linux): `sh -c <this> group_watch <worker> <parent> <group>`. It reads
# /proc/<pid>/stat once a second, the fields after the command name's last ")" (a name
# may hold a space): the state (a zombie, Z or X, is gone) and the start time (field 22),
# taken at its own start for the worker and the parent, so a reused pid is not the same
# process. When either is gone it stops watching, and if the parent is gone it sends
# SIGKILL to the worker's process group (the kernel's SIGKILL has usually taken the
# worker already; its children remain in the group) and exits. A worker that ends with
# its parent alive leaves its children for the parent's leftover sweep. Plain POSIX sh
# (CI's /bin/sh is dash): read, set, case, kill, sleep; `kill -KILL -<group>` without
# `--`, which dash's kill takes for a process id; the pattern `*") "` quoted, which ksh93
# needs. The parent is read first, so a parent already gone takes the group at once.
const _PW_GROUP_WATCH_SH = raw"""
state_of() {
    [ -r "/proc/$1/stat" ] || return 1
    read -r line < "/proc/$1/stat" 2>/dev/null || return 1
    set -- ${line##*") "}
    case "$1" in Z|X|x) return 1 ;; esac
    start=${20}
    return 0
}
alive() { state_of "$1" && [ "$start" = "$2" ]; }
if ! state_of "$2"; then
    kill -KILL "-$3" 2>/dev/null
    exit 0
fi
parent_start=$start
state_of "$1" || exit 0
worker_start=$start
while alive "$1" "$worker_start" && alive "$2" "$parent_start"; do
    sleep 1
done
alive "$2" "$parent_start" || kill -KILL "-$3" 2>/dev/null
exit 0
"""
# Start the group watch of this worker (Linux; elsewhere nothing). Returns its process, or
# `nothing`. It runs in a session of its own (`detach`), so the parent's leftover sweep of
# the worker's group does not count it, and it outlives the worker by at most a second.
const _PW_GROUP_WATCH = Ref{Any}(nothing)     # this worker's group watch, for the driver's self-test
function _pw_start_group_watch(parent::Int)
    Sys.islinux() || return nothing
    group = Int(ccall(:getpgid, Cint, (Cint,), 0))
    cmd = `sh -c $(_PW_GROUP_WATCH_SH) group_watch $(getpid()) $(parent) $(group)`
    _PW_GROUP_WATCH[] = run(pipeline(detach(cmd); stdin=devnull, stdout=devnull, stderr=devnull); wait=false)
    return _PW_GROUP_WATCH[]
end

"""
    pw_worker_parent_watch(parent) -> Bool

A worker's first act, before its package loads: on Linux it asks the kernel to
send it SIGKILL when its parent dies (`prctl(PR_SET_PDEATHSIG)`), for the rest of
its life, then exits at once if `parent` is already gone (it may have died
before the request). The housekeeping task cannot do this during a load: its
timer fires only when the main task yields, and a package load does not
(measured 2026-12-06: a housekeeping task started before a main task that never
yields flushed nothing in 120 s and stopped nothing in 30 s after its parent
died; a worker still loading when its gate chain was stopped by hand ran its
whole load first, the stage 2 record, section 6). SIGKILL, not SIGTERM: Julia
answers a first SIGTERM with a graceful exit that its own signal listener says
can get stuck, and that waits up to 30 s for the main thread before it gives
up; a loading worker outlived its dead parent by more than 30 s on CI run 515
(2026-12-06, the driver's self-test), and on this host a spinning worker's
graceful exit stalled in a futex wait before its exit hooks (plan step 5b,
under load). The kernel's SIGKILL needs nothing from the process; the worker's
children, started after the loads, are the group watch's
(`pw_worker_housekeeping`). Returns whether the kernel was asked: `false` off
Linux, where a worker loading its packages notices a dead parent only when its
housekeeping starts after the load.
"""
function pw_worker_parent_watch(parent::Integer)
    asked = _pw_parent_death_signal(Base.SIGKILL)
    ccall(:getppid, Cint, ()) == parent || exit(1)
    return asked
end
# `prctl(PR_SET_PDEATHSIG, sig)` (PR_SET_PDEATHSIG = 1; sig 0 withdraws it); Linux only.
_pw_parent_death_signal(sig::Integer) =
    Sys.islinux() && (@ccall prctl(1::Cint; Culong(sig)::Culong)::Cint) == 0
# The signal the kernel will send this process when its parent dies, as the kernel
# holds it (`prctl(PR_GET_PDEATHSIG)`, 2): 0 for none; `nothing` off Linux.
function _pw_parent_death_signal_now()
    Sys.islinux() || return nothing
    sig = Ref{Cint}(-1)
    (@ccall prctl(2::Cint; sig::Ptr{Cint})::Cint) == 0 || return nothing
    return Int(sig[])
end

# ---- parent side ----

struct PWItem
    name::String     # the suite file this worker runs, e.g. "mpi.jl"
    cmd::Cmd         # the worker's command, its environment and directory set by the caller
    dir::String      # the worker's own directory: log.txt, report.tsv, tmp/
end

pw_log_path(it::PWItem) = joinpath(it.dir, "log.txt")
pw_report_path(it::PWItem) = joinpath(it.dir, "report.tsv")

mutable struct PWResult
    item::PWItem
    pid::Int
    started::Float64
    finished::Float64
    exitcode::Int
    termsignal::Int
    stopped::Bool               # the driver stopped it
    stop_reason::String         # "silence" (no progress for `idle_limit`) or "wall" (`max_wall`)
    idle_at_stop::Float64       # seconds without progress when it was stopped
    leftover::Bool              # processes were left in its group after it ended, and were stopped
    launch_error::String        # non-empty when the process could not be started
    report::Vector{Vector{String}}
end

# Live workers by pid, for the exit hook: a parent that ends (SIGTERM runs
# `atexit` hooks, not `finally` blocks, docs/experiences.md) takes their
# process groups down with it instead of leaving them to run on. A parent that
# dies without its hooks (SIGKILL, SIGHUP) is noticed by each worker's own
# housekeeping (`pw_worker_housekeeping`).
const _PW_LIVE = Dict{Int,Base.Process}()
const _PW_EXIT_HOOK = Ref(false)

function _pw_signal_group(p::Base.Process, sig::Integer)
    process_running(p) || return false      # never signal through a Process the driver has reaped
    return ccall(:kill, Cint, (Cint, Cint), -getpid(p), sig) == 0
end

# Whether any process is left in group `pgid` (zombies included).
_pw_group_alive(pgid::Integer) = ccall(:kill, Cint, (Cint, Cint), -pgid, 0) == 0

# Stop what is left in the group of a worker the driver has just reaped:
# SIGTERM, then SIGKILL after `grace`. Linux does not hand out a process id
# while it still names a process group, so while members are left the id is
# the worker's group and nobody else's. Returns whether anything was left.
function _pw_sweep_group(pgid::Integer; grace::Real)
    _pw_group_alive(pgid) || return false
    ccall(:kill, Cint, (Cint, Cint), -pgid, Base.SIGTERM)
    t = time()
    while _pw_group_alive(pgid) && time() - t < grace
        sleep(0.2)
    end
    _pw_group_alive(pgid) && ccall(:kill, Cint, (Cint, Cint), -pgid, Base.SIGKILL)
    return true
end

# Every live worker's group: SIGTERM (a launcher gets the chance to take down
# what it started), then SIGKILL after `grace`.
function _pw_stop_all_live(grace::Real=5.0)
    pids = collect(keys(_PW_LIVE))
    for pid in pids
        _pw_group_alive(pid) && ccall(:kill, Cint, (Cint, Cint), -pid, Base.SIGTERM)
    end
    t = time()
    while any(_pw_group_alive, pids) && time() - t < grace
        sleep(0.2)
    end
    for pid in pids
        _pw_group_alive(pid) && ccall(:kill, Cint, (Cint, Cint), -pid, Base.SIGKILL)
    end
    empty!(_PW_LIVE)
    return nothing
end

_pw_minutes(s) = string(round(s / 60; digits=1), " min")

# A progress line, flushed: under `Pkg.test` stdout is block-buffered, and a heartbeat
# that arrives with the run's end tells nobody anything while it runs.
_pw_say(io::IO, xs...) = (println(io, xs...); flush(io); nothing)

# The last file event of a worker: its report or its log, whichever moved last.
_pw_progress(it::PWItem, started) = max(started, isfile(pw_report_path(it)) ? mtime(pw_report_path(it)) : 0.0,
                                        isfile(pw_log_path(it)) ? mtime(pw_log_path(it)) : 0.0)

# A unit's name in messages: its title, or its position and kind when it has none.
_pw_unit_name(l) = isempty(l[5]) ? "unit $(l[3]) ($(l[4]))" : l[5]

# The unit a worker is in now: its last `start` line without an outcome after it.
function _pw_current_unit(lines)
    for l in Iterators.reverse(lines)
        l[1] in ("done", "skip", "fail", "file-complete", "complete") && return ""
        l[1] == "start" && length(l) >= 5 && return _pw_unit_name(l)
    end
    return ""
end

"""
    pw_run(items; slots, idle_limit, max_wall = Inf, poll = 5, grace = 30, heartbeat = 600, io = stdout) -> Vector{PWResult}

Run every item's command as a worker, at most `slots` at a time, in the
order given; see the file header. A worker is stopped when its log and
report have not moved for `idle_limit` seconds, or when it has run for
`max_wall` seconds (a hang that keeps printing); what it leaves in its
process group when it ends is stopped too. Progress lines go to `io`: a
worker's start and end, and every `heartbeat` seconds the workers still
running with the testset each is in.
"""
function pw_run(items::AbstractVector{PWItem}; slots::Integer, idle_limit::Real, max_wall::Real=Inf,
                poll::Real=5.0, grace::Real=30.0, heartbeat::Real=600.0, io::IO=stdout)
    slots >= 1 || error("pw_run: slots must be at least 1")
    allunique(it.name for it in items) || error("pw_run: two items share a name")
    if !_PW_EXIT_HOOK[]
        atexit(_pw_stop_all_live)
        _PW_EXIT_HOOK[] = true
    end
    queue = collect(items)
    done = Dict{String,PWResult}()
    active = Dict{String,Any}()                 # name => (process, result, log stream, time TERM was sent)
    t_run = time()
    last_beat = t_run
    stamp() = _pw_minutes(time() - t_run)
    try
        while !isempty(queue) || !isempty(active)
            while !isempty(queue) && length(active) < slots
                it = popfirst!(queue)
                mkpath(joinpath(it.dir, "tmp"))
                r = PWResult(it, 0, time(), NaN, -1, 0, false, "", 0.0, false, "", Vector{Vector{String}}())
                log = open(pw_log_path(it), "w")
                try
                    # A process group of its own, whatever the caller's command says, so
                    # that a stop reaches the worker's children (launchers, scripts) too.
                    p = run(pipeline(Cmd(it.cmd; detach=true); stdout=log, stderr=log); wait=false)
                    r.pid = getpid(p)
                    _PW_LIVE[r.pid] = p
                    active[it.name] = (p, r, log, NaN)
                    _pw_say(io, "PARALLEL GATE [", stamp(), "]: started ", it.name, " (pid ", r.pid, ")")
                catch err
                    close(log)
                    r.launch_error = string(typeof(err))
                    r.finished = time()
                    done[it.name] = r
                    _pw_say(io, "PARALLEL GATE [", stamp(), "]: COULD NOT START ", it.name, ": ", r.launch_error)
                end
            end
            for (name, (p, r, log, term_at)) in collect(active)
                if !process_running(p)
                    wait(p)
                    close(log)
                    delete!(_PW_LIVE, r.pid)
                    delete!(active, name)
                    r.leftover = _pw_sweep_group(r.pid; grace=grace)
                    r.leftover && _pw_say(io, "PARALLEL GATE [", stamp(), "]: ", name,
                                          " left processes in its process group: stopped them")
                    r.finished = time()
                    r.exitcode = p.exitcode
                    r.termsignal = p.termsignal
                    r.report = pw_read_report(pw_report_path(r.item))
                    done[name] = r
                    _pw_say(io, "PARALLEL GATE [", stamp(), "]: ", name, " ended: ", pw_verdict(r), " (",
                            r.termsignal == 0 ? "exit $(r.exitcode)" : "signal $(r.termsignal)", ") after ",
                            _pw_minutes(r.finished - r.started))
                elseif isnan(term_at)
                    idle = time() - _pw_progress(r.item, r.started)
                    wall = time() - r.started
                    if idle > idle_limit || wall > max_wall
                        r.stopped = true
                        r.stop_reason = idle > idle_limit ? "silence" : "wall"
                        r.idle_at_stop = idle
                        current = _pw_current_unit(pw_read_report(pw_report_path(r.item)))
                        _pw_say(io, "PARALLEL GATE [", stamp(), "]: ", name,
                                r.stop_reason == "silence" ? " made no progress for $(_pw_minutes(idle))" :
                                                             " ran past the wall limit of $(_pw_minutes(max_wall))",
                                isempty(current) ? "" : " inside \"$(current)\"",
                                ": stopping its process group (SIGTERM, then SIGKILL after ", grace, " s)")
                        _pw_signal_group(p, Base.SIGTERM)
                        active[name] = (p, r, log, time())
                    end
                elseif time() - term_at > grace
                    _pw_signal_group(p, Base.SIGKILL)
                end
            end
            if heartbeat > 0 && time() - last_beat >= heartbeat && !isempty(active)
                last_beat = time()
                for (name, (p, r, _, _)) in sort!(collect(active); by=first)
                    current = _pw_current_unit(pw_read_report(pw_report_path(r.item)))
                    _pw_say(io, "PARALLEL GATE [", stamp(), "]: running ", name, " for ",
                            _pw_minutes(time() - r.started), isempty(current) ? "" : ", in \"$(current)\"")
                end
                isempty(queue) || _pw_say(io, "PARALLEL GATE [", stamp(), "]: waiting: ",
                                          join((it.name for it in queue), ", "))
            end
            (isempty(queue) && isempty(active)) || sleep(poll)
        end
    catch
        _pw_stop_all_live()
        for (_, (_, _, log, _)) in active
            close(log)
        end
        rethrow()
    end
    return [done[it.name] for it in items]
end

# ---- accounting ----

"""
    pw_verdict(r) -> Symbol

`:missing` (never started, or exited 0 without its `worker` and `complete`
lines), `:hung` (stopped by the driver: no progress for the idle limit, or
past the wall limit), `:crashed` (ended by a signal the driver did not send),
`:failed` (non-zero exit), or `:ok`.
"""
function pw_verdict(r::PWResult)
    isempty(r.launch_error) || return :missing
    r.stopped && return :hung
    r.termsignal != 0 && return :crashed
    r.exitcode != 0 && return :failed
    events = Set(l[1] for l in r.report)
    ("worker" in events && "complete" in events) || return :missing
    return :ok
end

"""
    pw_expected_units(units_by_file) -> Vector

Every testset unit (`pw_testset_unit`) of the given files, as
`(file, k, kind, title)` with `k` the unit's position among the file's
top-level expressions, the number `pw_include` gives it.
"""
pw_expected_units(units_by_file) =
    [(file=f, k=k, kind=string(u.kind), title=u.name)
     for (f, units) in units_by_file for (k, u) in enumerate(units) if pw_testset_unit(u.kind, u.expr)]

"""
    pw_exactly_once(expected, results; lane_full) -> Vector{String}

The violations of the exactly-once rule, one line each, empty when every
expected unit has exactly one outcome line (`done`, `skip` or `fail`), from
the worker of its own file, with its own kind and title; a `skip` only for a
lane-gated unit outside the full lane; and no outcome line for a unit nobody
expected. A unit that never reported (its worker died, or stopped at an
earlier red testset) is `not run`. With `totals` (file => the parser's count
of its top-level expressions), a worker's `file-complete` count must equal
its file's, so every block and definition was evaluated too.
"""
function pw_exactly_once(expected, results; lane_full::Bool, totals=nothing)
    violations = String[]
    if totals !== nothing
        for r in results
            events = [l[1] for l in r.report]
            "complete" in events && !("file-complete" in events) &&
                push!(violations, "$(r.item.name): the worker completed without a file-complete line")
            for l in r.report
                l[1] == "file-complete" || continue
                n = length(l) >= 3 ? tryparse(Int, l[3]) : nothing
                want = get(totals, r.item.name, nothing)
                n == want || push!(violations, "$(r.item.name): the file ended after $(n === nothing ? "?" : n) " *
                                               "top-level expressions, the parser counts $(want === nothing ? "?" : want)")
            end
        end
    end
    seen = Dict{Tuple{String,Int},Vector{Tuple{String,Vector{String}}}}()
    for r in results, l in r.report
        l[1] in ("done", "skip", "fail") || continue
        k = length(l) >= 5 ? tryparse(Int, l[3]) : nothing
        if k === nothing
            push!(violations, "worker $(r.item.name): malformed outcome line $(repr(join(l, ' ')))")
            continue
        end
        push!(get!(seen, (l[2], k), Tuple{String,Vector{String}}[]), (r.item.name, l))
    end
    keys_expected = Set((e.file, e.k) for e in expected)
    for e in expected
        recs = get(seen, (e.file, e.k), Tuple{String,Vector{String}}[])
        label = "$(e.file) unit $(e.k) " * (isempty(e.title) ? "(a $(e.kind) with no literal title)" : repr(e.title))
        if isempty(recs)
            push!(violations, "not run: $(label)")
        elseif length(recs) > 1
            push!(violations, "reported $(length(recs)) times: $(label), by $(join(first.(recs), ", "))")
        else
            w, l = recs[1]
            w == e.file || push!(violations, "reported by the worker of $(w), not of $(e.file): $(label)")
            l[4] == e.kind || push!(violations, "reported as a $(l[4]) unit, parsed as $(e.kind): $(label)")
            l[5] == e.title || push!(violations, "reported under the title $(repr(l[5])): $(label)")
            l[1] == "skip" && (lane_full || e.kind != "gated") &&
                push!(violations, "skipped$(lane_full ? " in the full lane" : " though not lane-gated"): $(label)")
        end
    end
    for (key, recs) in seen
        key in keys_expected || push!(violations, "reported but not expected: $(key[1]) unit $(key[2]) " *
                                      "$(repr(recs[1][2][5])), by $(join(first.(recs), ", "))")
    end
    return sort!(violations)
end

"""
    pw_fact_mismatches(parent_facts, r) -> Vector{String}

Every repeated worker fact or fact that differs from the parent's or that one
of the two lacks: a worker that ran under other settings is a different run
("A configuration you set is not a configuration the code read").
"""
function pw_fact_mismatches(parent_facts, r::PWResult)
    worker = Dict{String,String}()
    parent = Dict{String,String}(parent_facts)
    out = String[]
    for l in r.report
        l[1] == "fact" && length(l) >= 3 || continue
        haskey(worker, l[2]) && push!(out, "duplicate worker fact $(l[2])")
        worker[l[2]] = l[3]
    end
    for k in sort!(collect(union(keys(worker), keys(parent))))
        a, b = get(parent, k, nothing), get(worker, k, nothing)
        a == b || push!(out, "$(k): parent $(a === nothing ? "(none)" : repr(a)), worker $(b === nothing ? "(none)" : repr(b))")
    end
    return out
end

"""
    pw_tmpdir(r) -> Union{String,Nothing}

The `TMPDIR` the worker resolved, from its report.
"""
function pw_tmpdir(r::PWResult)
    for l in r.report
        l[1] == "tmpdir" && length(l) >= 2 && return l[2]
    end
    return nothing
end

"""
    pw_outcomes(r) -> NamedTuple

The worker's outcome lines summed: units done, skipped and failed, the
pass/fail/error/broken counts, the unit it was in when its report ended
without an outcome (`open`, `""` when there is none) and every unit that
ended red (`red`, joined by "; ", `""` when none did).
"""
function pw_outcomes(r::PWResult)
    n = Dict("done" => 0, "skip" => 0, "fail" => 0)
    c = [0, 0, 0, 0]
    reds = String[]
    for l in r.report
        haskey(n, l[1]) || continue
        n[l[1]] += 1
        l[1] == "fail" && length(l) >= 5 && push!(reds, _pw_unit_name(l))
        for i in 1:4
            v = length(l) >= 5 + i ? tryparse(Int, l[5 + i]) : nothing
            v === nothing || (c[i] += v)
        end
    end
    return (done=n["done"], skip=n["skip"], fail=n["fail"], pass=c[1], failed=c[2], errored=c[3],
            broken=c[4], open=_pw_current_unit(r.report), red=join(reds, "; "))
end

# ---- the measured minutes, the order, the shards (stage 2) ----

"""
    pw_read_minutes(path) -> Dict{String,NamedTuple{(:cuda, :cpu)}}

The suite files' measured wall minutes as workers of the parallel gate, from
the table at `path` (`test/suite_minutes.tsv`): `#` lines are comments, every
other line is `file`, the minutes with CUDA active, the minutes without, tab
separated. A malformed line, a repeated file or a negative or non-finite
minute count is an error naming it. The table orders the workers (slowest
first) and balances CI's shards; it decides nothing a verdict depends on.
`test/suite_minutes.jl` rewrites it from gate logs.
"""
function pw_read_minutes(path::AbstractString)
    out = Dict{String,NamedTuple{(:cuda, :cpu),Tuple{Float64,Float64}}}()
    for (i, l) in enumerate(eachline(path))
        (isempty(strip(l)) || startswith(l, "#")) && continue
        f = split(l, '\t')
        bad() = error("$(path):$(i): want `file<TAB>cuda minutes<TAB>cpu minutes`, got $(repr(l))")
        length(f) == 3 || bad()
        a, b = tryparse(Float64, f[2]), tryparse(Float64, f[3])
        (a !== nothing && b !== nothing && isfinite(a) && isfinite(b) && a >= 0 && b >= 0) || bad()
        haskey(out, f[1]) && error("$(path):$(i): $(f[1]) appears twice")
        out[String(f[1])] = (cuda=a, cpu=b)
    end
    return out
end

"""
    pw_minutes_of(minutes, file; cuda) -> Float64

The file's measured minutes in the column the run's device selects; an error
naming the table when the file has none (the layout testset holds the table's
files equal to the suite's, so a new file cannot be ordered silently).
"""
pw_minutes_of(minutes, file::AbstractString; cuda::Bool) =
    haskey(minutes, file) ? (cuda ? minutes[file].cuda : minutes[file].cpu) :
    error("$(file) has no measured minutes: add `$(file)<TAB><cuda minutes><TAB><cpu minutes>` to test/suite_minutes.tsv " *
          "(an estimate until a gate measures it; test/suite_minutes.jl rewrites the table from gate logs)")

"""
    pw_order(files, minutes; cuda) -> Vector{String}

`files` slowest first by their measured minutes, the name breaking ties: the
order the parent starts its workers in.
"""
pw_order(files, minutes; cuda::Bool) =
    sort(collect(String, files); by=f -> (-pw_minutes_of(minutes, f; cuda=cuda), f))

"""
    pw_shards(files, minutes, n; cuda) -> Vector{Vector{String}}

`files` split into `n` shards for CI's parallel jobs, a deterministic function
of its arguments: longest first (`pw_order`), each file to the shard with the
least measured minutes so far, the lowest index breaking ties. Every file is
in exactly one shard; a shard may be empty when there are more shards than
files. Shard `k` of a run is `pw_shards(...)[k]`, and the job that joins the
shards' reports recomputes the split to check each ran its own files.
"""
function pw_shards(files, minutes, n::Integer; cuda::Bool)
    n >= 1 || error("pw_shards: at least one shard, got $(n)")
    shards = [String[] for _ in 1:n]
    load = zeros(n)
    for f in pw_order(files, minutes; cuda=cuda)
        k = argmin(load)
        push!(shards[k], f)
        load[k] += pw_minutes_of(minutes, f; cuda=cuda)
    end
    return shards
end

"""
    pw_suite_files(common_path) -> Vector{String}

The suite's include list, `_SUITE_FILES`, read from `test/suite/common.jl`
through the parser without running the file (it needs Octopus): what the
shard join reads on a machine that does not load the package.
"""
function pw_suite_files(common_path::AbstractString)
    for u in suite_units(read(common_path, String); filename=common_path)
        u.kind === :def && u.name == "_SUITE_FILES" || continue
        ex = u.expr
        ex.head === :const && (ex = ex.args[1])
        rhs = ex.args[2]
        (rhs isa Expr && rhs.head === :vect && all(a -> a isa String, rhs.args)) ||
            error("$(common_path): _SUITE_FILES is not a literal vector of file names")
        return String.(rhs.args)
    end
    error("$(common_path): no _SUITE_FILES definition")
end

"""
    pw_suite_digest(test_dir, files) -> String

SHA-256 over the driver, the parser, `common.jl`, the minutes table and the
given suite files (name and content each, in that order): what a shard's
report records and the join recomputes, so every shard is shown to have run
the same suite as the checkout that joins them. The package's own code is
not in it: the `commit` fact (`pw_commit`) names the checkout, and the join
holds every shard to the joining checkout's commit.
"""
function pw_suite_digest(test_dir::AbstractString, files)
    paths = vcat(joinpath(test_dir, "runtests.jl"), joinpath(test_dir, "parallel_driver.jl"),
                 joinpath(test_dir, "suite_structure.jl"), joinpath(test_dir, "suite_minutes.tsv"),
                 joinpath(test_dir, "suite", "common.jl"), [joinpath(test_dir, "suite", f) for f in files])
    ctx = SHA.SHA256_CTX()
    for p in paths
        SHA.update!(ctx, Vector{UInt8}(relpath(p, test_dir) * "\0"))
        SHA.update!(ctx, read(p))
        SHA.update!(ctx, UInt8[0])
    end
    return bytes2hex(SHA.digest!(ctx))
end

# The facts every shard of one CI run must share: not the paths (each job's
# test environment lives in a temporary directory of its own), but the Julia
# version, every integer field of `Base.JLOptions`, the threads, the device,
# the commit and the test environment's manifest (each shard job resolves the
# test-only dependencies on its own: the stage 2 review's M1).

"""
    pw_commit(dir) -> String

The commit checked out at `dir` (`git rev-parse HEAD`), or `"unknown"` when
there is no git or no repository: a fact of every process of a run.
"""
pw_commit(dir::AbstractString) =
    try
        strip(read(pipeline(`git -C $(dir) rev-parse HEAD`; stderr=devnull), String))
    catch
        "unknown"
    end

"""
    pw_manifest_digest() -> String

SHA-256 of the active project's `Manifest.toml` (under `Pkg.test`, the test
environment's: every package version the run resolved), or `"none"`.
"""
pw_manifest_digest() = let m = joinpath(dirname(string(Base.active_project())), "Manifest.toml")
    isfile(m) ? bytes2hex(SHA.sha256(read(m))) : "none"
end
pw_stable_fact(k::AbstractString) =
    k in ("VERSION", "threads", "CUDA_TESTS_ACTIVE", "commit", "test_manifest_sha256") || startswith(k, "JLOptions.") &&
    !(k in ("JLOptions.image_file", "JLOptions.julia_bindir", "JLOptions.julia_bin", "JLOptions.project"))

"""
    pw_write_shard_report(path, k, n, lane, digest, facts, results; keep_going=false)

A shard's report for the join: a `shard` line (`k`, `n`, the lane, the
digest), the parent's facts (`shard-fact`), then per worker a `shard-worker`
line (the file, its verdict, its wall seconds) followed by its own report's
lines as the worker wrote them. Diagnostic runs mark their lane so even
an entirely successful diagnostic cannot certify a full gate at the join.
"""
function pw_write_shard_report(path::AbstractString, k::Integer, n::Integer, lane::AbstractString,
                               digest::AbstractString, facts, results; keep_going::Bool=false)
    mkpath(dirname(abspath(path)))
    open(path, "w") do io
        pw_write(io, "shard", k, n, keep_going ? "diagnostic-$(lane)" : lane, digest)
        for (a, b) in facts
            pw_write(io, "shard-fact", a, b)
        end
        for r in results
            pw_write(io, "shard-worker", r.item.name, pw_verdict(r), round(r.finished - r.started; digits=1))
            for l in r.report
                println(io, join((escape_string(x) for x in l), '\t'))
            end
        end
    end
    return path
end

"""
    pw_read_shard_report(path) -> NamedTuple

Read a single leading `shard` header, then the parent facts and workers.
Each worker carries its own lines in `report`. A missing report or
an error in the shard structure clears the identity (`k`, `n`, `lane`, `digest` are `nothing`).
Keep format errors for the join, even if a valid header follows.
"""
function pw_read_shard_report(path::AbstractString)
    lines = pw_read_report(path)
    errors = String[]
    k = n = lane = digest = nothing
    facts = Pair{String,String}[]
    workers = NamedTuple{(:file, :verdict, :seconds, :report),Tuple{String,String,Float64,Vector{Vector{String}}}}[]
    seen_header = false
    for (i, l) in enumerate(lines)
        if l[1] == "shard"
            if seen_header
                push!(errors, "duplicate shard header")
            elseif i != 1 || length(l) != 5
                push!(errors, "expected a leading five-field shard header")
            else
                k, n, lane, digest = tryparse(Int, l[2]), tryparse(Int, l[3]), l[4], l[5]
                (k === nothing || n === nothing) && push!(errors, "invalid shard number or count")
            end
            seen_header = true
        elseif l[1] == "torn"
            push!(errors, "torn record in shard report")
        elseif l[1] == "shard-fact"
            if length(l) == 3 && isempty(workers)
                push!(facts, l[2] => l[3])
            else
                push!(errors, "malformed or misplaced shard fact")
            end
        elseif l[1] == "shard-worker"
            if length(l) != 4
                push!(errors, "malformed shard worker")
                continue
            end
            push!(workers, (file=l[2], verdict=l[3], seconds=something(tryparse(Float64, l[4]), NaN),
                            report=Vector{String}[]))
        elseif isempty(workers)
            push!(errors, "unexpected record before first shard worker")
        else
            push!(workers[end].report, l)
        end
    end
    seen_header || push!(errors, "missing shard header")
    allunique(first, facts) || push!(errors, "duplicate shard fact")
    if !isempty(errors)
        k = n = lane = digest = nothing
    end
    return (; k, n, lane, digest, facts, workers, errors)
end

"""
    pw_join_shards(reports, n; suite_files, expected, totals, minutes, digest, commit = "unknown") -> Vector{String}

The violations of one CI run's shards taken together, empty when the run is
the full gate split `n` ways: exactly `n` reports, shard `1` to `n` each once,
all of the full lane, every one recording `digest` (the joining checkout's
suite) and the same stable facts (`pw_stable_fact`); shard `k` ran exactly the
files `pw_shards` gives it (on the device its facts name); the commit each
recorded is `commit` (when this checkout knows its own); every worker ended
`ok` under its shard's facts; and every testset unit of every suite file was
reported exactly once, by the worker of its file, every file evaluating all
its top-level expressions (`pw_exactly_once` over the workers of every shard).
"""
function pw_join_shards(reports, n::Integer; suite_files, expected, totals, minutes, digest, commit="unknown")
    v = String[]
    length(reports) == n || push!(v, "$(length(reports)) shard reports, want $(n)")
    ks = [r.k for r in reports]
    for k in 1:n
        c = count(==(k), ks)
        c == 1 || push!(v, "shard $(k)/$(n): $(c) reports")
    end
    for (i, r) in enumerate(reports)
        append!(v, ("report $(i): $(err)" for err in r.errors))
        label = "shard $(r.k === nothing ? "?" : r.k)/$(r.n === nothing ? "?" : r.n)"
        r.n == n || push!(v, "$(label): reports $(r.n === nothing ? "no" : r.n) shards, want $(n)")
        r.lane == "full" || push!(v, "$(label): lane $(repr(r.lane)), the gate is the full lane")
        r.digest == digest || push!(v, "$(label): ran another suite (digest $(r.digest), this checkout's $(digest))")
        rc = get(Dict(r.facts), "commit", "unknown")
        commit == "unknown" || rc == commit || push!(v, "$(label): ran commit $(rc), this checkout is $(commit)")
    end
    stable(r) = Dict(a => b for (a, b) in r.facts if pw_stable_fact(a))
    if !isempty(reports)
        ref = stable(reports[1])
        for r in reports[2:end]
            s = stable(r)
            for key in sort!(collect(union(keys(ref), keys(s))))
                get(ref, key, nothing) == get(s, key, nothing) ||
                    push!(v, "shard $(r.k) differs from shard $(reports[1].k) in $(key): $(repr(get(s, key, nothing))) against $(repr(get(ref, key, nothing)))")
            end
        end
    end
    results = PWResult[]
    for r in reports
        r.k isa Int && r.n == n && 1 <= r.k <= n || continue
        cuda = get(Dict(r.facts), "CUDA_TESTS_ACTIVE", "false") == "true"
        want = pw_shards(suite_files, minutes, n; cuda=cuda)[r.k]
        ran = [w.file for w in r.workers]
        sort(ran) == sort(want) || push!(v, "shard $(r.k)/$(n) ran $(join(sort(ran), ", ")), its share is $(join(sort(want), ", "))")
        for w in r.workers
            w.verdict == "ok" || push!(v, "shard $(r.k)/$(n): $(w.file) ended $(w.verdict)")
            res = PWResult(PWItem(w.file, `true`, ""), 0, 0.0, w.seconds, 0, 0, false, "", 0.0, false, "", w.report)
            mism = pw_fact_mismatches(r.facts, res)
            isempty(mism) || push!(v, "shard $(r.k)/$(n): $(w.file) ran under other settings than its shard: $(join(mism, "; "))")
            push!(results, res)
        end
    end
    append!(v, pw_exactly_once(expected, results; lane_full=true, totals=totals))
    return v
end

# ---- the bracket's blind spot, swept (stage 2 review, L1) ----

# The calls that move the state the bracket restores: Random's default RNG (a draw
# without an explicit generator, a reseed) and Octopus's global seed.
const _PW_RNG_CALLS = (:seed!, :set_global_rng!, :rand, :randn, :rand!, :randn!, :randexp, :shuffle, :shuffle!,
                       :randperm, :randcycle, :randsubseq)

# Walk a definition's signature without treating its name as a call.
# Julia evaluates argument types (including the receiver and keywords)
# and where bounds now. Defaults and return types run on invocation.
function _pw_signature_rng_calls!(acc, sig)
    sig isa Expr || return acc
    if sig.head === :where
        _pw_signature_rng_calls!(acc, sig.args[1])
        for bound in sig.args[2:end]
            _pw_rng_calls!(acc, bound)
        end
    elseif sig.head === :(::) && length(sig.args) == 2 && _su_signature_call(sig) !== nothing
        # f(x)::T wraps the method call. An unnamed argument ::T has
        # just one child, which can itself be a call such as typeof(rand()).
        _pw_signature_rng_calls!(acc, sig.args[1])
    elseif sig.head in (:call, :tuple, :parameters)
        for arg in sig.args
            _pw_signature_rng_calls!(acc, arg)
        end
    elseif sig.head in (:kw, :(=))  # named method and anonymous function defaults
        _pw_signature_rng_calls!(acc, sig.args[1])
    else
        _pw_rng_calls!(acc, sig)
    end
    return acc
end

# Whether a call's first argument names an explicit generator: a variable whose name
# says rng, or a generator's constructor. A heuristic, stated: `rand(Float64)` reads
# as global (its argument is a type, not an rng name); `rand(g)` with a generator
# bound to a name without "rng" in it reads as global too (a false alarm, loud).
_pw_explicit_rng(a) = (a isa Symbol && occursin("rng", lowercase(string(a)))) ||
    (a isa Expr && a.head === :call && a.args[1] in (:Xoshiro, :MersenneTwister, :StableRNG, :RandomDevice))

function _pw_rng_calls!(acc, ex; statement=true)
    ex isa Expr || return acc
    ex.head === :quote && return acc
    if statement
        ex.head in (:struct, :abstract, :primitive) && return acc
        if ex.head in (:function, :->, :macro) || (ex.head === :(=) && _su_signature_call(ex.args[1]) !== nothing)
            return _pw_signature_rng_calls!(acc, ex.args[1])
        end
    end
    if ex.head === :call
        f = ex.args[1]
        name = f isa Symbol ? f : (f isa Expr && f.head === :(.) && f.args[end] isa QuoteNode ? f.args[end].value : nothing)
        args = [a for a in ex.args[2:end] if !(a isa Expr && a.head === :parameters)]
        if name in _PW_RNG_CALLS && !(name !== :set_global_rng! && !isempty(args) && _pw_explicit_rng(args[1]))
            push!(acc, name)
        end
    end
    # A block can mix definitions and eager assignments. A function literal
    # stored in a binding is deferred, but one passed to a call can run now.
    nested = ex.head in (:block, :toplevel, :const, :global, :local, :(=), :if, :elseif, :let)
    for a in ex.args
        # @inline can wrap a method. Check each argument separately so a
        # trailing definition cannot hide a draw in an earlier argument.
        wrapped = ex.head === :macrocall && !Meta.isexpr(a, :->)
        _pw_rng_calls!(acc, a; statement=statement && (nested || wrapped))
    end
    return acc
end

"""
    pw_rng_escapes(units_by_file) -> Vector{String}

Report calls that can move RNG state when a file loads outside a testset
unit's bracket (`_PW_RNG_CALLS` without an explicit generator, or
`set_global_rng!`). A reseed here can reach every later unit. Check method
argument types and `where` bounds, skipping defaults, return types and bodies
of stored functions. This syntax heuristic skips type definitions and cannot
follow indirect calls or macro expansion. One line per statement, empty when
there is none.
"""
function pw_rng_escapes(units_by_file)
    out = String[]
    for (f, units) in sort!(collect(units_by_file); by=first), (k, u) in enumerate(units)
        pw_testset_unit(u.kind, u.expr) && continue
        hit = unique(_pw_rng_calls!(Symbol[], u.expr))
        isempty(hit) || push!(out, "$(f):$(u.first) (top-level statement $(k)) calls $(join(hit, ", ")) outside any testset unit")
    end
    return out
end

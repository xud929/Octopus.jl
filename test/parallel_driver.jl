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
  few seconds, its group stopped if its parent dies.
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
=#

isdefined(@__MODULE__, :suite_units) ||
    error("include test/suite_structure.jl before test/parallel_driver.jl")

using Test

# ---- the report: one event per line, tab-separated, every field escaped ----

const _PW_EVENTS = ("worker", "fact", "tmpdir", "start", "done", "skip", "fail", "file-complete", "lane-skip", "complete")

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
"""
function pw_include(path::AbstractString, rep::PWReport; into::Module=Main, keep_going::Bool=false)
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
                        unit,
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
"""
function pw_worker_housekeeping(parent::Integer; interval::Real=5.0)
    p, dt = Int(parent), Float64(interval)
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

# ---- parent side ----

struct PWItem
    name::String     # the suite file this worker runs, e.g. "legacy.jl"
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
        label = "$(e.file) unit $(e.k) $(repr(e.title))"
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

Every fact the worker recorded that differs from the parent's, or that one of
the two lacks: a worker that ran under other settings is a different run
("A configuration you set is not a configuration the code read").
"""
function pw_fact_mismatches(parent_facts, r::PWResult)
    worker = Dict{String,String}(l[2] => l[3] for l in r.report if l[1] == "fact" && length(l) >= 3)
    parent = Dict{String,String}(parent_facts)
    out = String[]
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

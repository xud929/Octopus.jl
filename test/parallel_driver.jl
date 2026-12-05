#=
The parallel gate's driver: every suite file of a run as a worker process of
its own, at most `slots` at a time (stage 1 of the parallel gate, 2026-12-05;
docs/design/testing_lanes.md, section 6; owner decision 2 of
docs/history/owner_decisions_2026_12_05.md). `test/runtests.jl` includes this
file in every mode, after `test/suite_structure.jl`, so the self-test in
`core.jl` drives these functions with synthetic workers on every run: the
failure paths below are the least-run code of the gate, and they run first.

Three parts, no dependency on Octopus (a plain `include`):

- WORKER. `pw_include(path, report)` includes a suite file exactly as
  `include` does, through a `mapexpr` that brackets each testset UNIT -- a
  top-level `@testset`, a lane-gated `if _lane_gate("...")` block, or any
  other top-level block that runs a `@testset` (an `if CUDA_TESTS_ACTIVE`
  block, a `for` over backends; `pw_testset_unit`) -- with a `start` line and
  an outcome line in the worker's REPORT: `done` with the unit's
  pass/fail/error/broken counts, summed over every testset the unit runs at
  the top of the testset stack, `skip` (a lane-gated block the lane skipped),
  or `fail` (those sums with the counts of the `TestSetException` that
  stopped it, which is rethrown, so a worker stops at its first red testset
  exactly as the sequential suite does). Every top-level expression is
  counted, and the count is written when the file ends (`file-complete`). The report is a
  file of tab-separated, escaped fields, one event per line, flushed as
  written: a worker that dies leaves everything up to its death on disk, and
  nothing travels through a merged stdout ("A launcher's merged stdout is not
  a data channel", docs/experiences.md). The worker also records the facts of
  its process (`pw_process_facts`) for the parent to hold equal to its own.
- PARENT. `pw_run(items; slots, idle_limit)` starts the workers in the order
  given (the caller orders them slowest first), each in a process group of
  its own (`detach = true`) with its own directory (log, report, and the
  `TMPDIR` the caller's command sets), watches each worker's report and log
  for progress, and stops a worker whose files have not moved for
  `idle_limit` seconds: SIGTERM to its whole group, SIGKILL after `grace`.
  An interrupted or exiting parent takes its live workers' groups down with
  it. One `PWResult` per item, in item order.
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

const _PW_EVENTS = ("worker", "fact", "tmpdir", "start", "done", "skip", "fail", "file-complete", "complete")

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
    t0::Float64
    acc::Vector{Int}      # the current unit's pass, fail, error, broken, summed over its testsets
    ran::Int              # the testsets the current unit has run to the end
    failed::Bool          # the current unit wrote its `fail` line (a keep-going worker runs on)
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
    return PWReport(io, String(file), time(), zeros(Int, 4), 0, false)
end

# The counts a top-level testset unit produced: a `DefaultTestSet` (its own
# and its children's), the vector a `@testset for` returns, else `nothing`.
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
    rep.t0 = time()
    fill!(rep.acc, 0)
    rep.ran = 0
    rep.failed = false
    return nothing
end

# A testset the unit ran at the top of the stack, ended: its counts join the unit's.
function _pw_add_counts(rep::PWReport, value)
    c = _pw_counts(value)
    if c !== nothing
        rep.acc .+= c
        rep.ran += 1
    end
    return value
end

function _pw_unit_done(rep::PWReport, k::Int, kind::Symbol, title::String, value)
    rep.failed && return value          # its `fail` line is its one outcome
    dt = round(time() - rep.t0; digits=2)
    if kind === :gated && value === nothing && rep.ran == 0
        pw_write(rep.io, "skip", rep.file, k, kind, title, 0, 0, 0, 0, dt)
    else
        pw_write(rep.io, "done", rep.file, k, kind, title, rep.acc..., dt, rep.ran)
    end
    return value
end

# On the failure path, so it renders nothing (an error whose rendering is not
# known to return is recorded by type, docs/experiences.md, "Code that runs
# only on the failure path is the least-tested code").
function _pw_unit_failed(rep::PWReport, k::Int, kind::Symbol, title::String, err)
    rep.failed = true
    dt = round(time() - rep.t0; digits=2)
    if err isa Test.TestSetException
        pw_write(rep.io, "fail", rep.file, k, kind, title, (rep.acc .+ (err.pass, err.fail, err.error, err.broken))...,
                 dt, rep.ran)
    else
        pw_write(rep.io, "fail", rep.file, k, kind, title, rep.acc..., dt, rep.ran, "threw $(typeof(err))")
    end
    return nothing
end

# The `@testset` calls an expression runs at the top of the testset stack:
# every one no other `@testset` call encloses, quoted code left alone (it is
# data). `pw_testset_unit` asks whether there is one; the worker wraps each so
# its counts join its unit's.
_pw_is_testset_call(ex) = ex isa Expr && ex.head === :macrocall && ex.args[1] === Symbol("@testset")
_pw_holds_testset(ex) = _pw_is_testset_call(ex) ||
    (ex isa Expr && ex.head !== :quote && any(_pw_holds_testset, ex.args))
function _pw_wrap_testsets(ex, rep::PWReport)
    _pw_is_testset_call(ex) && return :($(_pw_add_counts)($rep, $ex))
    (ex isa Expr && ex.head !== :quote) || return ex
    return Expr(ex.head, (_pw_wrap_testsets(a, rep) for a in ex.args)...)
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
    pw_include(path, rep; into = Main, keep_going = false) -> (expressions, failed)

Include the suite file at `path` into `into` as `include` does, each top-level
testset unit bracketed by report lines (see the file header); a unit that
throws is recorded and the exception rethrown. Returns the number of
top-level expressions evaluated, which `suite_units` counts the same way (it
and `include` both walk `Meta.parseall`'s top level), written on a
`file-complete` line, and the number of units that failed. With
`keep_going`, a unit's `TestSetException` is recorded and NOT rethrown, so
the file runs on past its red testsets: a diagnostic that names every red
unit of a file in one run (the caller must still end the process red); any
other exception still stops the file.
"""
function pw_include(path::AbstractString, rep::PWReport; into::Module=Main, keep_going::Bool=false)
    k = Ref(0)
    failed = Ref(0)
    on_fail = keep_going ? :(_pw_err isa $(Test.TestSetException) ? ($failed[] += 1; nothing) : rethrow()) :
                           :(($failed[] += 1; rethrow()))
    Base.include(into, path) do ex
        k[] += 1
        kind, title = _su_classify(ex)
        pw_testset_unit(kind, ex) || return ex
        n = k[]
        q = QuoteNode(kind)
        body = _pw_wrap_testsets(ex, rep)
        return :($(_pw_unit_done)($rep, $n, $q, $title,
                    ($(_pw_unit_start)($rep, $n, $q, $title);
                     try
                         $body
                     catch _pw_err
                         $(_pw_unit_failed)($rep, $n, $q, $title, _pw_err)
                         $on_fail
                     end)))
    end
    pw_write(rep.io, "file-complete", rep.file, k[])
    return (k[], failed[])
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
    stopped_idle::Bool          # the driver stopped it for making no progress
    idle_at_stop::Float64       # seconds without progress when it was stopped
    launch_error::String        # non-empty when the process could not be started
    report::Vector{Vector{String}}
end

# Live workers by pid, for the exit hook: a parent that dies (SIGTERM runs
# `atexit` hooks, not `finally` blocks, docs/experiences.md) takes their
# process groups down with it instead of leaving them to run on.
const _PW_LIVE = Dict{Int,Base.Process}()
const _PW_EXIT_HOOK = Ref(false)

function _pw_signal_group(p::Base.Process, sig::Integer)
    process_running(p) || return false      # never signal a group whose leader is gone: its id may be reused
    return ccall(:kill, Cint, (Cint, Cint), -getpid(p), sig) == 0
end

function _pw_kill_all_live()
    for p in values(_PW_LIVE)
        _pw_signal_group(p, Base.SIGKILL)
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

# The title a worker is in now: its last `start` line without an outcome after it.
function _pw_current_unit(lines)
    for l in Iterators.reverse(lines)
        l[1] in ("done", "skip", "fail", "file-complete", "complete") && return ""
        l[1] == "start" && length(l) >= 5 && return l[5]
    end
    return ""
end

"""
    pw_run(items; slots, idle_limit, poll = 5, grace = 30, heartbeat = 600, io = stdout) -> Vector{PWResult}

Run every item's command as a worker, at most `slots` at a time, in the
order given; see the file header. Progress lines go to `io`: a worker's
start and end, and every `heartbeat` seconds the workers still running with
the testset each is in.
"""
function pw_run(items::AbstractVector{PWItem}; slots::Integer, idle_limit::Real, poll::Real=5.0,
                grace::Real=30.0, heartbeat::Real=600.0, io::IO=stdout)
    slots >= 1 || error("pw_run: slots must be at least 1")
    allunique(it.name for it in items) || error("pw_run: two items share a name")
    if !_PW_EXIT_HOOK[]
        atexit(_pw_kill_all_live)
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
                r = PWResult(it, 0, time(), NaN, -1, 0, false, 0.0, "", Vector{Vector{String}}())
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
                    if idle > idle_limit
                        r.stopped_idle = true
                        r.idle_at_stop = idle
                        current = _pw_current_unit(pw_read_report(pw_report_path(r.item)))
                        _pw_say(io, "PARALLEL GATE [", stamp(), "]: ", name, " made no progress for ",
                                _pw_minutes(idle), isempty(current) ? "" : " inside \"$(current)\"",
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
        for (_, (p, r, log, _)) in active
            _pw_signal_group(p, Base.SIGKILL)
            delete!(_PW_LIVE, r.pid)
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
lines), `:hung` (stopped by the driver for making no progress), `:crashed`
(ended by a signal the driver did not send), `:failed` (non-zero exit), or
`:ok`.
"""
function pw_verdict(r::PWResult)
    isempty(r.launch_error) || return :missing
    r.stopped_idle && return :hung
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
        for r in results, l in r.report
            l[1] == "file-complete" || continue
            n = length(l) >= 3 ? tryparse(Int, l[3]) : nothing
            want = get(totals, r.item.name, nothing)
            n == want || push!(violations, "$(r.item.name): the file ended after $(n === nothing ? "?" : n) " *
                                           "top-level expressions, the parser counts $(want === nothing ? "?" : want)")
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
pass/fail/error/broken counts, the title of the unit it was in when its
report ended without an outcome (`open`, `""` when there is none) and of
the unit that failed (`red`, `""` when none did).
"""
function pw_outcomes(r::PWResult)
    n = Dict("done" => 0, "skip" => 0, "fail" => 0)
    c = [0, 0, 0, 0]
    red = ""
    for l in r.report
        haskey(n, l[1]) || continue
        n[l[1]] += 1
        l[1] == "fail" && length(l) >= 5 && (red = l[5])
        for i in 1:4
            v = length(l) >= 5 + i ? tryparse(Int, l[5 + i]) : nothing
            v === nothing || (c[i] += v)
        end
    end
    return (done=n["done"], skip=n["skip"], fail=n["fail"], pass=c[1], failed=c[2], errored=c[3],
            broken=c[4], open=_pw_current_unit(r.report), red=red)
end

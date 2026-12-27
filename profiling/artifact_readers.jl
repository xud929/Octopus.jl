#=
Eight independent readers during one file-backed run. From the checkout:
    julia --startup-file=no --project=. --threads=4 profiling/artifact_readers.jl [new-output-directory]

The parent tracks the same deterministic beam twice. During the second
run it signals each completed batch, continues tracking into the next
buffer and waits for all readers before the next flush. This permits a
direct comparison of separate opens of one flushed state. It tests
live readers between flushes, not atomicity across an HDF5 flush. Reader 1
also attempts a second write. Each child records its own measurements and
log. The parent checks all exits, measurements, the unflushed tail at
finalization and the control. A failed check exits nonzero.
=#
using Octopus
using SHA

const READERS = 8
const CAPACITY = 32
const BATCHES = 16
const TURNS = CAPACITY * BATCHES + 11
const LIMIT = 600
const CHANNEL = "beam"
const H = Octopus.HDF5

live(dir) = joinpath(dir, "live.h5")
control(dir) = joinpath(dir, "control.h5")
receipt(dir, id) = joinpath(dir, "reader-$id.tsv")
signal(dir, batch) = joinpath(dir, "flushed-$batch")
ack(dir, batch, id) = joinpath(dir, "read-$batch-$id")
digest(data) = bytes2hex(sha256(reinterpret(UInt8, vec(data))))

function wait_for(f, label)
    timedwait(f, LIMIT; pollint=0.02) == :ok || error("timed out waiting for $label")
end

function check_prefix(path, reference, n)
    # Check both public readers against an independently opened raw cursor
    # and every column of the control, including absolute turn numbers.
    rows = read(MomentOutput(path; name=CHANNEL))
    out = TaskOutput(path)
    turns = read(out, :moments; name=CHANNEL).turn
    ledger = only(read(out, :execution).current_turn)
    count, last_turn = H.h5open(path, "r") do h
        attrs = H.attributes(h["moments/$CHANNEL"])
        read(attrs["rows_valid"]), read(attrs["rows_valid_through_turn"])
    end
    @assert n == count == size(rows, 1) == length(turns)
    @assert turns == rows[:, 1] == collect(0:n-1)
    @assert last_turn == ledger == n-1
    @assert rows == reference[1:n, :]
    return (count, last_turn, ledger, digest(rows))
end

function reader(dir, id)
    reference = read(MomentOutput(control(dir); name=CHANNEL))
    path = live(dir)
    open(receipt(dir, id), "w") do io
        println(io, "batch\trows\tthrough\tledger\tsha256")
        for b in 1:BATCHES
            wait_for(() -> isfile(signal(dir, b)), "batch $b")
            @assert isfile(path * ".lock")
            if id == 1 && b == 1
                try
                    # The same acquisition the task uses, with refresh off.
                    other = RunArtifact(path; heartbeat=false)
                    Octopus.prepare_run_artifact!(other, String[], 0, 1)
                    Octopus.finalize_run_artifact!(other)
                    error("second writer acquired the live file")
                catch err
                    err isa ArgumentError && occursin("holds its lock $path.lock", err.msg) || rethrow()
                    println("second writer refused")
                end
            end
            row = check_prefix(path, reference, b * CAPACITY)
            println(io, join((b, row...), '\t'))
            flush(io)
            touch(ack(dir, b, id))
        end
    end
end

struct ReaderBarrier <: Octopus.AbstractBeamObserver
    dir::String
    children::Vector{Base.Process}
end
function Octopus.observe!(o::ReaderBarrier, ctx, rep)
    batch, buffered = divrem(ctx.turn + 1, CAPACITY)
    batch == 0 && return nothing
    buffered == 1 && touch(signal(o.dir, batch))
    if buffered == 8
        wait_for("readers of batch $batch") do
            for (id, child) in enumerate(o.children)
                isfile(ack(o.dir, batch, id)) && continue
                process_running(child) || error("reader $id exited before batch $batch")
                return false
            end
            return true
        end
    end
    return nothing
end

function track_file(path, hooks=())
    x = collect(range(1e-5, 2e-5; length=4096))
    rep = Phase6DRep(x, x .* 0.01, -x, x .* -0.02, zero(x), zero(x))
    line = (DriftSpec(L=0.125), ScheduledObserver(MomentObserver(; name=CHANNEL, orders=1)))
    task = TrackingTask(line; hooks, artifact=RunArtifact(path; capacity=CAPACITY))
    execute!(task, rep; turns=TURNS)
    return coordinate_arrays(rep)
end

function run_readers(dir)
    mkpath(dirname(dir))
    mkdir(dir)
    println("output=$dir julia=$VERSION threads=$(Threads.nthreads()) turns=$TURNS capacity=$CAPACITY")
    initial = track_file(control(dir))
    reference = read(MomentOutput(control(dir); name=CHANNEL))
    @assert size(reference, 1) == TURNS
    children = Base.Process[]
    try
        for id in 1:READERS
            cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(dirname(Base.active_project())) --threads=1 $(@__FILE__) $dir $id`
            open(joinpath(dir, "reader-$id.log"), "w") do io
                push!(children, run(pipeline(cmd; stdout=io, stderr=io); wait=false))
            end
        end
        path = live(dir)
        final = track_file(path, (ScheduledObserver(ReaderBarrier(dir, children)),))
        @assert final == initial
        @assert !ispath(path * ".lock")
        @assert read(TaskOutput(path), :moments) == read(TaskOutput(control(dir)), :moments)
        @assert check_prefix(path, reference, TURNS) == check_prefix(control(dir), reference, TURNS)
        expected = [join((b, b*CAPACITY, b*CAPACITY-1, b*CAPACITY-1,
                          digest(reference[1:b*CAPACITY, :])), '\t') for b in 1:BATCHES]
        for (id, child) in enumerate(children)
            verdict = Octopus._wait_or_kill(child, 60)
            verdict.ok || error("reader $id failed, exit $(child.exitcode) $(verdict.message)")
            @assert readlines(receipt(dir, id))[2:end] == expected
            println("reader=$id batches=$BATCHES exit=$(child.exitcode)")
        end
        @assert occursin("second writer refused", read(joinpath(dir, "reader-1.log"), String))
        println("READERS OK rows=$TURNS digest=$(digest(reference))")
    finally
        for child in children
            if process_running(child)
                stopped = Octopus._kill_and_wait(child)
                stopped.ended || @error "reader cleanup incomplete" stopped
            end
        end
    end
end

if length(ARGS) == 2
    reader(ARGS[1], parse(Int, ARGS[2]))
else
    length(ARGS) <= 1 || error("pass one fresh output directory")
    run_readers(isempty(ARGS) ? joinpath(pwd(), "result", "readers-$(time_ns())") : abspath(only(ARGS)))
end

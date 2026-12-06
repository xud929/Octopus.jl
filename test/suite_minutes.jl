#=
Rewrite `test/suite_minutes.tsv`, the suite files' wall minutes as workers of
the parallel gate (the order of the workers and the split into CI's shards;
no verdict depends on them), from the logs that measured them:

    julia --startup-file=no test/suite_minutes.jl [--cuda <log>] [--cpu <log>]

`--cuda` takes the log of a parallel run with CUDA active (its
"PARALLEL GATE [...]: <file> ended: ok ... after <m> min" lines; a worker
that did not end `ok` measures nothing, but in a keep-going diagnostic, whose
`failed` workers ran their whole files, those count too); `--cpu` takes either such a log of a
run without a device or the output of `test/join_shard_reports.jl` (its
"  minutes: <file> <m>" lines, or the text of its notice annotation, which the
public check-run API serves without a token: CI's shards).
A column not given keeps its values and its source line. Every suite file
must be measured by each log given (a file the log lacks is an error naming
it), and nothing else is written: the table always names exactly the suite
files, as the layout testset in test/runtests.jl requires.
=#
include(joinpath(@__DIR__, "suite_structure.jl"))
include(joinpath(@__DIR__, "parallel_driver.jl"))

# A worker's end in a parallel run's log (only `ok` ones: a failed or stopped
# worker's wall says nothing about its file), a join's "minutes:" line, and the
# join's notice annotation ("file m; file m; ..."); unanchored, so a log saved
# with timestamps in front of each line reads the same.
const _ENDED = r"PARALLEL GATE \[[0-9.]+ min\]: (\S+\.jl) ended: (ok|failed) \(.*\) after ([0-9.]+) min"
const _KEEP_GOING = "keep_going=true: a DIAGNOSTIC run"
const _JOINED = r"  minutes: (\S+\.jl) ([0-9.]+)\s*$"
const _NOTICE = r"Suite minutes per file \(shards of this run\)::(.*)$"

function measured_minutes(log)
    out = Dict{String,Float64}()
    # In a keep-going diagnostic a `failed` worker ran its whole file past its red
    # units, so its wall measures the file; elsewhere it stopped early and does not.
    keep_going = any(l -> occursin(_KEEP_GOING, l), eachline(log))
    for l in eachline(log)
        m = match(_NOTICE, l)
        if m !== nothing
            for p in eachmatch(r"(\S+\.jl) ([0-9.]+)", m[1])
                out[p[1]] = parse(Float64, p[2])
            end
            continue
        end
        m = match(_ENDED, l)
        if m !== nothing
            (m[2] == "ok" || keep_going) && (out[m[1]] = parse(Float64, m[3]))
            continue
        end
        m = match(_JOINED, l)
        m === nothing || (out[m[1]] = parse(Float64, m[2]))
    end
    return out
end

function main(args)
    opts = Dict{String,String}()
    i = 1
    while i <= length(args)
        args[i] in ("--cuda", "--cpu") && i < length(args) ||
            error("usage: julia --startup-file=no test/suite_minutes.jl [--cuda <log>] [--cpu <log>]")
        opts[args[i][3:end]] = args[i + 1]
        i += 2
    end
    isempty(opts) && error("nothing to do: give --cuda <log>, --cpu <log> or both")
    path = joinpath(@__DIR__, "suite_minutes.tsv")
    files = pw_suite_files(joinpath(@__DIR__, "suite", "common.jl"))
    old = isfile(path) ? pw_read_minutes(path) : Dict{String,NamedTuple{(:cuda, :cpu),Tuple{Float64,Float64}}}()
    old_source = Dict{String,String}()
    if isfile(path)
        for l in eachline(path)
            m = match(r"^# Source, (cuda|cpu): (.*)$", l)
            m === nothing || (old_source[m[1]] = m[2])
        end
    end
    cols = Dict{String,Dict{String,Float64}}()
    source = Dict{String,String}()
    for col in ("cuda", "cpu")
        if haskey(opts, col)
            meas = measured_minutes(opts[col])
            missing_files = setdiff(files, keys(meas))
            isempty(missing_files) || error("$(opts[col]) measures no time for: $(join(missing_files, ", "))")
            cols[col] = meas
            source[col] = "$(basename(opts[col])), read $(Dates_today())"
        else
            missing_files = setdiff(files, keys(old))
            isempty(missing_files) || error("the $(col) column is kept but has no time for: $(join(missing_files, ", ")); give --$(col)")
            cols[col] = Dict(f => getfield(old[f], Symbol(col)) for f in files)
            source[col] = get(old_source, col, "(kept; source not recorded)")
        end
    end
    open(path, "w") do io
        println(io, """
            # The suite files' wall minutes, each as a worker of the parallel gate
            # (test/parallel_driver.jl: pw_read_minutes, pw_order, pw_shards). They order
            # the workers, slowest first, and split the files into CI's shards; no verdict
            # depends on them. Columns: file, minutes with CUDA active, minutes without
            # (CPU only, as on CI). The layout testset in test/runtests.jl holds the files
            # equal to the suite's. Rewritten from gate logs by test/suite_minutes.jl.""")
        println(io, "# Source, cuda: ", source["cuda"])
        println(io, "# Source, cpu: ", source["cpu"])
        println(io, "# file\tcuda\tcpu")
        for f in files
            println(io, f, '\t', cols["cuda"][f], '\t', cols["cpu"][f])
        end
    end
    println("written: ", path, " (", length(files), " files)")
    return 0
end

# The date without loading Dates (a plain script): the system's `date`.
Dates_today() = strip(read(`date -u +%F`, String))

exit(main(ARGS))

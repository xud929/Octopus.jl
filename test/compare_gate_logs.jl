#=
Compare two gate logs testset by testset: the equivalence instrument of the
parallel gate (stage 1, 2026-12-05; docs/design/testing_lanes.md, section 6).

    julia --startup-file=no test/compare_gate_logs.jl <log A> <log B>

Reads every top-level "Test Summary:" block of each log -- the header line
names the columns (Pass, Fail, Error, Broken, Total, Time), the first row
under it is the testset that printed it, its title cut at the header's `|`
-- and holds the two logs equal:

- every top-level `@testset` and lane-gated block of the suite's files
  (`test/suite/*.jl`, through the parser, `test/suite_structure.jl`) prints
  exactly once in each log, under its title;
- every printed row is matched: the rows of the two logs, as a multiset of
  (title, pass, fail, error, broken), are equal. A testset a block runs
  zero times (no device), several times (a loop) or under an interpolated
  title is held to the same multiplicity and counts in the other log, which
  is all a parser can promise about it;
- the driver's own testsets (the layout tripwire, the image pin, the
  parallel accounting) are listed with their counts and left out, since a
  parallel run prints them once per process.

Exit 0 when everything above holds, 1 otherwise, with every difference
printed. It reads the logs only: it does not use the parallel driver's
reports, so it cannot share their blind spots, and it reads what the two
runs printed, which is what a gate's record quotes.
=#

include(joinpath(@__DIR__, "suite_structure.jl"))

const _DRIVER_TITLES = (
    "Suite files: the directory is the include list, titles and helpers are unique, and no file reaches for another file's helpers",
    "The run left every package image this process mapped in place",
    "Parallel gate: every worker ran its file to the end under this process's settings, and every testset ran exactly once",
)

strip_ansi(s) = replace(s, r"\e\[[0-9;]*m" => "")

"""
    summary_rows(path) -> Vector{NamedTuple}

The top-level rows of every Test Summary block of a log, as
`(title, pass, fail, error, broken, total)`. The row is the first line after
the header with a `|` in the header's column and numbers after it, before the
next header: a log that holds stdout and stderr together can carry stderr's
lines between the two (stdout is block-buffered, so a warning written while
the block was open lands between the header and its row, or inside the row
after its counts, or after its first count with the Total lost), while
stdout's own order is kept. Only the count columns are read; the time column
may be missing, and a lost Total is the sum of the four counts.
"""
function summary_rows(path)
    lines = [strip_ansi(l) for l in eachline(path)]
    rows = NamedTuple[]
    for (i, h) in enumerate(lines)
        startswith(h, "Test Summary:") && occursin('|', h) || continue
        bar = findfirst('|', h)
        cols = split(strip(h[nextind(h, bar):end]))
        for j in i+1:length(lines)
            row = lines[j]
            startswith(row, "Test Summary:") && break
            (length(row) >= bar && isvalid(row, bar) && row[bar] == '|') || continue
            # The count columns are every column but the last (Time); what follows
            # them is the time or, when stderr landed inside the row itself, the
            # start of that text. A warning can cut the row after all its counts
            # (the sequential gate of 2026-12-06: "|  100    100  ┌ Warning: ...")
            # or after its FIRST (the sequential gate of 0ed6280:
            # "|  100  ┌ Warning: ...", the Total lost): the row is read when its
            # leading counts cover every one of the header's Pass, Fail, Error
            # and Broken columns (they precede Total in Test's header), Total
            # then their sum, as Test computes it. Fewer counts, or a number
            # where the time belongs, is not a row. A cut INSIDE a number
            # ("|  10" then "0 ...") cannot be told from a smaller count: the
            # comparison of two logs names it as a difference, never hides it.
            ncount = length(cols) - 1
            nbasic = count(in(("Pass", "Fail", "Error", "Broken")), cols[1:max(ncount, 0)])
            all(in(("Pass", "Fail", "Error", "Broken")), cols[1:nbasic]) || continue
            nums = split(strip(row[nextind(row, bar):end]))
            m = something(findfirst(v -> tryparse(Int, v) === nothing, nums), length(nums) + 1) - 1
            m == ncount || (m == nbasic && 0 < m < length(nums)) || continue
            vals = Dict{String,Int}(c => parse(Int, v) for (c, v) in zip(cols[1:m], nums[1:m]))
            pass, fail, error, broken = (get(vals, c, 0) for c in ("Pass", "Fail", "Error", "Broken"))
            push!(rows, (title=String(rstrip(row[1:prevind(row, bar)])), pass=pass, fail=fail, error=error,
                         broken=broken, total=get(vals, "Total", pass + fail + error + broken)))
            break
        end
    end
    return rows
end

function main(args)
    length(args) == 2 || error("usage: julia --startup-file=no test/compare_gate_logs.jl <log A> <log B>")
    suite = joinpath(@__DIR__, "suite")
    top = Set{String}()
    for f in sort(readdir(suite)), u in suite_units(read(joinpath(suite, f), String); filename=f)
        u.kind in (:testset, :gated) && !isempty(u.name) && push!(top, u.name)
    end
    bad = String[]
    logs = Dict{String,Dict{String,Vector{NTuple{4,Int}}}}()
    for path in args
        rows = summary_rows(path)
        by = Dict{String,Vector{NTuple{4,Int}}}()
        for r in rows
            r.title in _DRIVER_TITLES && continue
            push!(get!(by, r.title, NTuple{4,Int}[]), (r.pass, r.fail, r.error, r.broken))
        end
        logs[path] = by
        println(path, ": ", length(rows), " top-level summary rows, ", length(by), " distinct suite titles")
        for t in _DRIVER_TITLES
            n = count(r -> r.title == t, rows)
            n == 0 || println("  driver testset, ", n, " row(s): ", t[1:min(end, 60)], " ...")
        end
        for t in sort(collect(top))
            n = length(get(by, t, []))
            n == 1 || push!(bad, "$(path): top-level title prints $(n) times: $(repr(t))")
        end
    end
    A, B = logs[args[1]], logs[args[2]]
    for t in sort(collect(union(keys(A), keys(B))))
        ca, cb = sort(get(A, t, NTuple{4,Int}[])), sort(get(B, t, NTuple{4,Int}[]))
        ca == cb || push!(bad, "rows differ for $(repr(t)): $(ca) against $(cb) (pass, fail, error, broken)")
    end
    total(by) = reduce((x, y) -> x .+ y, (c for v in values(by) for c in v); init=(0, 0, 0, 0))
    println("top-level suite titles: ", length(top), "; distinct printed titles compared: ",
            length(union(keys(A), keys(B))), "; rows: ", sum(length, values(A)), " against ", sum(length, values(B)))
    println("summed (pass, fail, error, broken): ", total(A), " against ", total(B))
    if isempty(bad)
        println("EQUIVALENT: every top-level testset printed once in each log, and the printed rows match one for one")
        return 0
    end
    println("DIFFERENCES (", length(bad), "):")
    foreach(l -> println("  ", l), bad)
    return 1
end

# Run as a program; included (the suite's check of `summary_rows`), it only defines.
if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end

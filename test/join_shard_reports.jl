#=
Join the reports of CI's shards into one verdict: the parallel full gate run
as n parallel jobs (stage 2 of the parallel gate, 2026-12-05;
docs/design/testing_lanes.md, section 6). Each job ran
`Pkg.test(test_args=["shard=<k>/<n>", "shard_report=<path>"])`, the k-th of n
shards of the suite files (`pw_shards`), and wrote its report; this script,
CI's last job, reads every report and holds them together
(`pw_join_shards`, test/parallel_driver.jl):

- exactly n reports, each with one header, shards 1 to n each once, all full lane;
- every shard ran this checkout's commit and suite (the digest of the driver,
  the parser, `common.jl`, the minutes table and every suite file) under the
  same stable settings (the Julia version, every integer `Base.JLOptions`
  field, the threads, the device, the test environment's manifest), and every
  worker under its shard's settings;
- shard k ran exactly the files `pw_shards` gives it, and each ended `ok`;
- every testset unit of every suite file was reported exactly once, by the
  worker of its own file, and every file evaluated all its top-level
  expressions.

A shard whose job died before it wrote its report is a missing report, red.
The join is half of CI's verdict: each shard job's own accounting testset
(its workers' settings and TMPDIRs, the files unchanged on disk, the
package-image pin) is not in its report, so CI is green only when every
shard job AND the join are.
Plain Julia, no package: the parser and the driver's accounting only.

    julia --startup-file=no test/join_shard_reports.jl <n|auto> <report>...

`auto` takes n from the reports (every one must name the same n, and at least
one must exist): CI's matrix is then the one place the number of shards is
written, each job reading it as `strategy.job-total`.

Exit status 1 on any violation, each printed (and, under GitHub Actions, the
first ones as an error annotation), else 0. Either way it prints each file's
wall minutes as its shard measured them, and under GitHub Actions posts them
as a notice annotation (the public check-run API serves annotations without a
token): the source of the minutes table's cpu column
(`test/suite_minutes.jl --cpu <this output>`).
=#
include(joinpath(@__DIR__, "suite_structure.jl"))
include(joinpath(@__DIR__, "parallel_driver.jl"))

function main(args)
    length(args) >= 1 && (args[1] == "auto" || tryparse(Int, args[1]) !== nothing) ||
        error("usage: julia --startup-file=no test/join_shard_reports.jl <n|auto> <report>...")
    paths = args[2:end]
    reports = [pw_read_shard_report(p) for p in paths]
    if args[1] == "auto"
        ns = unique(r.n for r in reports)
        if length(ns) != 1 || ns[1] === nothing
            println("SHARD JOIN: RED: ", isempty(paths) ? "no shard reports at all" :
                                         "the reports name different numbers of shards, or none: $(ns)")
            for (p, r) in zip(paths, reports), err in r.errors
                println("  ", p, ": ", err)
            end
            get(ENV, "GITHUB_ACTIONS", "") == "true" &&
                println("::error title=Shard join::no consistent number of shards in $(length(paths)) reports")
            return 1
        end
        n = ns[1]
    else
        n = parse(Int, args[1])
    end
    test_dir = @__DIR__
    suite_files = pw_suite_files(joinpath(test_dir, "suite", "common.jl"))
    units = Dict(f => suite_units(read(joinpath(test_dir, "suite", f), String); filename=f) for f in suite_files)
    expected = pw_expected_units(units)
    totals = Dict(f => length(u) for (f, u) in units)
    minutes = pw_read_minutes(joinpath(test_dir, "suite_minutes.tsv"))
    digest = pw_suite_digest(test_dir, suite_files)
    commit = pw_commit(dirname(test_dir))
    println("=== SHARD JOIN: $(length(paths)) reports for $(n) shards; this checkout (", commit, "): ",
            length(suite_files), " files, ", length(expected), " testset units, suite digest ", digest, " ===")
    measured = Pair{String,Float64}[]
    for (p, r) in zip(paths, reports)
        println("  shard ", something(r.k, "?"), "/", something(r.n, "?"), " (", p, "): lane ", something(r.lane, "?"),
                ", ", length(r.workers), " workers")
        for w in r.workers
            println("    ", rpad(w.file, 28), rpad(w.verdict, 9), lpad(string(round(w.seconds / 60; digits=1), " min"), 10))
            w.verdict == "ok" && push!(measured, w.file => round(w.seconds / 60; digits=1))
        end
    end
    println("  measured minutes of the workers that ended ok, one line per file (test/suite_minutes.jl reads these):")
    for (f, m) in sort(measured; by=first)
        println("  minutes: ", f, " ", m)
    end
    if get(ENV, "GITHUB_ACTIONS", "") == "true" && !isempty(measured)
        println("::notice title=Suite minutes per file (shards of this run)::",
                join(("$(f) $(m)" for (f, m) in sort(measured; by=first)), "; "))
    end
    violations = pw_join_shards(reports, n; suite_files=suite_files, expected=expected, totals=totals,
                                minutes=minutes, digest=digest, commit=commit)
    if isempty(violations)
        println("SHARD JOIN: green: $(n) shards, $(length(suite_files)) files, $(length(expected)) testset units, ",
                "each exactly once, one suite, one set of settings")
        return 0
    end
    println("SHARD JOIN: RED: $(length(violations)) violations")
    foreach(x -> println("  ", x), violations)
    get(ENV, "GITHUB_ACTIONS", "") == "true" &&
        println("::error title=Shard join: $(length(violations)) violations::", join(first(violations, 10), "; "))
    return 1
end

exit(main(ARGS))

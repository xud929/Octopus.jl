# Run at the checkout root. Add --cli to exercise both command-line modes.
# This synthetic report describes one unit. It earns no suite coverage.
include(joinpath(pwd(), "test", "suite_structure.jl"))
include(joinpath(pwd(), "test", "parallel_driver.jl"))

function probe(dir)
    td = joinpath(dir, "test")
    mkpath(joinpath(td, "suite"))
    for f in ("runtests.jl", "join_shard_reports.jl", "suite_structure.jl", "parallel_driver.jl")
        cp(joinpath("test", f), joinpath(td, f))
    end
    file = "sample.jl"
    write(joinpath(td, "suite", "common.jl"), "const _SUITE_FILES = [\"sample.jl\"]\n")
    write(joinpath(td, "suite_minutes.tsv"), "sample.jl\t1\t1\n")
    write(joinpath(td, "suite", file), "@testset \"one\" begin\n    @test true\nend\n")
    digest = pw_suite_digest(td, [file])
    expected = [(file=file, k=1, kind="testset", title="one")]
    join_report(r) = pw_join_shards([r], 1; suite_files=[file], expected,
        totals=Dict(file => 1), minutes=pw_read_minutes(joinpath(td, "suite_minutes.tsv")), digest)
    path = joinpath(dir, "report.tsv")
    header = "shard\t1\t1\tfull\t$digest\n"
    body = "shard-fact\tthreads\t4,1\nshard-worker\tsample.jl\tok\t1.0\n" *
           "worker\tsample.jl\t7\nfact\tthreads\t4,1\ndone\tsample.jl\t1\ttestset\tone\t1\t0\t0\t0\t0.1\t1\n" *
           "file-complete\tsample.jl\t1\ncomplete\tsample.jl\n"
    clean = header * body
    for (label, text) in [
            "valid" => clean, "identical" => header * clean,
            "conflicting" => "shard\t9\t10\tfast\tother\n" * clean,
            "short" => "shard\n" * clean, "late" => clean * header,
            "bad number" => replace(header, "1" => "x"; count=1) * clean,
            "bad escape" => "shard\t1\t1\tfull\t\\q\n" * clean,
            "torn" => clean * chomp(header),
            "extra header field" => chomp(header) * "\textra\n" * body,
            "extra worker field" => replace(clean, "ok\t1.0" => "ok\t1.0\textra"),
            "unknown prefix" => "unknown\n" * clean,
            "short fact" => header * "shard-fact\tthreads\n" * body,
            "late fact" => clean * "shard-fact\tthreads\t4,1\n",
            "duplicate parent fact" => header * "shard-fact\tthreads\t1,1\n" * body,
            "duplicate worker fact" => replace(clean, "\nfact\t" => "\nfact\tthreads\t1,1\nfact\t")]
        write(path, text)
        r = pw_read_shard_report(path)
        valid = label == "valid"
        fields = (r.k, r.n, r.lane, r.digest)
        violations = join_report(r)
        println(label, "  parsed=", fields[1:3], "  accepted=", isempty(violations))
        @test fields == (valid || label == "duplicate worker fact" ? (1, 1, "full", digest) : (nothing, nothing, nothing, nothing))
        @test isempty(violations) == valid
        if "--cli" in ARGS && label in ("valid", "identical", "conflicting")
            for mode in ("auto", "1")
                cmd = `$(Base.julia_cmd()) --startup-file=no --compile=min -O0 $(joinpath(td, "join_shard_reports.jl")) $mode $path`
                buf = IOBuffer()
                p = run(pipeline(ignorestatus(cmd); stdout=buf))
                output = String(take!(buf))
                println("  mode=", mode, " exit=", p.exitcode)
                @test p.exitcode == (valid ? 0 : 1)
                @test occursin("SHARD JOIN: green:", output) == valid
                @test occursin("SHARD JOIN: RED:", output) == !valid
                valid || @test occursin("duplicate shard header", output)
            end
        end
    end
end

@testset "One shard header" begin
    mktempdir(probe)
end
println("OCT-SHARD-HEADER verified")

include(joinpath(pwd(), "test/suite_structure.jl"))
include(joinpath(pwd(), "test/parallel_driver.jl"))
@assert Threads.nthreads() == 4 && first(DEPOT_PATH) == ENV["PRIVATE_DEPOT"]
println("Julia ", VERSION, ", threads ", Threads.nthreads(), ", private first depot verified")
mktemp() do path, io
    pw_write(io, "shard", 9, 10, "fast", "other")
    pw_write(io, "shard", 1, 1, "full", "expected")
    close(io)
    report = pw_read_shard_report(path)
    println(length(pw_read_report(path)), " headers read, parsed as ", (report.k, report.n, report.lane, report.digest))
    @assert (report.k, report.n, report.lane, report.digest) == (1, 1, "full", "expected")
end

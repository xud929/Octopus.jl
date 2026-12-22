# Run at 0c1ce2a0 with the path to the CI receipt as the only argument.
include(abspath("test/suite_structure.jl"))
include(abspath("test/parallel_driver.jl"))
files = pw_suite_files("test/suite/common.jl")
digest = pw_suite_digest(abspath("test"),files)
n = length(pw_expected_units(Dict(f => suite_units(read(joinpath("test","suite",f), String); filename=f) for f in files)))
log = read(only(ARGS),String)
@show digest n
@assert occursin(digest,log) && occursin("$n testset units, each exactly once",log)
@assert occursin(readchomp(`git rev-parse HEAD`),log)
minutes = Dict(m[1]=>parse(Float64,m[2]) for m in eachmatch(r"([a-z0-9_]+\.jl) (\d+\.\d+)",log))
@assert Set(keys(minutes))==Set(files)
@show length(minutes)

# Compare the GitHub join with the exact suite tree at the incoming commit.
# Run from a checkout with identical tests (the approval commit suffices).
sha,receipt = ARGS
run(`git diff --exit-code $sha -- test .github/workflows/ci.yml`)
include(abspath("test/suite_structure.jl"))
include(abspath("test/parallel_driver.jl"))
files = pw_suite_files("test/suite/common.jl")
digest = pw_suite_digest(abspath("test"),files)
n = length(pw_expected_units(Dict(f => suite_units(read(joinpath("test","suite",f), String); filename=f) for f in files)))
log = read(receipt,String)
@show sha digest n
@assert occursin("suite digest $digest",log) && occursin("$n testset units, each exactly once",log)
@assert occursin("this checkout ($sha)",log) && occursin("$sha:refs/remotes/origin/main",log)
@assert occursin("event push",log) && occursin("conclusion success",log)
@assert all(i->occursin("shard $i success",log),1:6) && occursin("accounting success",log)
minutes = Dict(m[1]=>parse(Float64,m[2]) for m in eachmatch(r"([a-z0-9_]+\.jl) (\d+\.\d+)",log))
@assert Set(keys(minutes))==Set(files)
@show length(minutes)

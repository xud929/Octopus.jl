# Targeted replay of the driver's own layout test and skip accounting.
# Usage from the project root: julia --startup-file=no .../layout.jl lane=fast parallel=off
using Test
file = abspath("test/runtests.jl")
driver = read(file, String)
function replay(pattern)
    block = only(collect(eachmatch(pattern, driver)))
    Base.include_string(Main, block.match, file)
end
replay(r"(?ms)^const _TEST_LANE = let.*?(?=^# The driver first)")
@assert _PARALLEL === nothing && !_lane_gate("shard control")
@assert _LANE_SKIPPED == ["shard control"]
include(joinpath(dirname(file), "suite_structure.jl"))
include(joinpath(dirname(file), "parallel_driver.jl"))
_suite_dir() = joinpath(dirname(file), "suite")
const _SUITE_FILES = pw_suite_files(joinpath(_suite_dir(), "common.jl"))
const _SUITE_MINUTES = pw_read_minutes(joinpath(dirname(file), "suite_minutes.tsv"))
replay(r"(?ms)^if _WORKER_FILE === nothing\n@testset \"Suite files:.*?^end # _WORKER_FILE === nothing")
replay(r"(?ms)^if !_lane_full\(\) && _WORKER_FILE === nothing.*?^end$")

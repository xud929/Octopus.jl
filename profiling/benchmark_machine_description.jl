#=
Fixed before/after measurement for the machine-description campaign.

Reference: the existing benchmark_track_cpu.jl and benchmark_collide_cpu.jl
drivers, including their physics, warmup, timing and coordinate digests. Run
sequentially on CPUs 0-3 at four Julia threads; all solver spellings are derived
from the collide driver's actual dispatch. This is a CPU construction/runtime
regression measurement, not a GPU performance claim. No OCTOPUS_* environment
variables are read by this wrapper; benchmark overrides inherited from the
shell are removed before the fixed configuration is installed in each child.

Run: julia --project=. profiling/benchmark_machine_description.jl baseline
     julia --project=. profiling/benchmark_machine_description.jl final
Outputs: result/machine_description_composition_2026_11_29/<phase>_*.log and
<phase>_measurements.toml. Compare full coordinate digests exactly, timings as
measured ranges, and retain these receipts with a published claim.
=#
using TOML, SHA

const MD_BENCH_ROOT = dirname(@__DIR__)
const MD_BENCH_PHASE = isempty(ARGS) ? "baseline" : only(ARGS)
MD_BENCH_PHASE in ("baseline", "final") || error("phase must be baseline or final")
const MD_BENCH_OUT = joinpath(MD_BENCH_ROOT, "result", "machine_description_composition_2026_11_29")
mkpath(MD_BENCH_OUT)

function md_benchmark_case(name, driver, overrides)
    env = Dict(k => v for (k, v) in ENV if !startswith(k, "OCTOPUS_BENCH_"))
    merge!(env, overrides)
    env["JULIA_THREAD_SLEEP_THRESHOLD"] = "0"
    env["OPENBLAS_NUM_THREADS"] = "1"
    log = joinpath(MD_BENCH_OUT, "$(MD_BENCH_PHASE)_$(name).log")
    cmd = `taskset -c 0-3 $(Base.julia_cmd()) --startup-file=no --project=$MD_BENCH_ROOT --threads=4 $driver`
    println("MEASURE ", MD_BENCH_PHASE, " ", name, ": ", cmd)
    flush(stdout)
    open(log, "w") do io
        run(pipeline(setenv(cmd, env); stdout=io, stderr=io))
    end
    text = read(log, String)
    digest = match(r"(?:WS-DIGEST rank=0|DIGEST) (0x[0-9a-f]+)", text)
    digest === nothing && error("no recorded coordinate digest in $(log)")
    seconds = name == "tracking" ? match(r"s_per_turn_median=([0-9.eE+-]+)", text) :
                                  match(r"MEDIAN ([0-9.eE+-]+) s", text)
    seconds === nothing && error("no recorded median in $(log)")
    result = Dict{String,Any}("digest" => digest.captures[1],
        "median_seconds" => parse(Float64, seconds.captures[1]),
        "driver_sha256" => bytes2hex(sha256(read(driver))),
        "configuration" => overrides, "cpus" => "0-3", "threads" => 4,
        "log" => basename(log))
    luminosity = match(r"luminosity = ([0-9.eE+-]+)", text)
    luminosity === nothing || (result["luminosity"] = parse(Float64, luminosity.captures[1]))
    println(name, " digest=", result["digest"], " median_seconds=", result["median_seconds"])
    flush(stdout)
    return result
end

results = Dict{String,Any}()
results["tracking"] = md_benchmark_case("tracking", joinpath(@__DIR__, "benchmark_track_cpu.jl"),
    Dict("OCTOPUS_BENCH_N_MACRO" => "32768", "OCTOPUS_BENCH_TURNS" => "4", "OCTOPUS_BENCH_WINDOWS" => "5"))
collide_driver = joinpath(@__DIR__, "benchmark_collide_cpu.jl")
solvers = unique(m.captures[1] for m in eachmatch(r"SOLVER == \"([^\"]+)\"", read(collide_driver, String)))
isempty(solvers) && error("no solver dispatch found in collide driver")
for solver in solvers
    results[solver] = md_benchmark_case(solver, collide_driver,
        Dict("OCTOPUS_BENCH_SOLVER" => solver, "OCTOPUS_BENCH_N_ELE" => "8192",
             "OCTOPUS_BENCH_N_PRO" => "4096", "OCTOPUS_BENCH_SLICES" => "3",
             "OCTOPUS_BENCH_GRID" => "16", "OCTOPUS_BENCH_REPEATS" => "7"))
end
open(joinpath(MD_BENCH_OUT, "$(MD_BENCH_PHASE)_measurements.toml"), "w") do io
    TOML.print(io, results; sorted=true)
end
if MD_BENCH_PHASE == "final"
    baseline = TOML.parsefile(joinpath(MD_BENCH_OUT, "baseline_measurements.toml"))
    Set(keys(baseline)) == Set(keys(results)) || error("measured case coverage changed")
    for name in sort!(collect(keys(results)))
        before, after = baseline[name], results[name]
        before["digest"] == after["digest"] || error("coordinate fingerprint changed for $(name)")
        get(before, "luminosity", nothing) == get(after, "luminosity", nothing) || error("luminosity changed for $(name)")
        before["configuration"] == after["configuration"] || error("configuration changed for $(name)")
        before["driver_sha256"] == after["driver_sha256"] || error("benchmark driver changed for $(name)")
        println("PARITY ", name, " exact; median ratio=", after["median_seconds"] / before["median_seconds"])
    end
end

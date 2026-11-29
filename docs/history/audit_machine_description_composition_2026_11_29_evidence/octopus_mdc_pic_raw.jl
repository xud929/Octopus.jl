# Output-only instrument for the matched old/new PIC control. The included
# benchmark driver and its timed region are unchanged. The parent sets the
# fixed four-thread 8192/4096-particle, 3-slice, 16x16-grid, 21-repeat point.
# Run: julia --project=. --threads=4 <this file> <benchmark_collide_cpu.jl>
include(only(ARGS))
using TOML
println("PIC-CONTROL-RAW-TOML-BEGIN")
TOML.print(stdout, Dict(
    "seconds"=>times, "gc_seconds"=>gcs,
    "allocated_bytes"=>round.(Int, allocs .* 2.0^30),
    "digests"=>string.(digests, base=16), "luminosities"=>lums,
); sorted=true)
println("PIC-CONTROL-RAW-TOML-END")

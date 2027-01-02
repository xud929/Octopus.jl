# U6 GPU probe 2: R independent runs of 15 turns from identical beams on the tree of the current directory, at the row's point.
# Writes luminosity, emittances and a fixed particle subset per run. ARGS: tag, repeats, precisions. Nothing is redefined.
using Octopus, Statistics, Random; import CUDA
const tag, R = ARGS[1], parse(Int, ARGS[2]); const T0 = time()
include_string(Main, first(split(read("docs/history/float32_solver_on_float64_beams_2026_12_24_evidence/probe.jl", String), "println(\"== time per turn")))
const N = 1_000_000; const OUT = joinpath(@__DIR__, "phys-" * tag); mkpath(OUT)
set_global_rng!(seed=123456789, method=:philox)
println("# ", pathof(Octopus), " ", pkgversion(CUDA), " packed form present ", isdefined(Octopus, :_CUDAPackedKernel))
emit(c, i) = (q = c[i] .- mean(c[i]); p = c[i+1] .- mean(c[i+1]); sqrt(mean(abs2, q) * mean(abs2, p) - mean(q .* p)^2))
const B0 = (beam(ele, N, Float64, 1), beam(pro, N, Float64, 2))
const X0 = map(b -> map(copy, coordinate_arrays(b)), B0)
const IX = sort!(randperm(MersenneTwister(7), N)[1:40_000])
for T in (s == "Float32" ? Float32 : Float64 for s in split(ARGS[3], ",")), r in 1:R
    foreach((b, x) -> foreach(copyto!, coordinate_arrays(b), x), B0, X0); CUDA.synchronize()
    sol = PICPoissonSolver{T}(; slicing=slicing(15), grid=(128, 128), longitudinal_kick=true)
    ip = StrongStrongCollision(:ip; poisson_solver=sol); art = RunArtifact(; storage=:memory)
    task = StrongStrongTask((ip,), (ip,); policy=pol, artifact=art)
    execute!(task, B0...; turns=15)
    l = copy(read(TaskOutput(art), :luminosity; name="ip").value)
    c = map(b -> map(Array, coordinate_arrays(b)), B0)
    open(joinpath(OUT, "$T-$r.bin"), "w") do io
        write(io, Float64.(l)); write(io, [emit(b, i) for b in c for i in (1, 3, 5)]); for b in c, a in b; write(io, Float64.(a[IX])); end
    end
    println(tag, " ", T, " ", r, " lum ", l[end], " t ", round(time() - T0; digits=1)); flush(stdout)
end

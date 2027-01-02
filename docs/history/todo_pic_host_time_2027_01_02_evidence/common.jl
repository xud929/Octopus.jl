# Shared fixture: the point of docs/history/cuda_device_2026_12_29_evidence/pic.jl.
using Octopus, Statistics, SHA, Printf, Random
using FFTW: fft, ifft
import CUDA
const O_ = Octopus
include_string(Main, first(split(read("docs/history/float32_solver_on_float64_beams_2026_12_24_evidence/probe.jl", String),
                                 "println(\"== time per turn")))
const N = parse(Int, get(ENV, "PIC_N", "1000000"))
const PREP = 10
const T_START = time()
function context(T; cache=true, art=nothing, kind=:pic, grid=128)
    solver = kind === :pic ?
        PICPoissonSolver{T}(; slicing=slicing(15), grid=(grid, grid), longitudinal_kick=true, green_cache=cache) :
        GaussianPICPoissonSolver{T}(; slicing=slicing(15), grid=(grid, grid), longitudinal_kick=true)
    ip = StrongStrongCollision(:ip; poisson_solver=solver)
    task = StrongStrongTask((ip,), (ip,); policy=pol, artifact=art,
                            diagnostics=StrongStrongDiagnostics(record_turn_times=true))
    bs = (beam(ele, N, Float64, 1), beam(pro, N, Float64, 2))
    return (; task, bs, solver)
end
snap(bs) = map(b -> map(Array, coordinate_arrays(b)), bs)
digest(c) = map(a -> bytes2hex(sha256(reinterpret(UInt8, vcat(a...))))[1:16], c)
loadavg() = split(read("/proc/loadavg", String))[1]
gpu_clients() = replace(strip(read(`nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader`, String)), "\n" => ";")
function header()
    set_global_rng!(seed=123456789, method=:philox)
    println("# ", pathof(Octopus), " julia ", VERSION, " CUDA ", pkgversion(CUDA), " threads ", Threads.nthreads(), " gc threads ",
            Threads.ngcthreads(), " ", CUDA.name(CUDA.device()), " N ", N, " pid ", getpid(), " load ", loadavg(), " gpu ", gpu_clients())
    println("# affinity ", strip(read(`taskset -pc $(getpid())`, String)))
    flush(stdout)
end

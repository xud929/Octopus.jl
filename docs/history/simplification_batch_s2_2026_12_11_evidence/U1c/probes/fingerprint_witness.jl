# U1c: the fingerprint harness's new verdicts shown to fire, on the arrays a `run <dir> cuda` wrote.
# usage: jl --project=. --threads=4 fingerprint_witness.jl <run dir> <scratch dir>
# (1) G, `judge_G` of the harness (its source included up to its argument dispatch, as unit M's probe did): the
#     quadrupole case's own CUDA arrays (within) and the same arrays with one particle's px moved by 400 ulps of px's
#     scale (BEYOND), both precisions;
# (2) `compare`: a copy of the run directory with one CUDA array changed in its last bit compares green (CUDA is no
#     claim across trees) and with one CPU array changed red; the base's `compare` (82f9806, its source passed as the
#     third argument) read both red.
using Octopus
const RUN, SCRATCH = ARGS[1], ARGS[2]
const BASE_SCRIPT = length(ARGS) >= 3 ? ARGS[3] : ""
let src = read(joinpath(pkgdir(Octopus), "validation", "lattice_magnet_fingerprint.jl"), String)
    include_string(Main, src[1:first(findfirst("mode = isempty(ARGS)", src)) - 1])
end
@eval @knob lmfp.b0 = 0.0
@eval @knob lmfp.k1 = 0.3
readarrays(dir, backend, T, name) = let v = reinterpret(T, read(joinpath(dir, "$(backend)_$(T)", name * ".bin"))), n = length(v) ÷ 6
    [Vector{T}(v[(k-1)*n+1:k*n]) for k in 1:6]
end
println("(1) G on the case quad_nst2_o4, this tree's arrays from ", RUN)
for T in (Float64, Float32)
    spec = only(f for (n, f) in cases(T) if n == "quad_nst2_o4")()
    ops = (compile_runtime(spec),)
    cpu = readarrays(RUN, "CPUThreadsBackend", T, "quad_nst2_o4")
    gpu = readarrays(RUN, "CUDABackend", T, "quad_nst2_o4")
    println("  ", T, " as recorded: ", judge_G(ops, TURNS, T, cpu, gpu).text)
    moved = deepcopy(gpu)
    s = maximum(abs.(Float64.(cpu[2])))
    moved[2][7] += T(400 * eps(T(s)))
    g = judge_G(ops, TURNS, T, cpu, moved)
    println("  ", T, " CUDA px of particle 7 moved 400 ulps of its scale: ", g.ok ? "within (WRONG)" : "red as it must be", ": ", g.text)
end
println("(2) compare")
function variant(name, backend)
    d = joinpath(SCRATCH, name)
    rm(d; force=true, recursive=true)
    mkpath(SCRATCH)
    cp(RUN, d)
    f = joinpath(d, "$(backend)_Float64", "quad_nst2_o4.bin")
    v = reinterpret(Float64, read(f))
    w = copy(v); w[2 * (length(w) ÷ 6) + 5] = nextfloat(w[2 * (length(w) ÷ 6) + 5])
    write(f, reinterpret(UInt8, w))
    return d
end
cuda_only = variant("cuda_last_bit", "CUDABackend")
cpu_only = variant("cpu_last_bit", "CPUThreadsBackend")
for (label, d) in (("a CUDA array 1 ulp off", cuda_only), ("a CPU array 1 ulp off", cpu_only))
    println("  this tree's compare, ", label, ": ", compare_dirs(RUN, d) ? "exit 0" : "exit 1")
end
if !isempty(BASE_SCRIPT)
    for (label, d) in (("a CUDA array 1 ulp off", cuda_only), ("a CPU array 1 ulp off", cpu_only))
        cmd = `$(Base.julia_cmd()) --project=$(pkgdir(Octopus)) $(BASE_SCRIPT) compare $(RUN) $(d)`
        p = run(pipeline(ignorestatus(cmd); stdout=devnull, stderr=devnull))
        println("  the base's compare (82f9806), ", label, ": exit ", p.exitcode)
    end
end
println("FINGERPRINT WITNESS DONE")

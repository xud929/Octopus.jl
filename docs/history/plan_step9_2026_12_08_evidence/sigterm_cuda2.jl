# SIGTERM during a long CUDA kernel: WHEN does a hook registered after `using CUDA` run, relative to the signal?
# (atexit hooks run last-in-first-out, so a hook registered after CUDA loads runs before CUDA's own teardown.)
using CUDA
dir = ARGS[1]
fa = joinpath(dir, "atexit_cuda")
atexit(code -> write(fa, "code=$code t=$(time())\n"))
function spin_kernel!(a, n)
    i = threadIdx().x
    s = 0.0f0
    for k in 1:n
        s += CUDA.sin(Float32(k) * 1f-7)
    end
    a[i] = s
    return
end
a = CUDA.zeros(Float32, 32)
@cuda threads=32 spin_kernel!(a, 10); CUDA.synchronize()
t = time(); @cuda threads=32 spin_kernel!(a, 100_000_000); CUDA.synchronize()
println("rate: 1e8 iterations in ", time() - t, " s"); flush(stdout)
write(joinpath(dir, "ready"), "t=$(time())\n")
while true
    @cuda threads=32 spin_kernel!(a, 4_000_000_000)
    CUDA.synchronize()
end

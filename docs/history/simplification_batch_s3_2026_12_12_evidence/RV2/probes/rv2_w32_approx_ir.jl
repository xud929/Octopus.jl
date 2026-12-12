# rv2_w32_approx_ir.jl (reviewer RV2, 2026-12-12): the two `double` operations rv2_device_ir.jl counted in the Float32
# `faddeeva_w_approx_reim` kernel on unit F6's tree (none in `faddeeva_w_upper_reim` nor in the kick): the IR lines that
# hold them, with the function each sits in, and the kernel on lower-half-plane points (the reflection's branch, which
# the kick never takes), device against host in ulps of |w|. Usage: julia --project=<tree> rv2_w32_approx_ir.jl (GPU)
using Octopus, Printf
const CU = Octopus.CUDA
function k_approx(o1, o2, a, b)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    i <= length(a) && (@inbounds o1[i], o2[i] = faddeeva_w_approx_reim(a[i], b[i]))
    return nothing
end
pts = [(x, -y) for x in (0.0f0, 0.7f0, 2.5f0, 4.9f0, 6.5f0) for y in (1.0f-3, 0.3f0, 1.7f0, 3.0f0)]
a = CU.CuArray(Float32[p[1] for p in pts]); b = CU.CuArray(Float32[p[2] for p in pts])
o1 = CU.zeros(Float32, length(pts)); o2 = CU.zeros(Float32, length(pts))
buf = IOBuffer()
CU.@device_code_llvm io = buf dump_module = true CU.@cuda launch = false k_approx(o1, o2, a, b)
fn = "?"
for l in eachline(IOBuffer(String(take!(buf))))
    m = match(r"^define .*@([\w\.]+)\(", l)
    m === nothing || (global fn = m[1])
    occursin(r"\b(fadd|fsub|fmul|fdiv|fneg)\b.*\bdouble\b|call .*double @llvm\.|fpext float .* to double|fptrunc double", l) &&
        println("  in ", fn, ": ", strip(l))
end
k = CU.@cuda launch = false k_approx(o1, o2, a, b)
k(o1, o2, a, b; threads=32, blocks=1); CU.synchronize()
host = [faddeeva_w_approx_reim(p...) for p in pts]
dev = collect(zip(Array(o1), Array(o2)))
u = [abs(complex(dv...) - complex(h...)) / eps(abs(complex(h...))) for (dv, h) in zip(dev, host)]
@printf("lower half plane, %d points: device against host at most %.3g ulps of |w|, %d of %d bitwise\n", length(pts), maximum(u),
        count(==(0), u), length(u))

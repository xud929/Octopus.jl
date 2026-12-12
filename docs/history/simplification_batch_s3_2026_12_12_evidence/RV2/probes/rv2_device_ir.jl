# rv2_device_ir.jl (reviewer RV2, 2026-12-12): the strong beam's w(z) and kick as device IR in Float32 and Float64.
# Standalone kernels, each compiled by `@cuda launch=false` under `CUDA.@device_code_llvm dump_module=true` (the module
# the device compiler emits: the kernel and every function it calls), over (1) `faddeeva_w_upper_reim`, (2)
# `faddeeva_w_approx_reim`, (3) the device kick `_cuda_gaussian_beambeam_kick` (the near-round series, blend and
# elliptic routes), (4) the device response `_cuda_gaussian_beambeam_kick_response`; per kernel and precision: the count
# of `double` operations (fadd / fsub / fmul / fdiv / fneg on double, llvm intrinsics on double), of `fpext float ... to
# double`, and of dynamic-dispatch calls (`ijl_invoke`, `jl_apply_generic`); then each kernel launched on points of every
# route (the w kernels held to the host's value in ulps of |w|). (`CUDA.code_llvm(f, tt)` was tried first and dumps
# host-side code of the launch machinery: not used.) Usage: julia --project=. rv2_device_ir.jl  (GPU, correctness run)
using Octopus, Printf
const O = Octopus
const CU = O.CUDA
function k_upper(o1, o2, a, b)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    i <= length(a) && (@inbounds o1[i], o2[i] = faddeeva_w_upper_reim(a[i], b[i]))
    return nothing
end
function k_approx(o1, o2, a, b)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    i <= length(a) && (@inbounds o1[i], o2[i] = faddeeva_w_approx_reim(a[i], b[i]))
    return nothing
end
function k_kick(o1, o2, s1, s2, a, b)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    i <= length(a) && (@inbounds o1[i], o2[i] = O._cuda_gaussian_beambeam_kick(s1[i], s2[i], a[i], b[i]))
    return nothing
end
function k_resp(o1, o2, s1, s2, a, b)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    if i <= length(a)
        Kx, Ky, H1, H2 = O._cuda_gaussian_beambeam_kick_response(one(eltype(o1)), s1[i], s2[i], a[i], b[i])
        @inbounds o1[i] = Kx + H1
        @inbounds o2[i] = Ky + H2
    end
    return nothing
end
function stats(ir)
    L = collect(eachline(IOBuffer(ir)))
    (count(l -> occursin(r"\b(fadd|fsub|fmul|fdiv|fneg)\b.*\bdouble\b|call .*double @llvm\.", l), L),
     count(l -> occursin(r"fpext float .* to double", l), L),
     count(l -> occursin(r"@(ijl_invoke|jl_invoke|ijl_apply_generic|jl_apply_generic)\(", l), L))
end
pts = [(0.5, 0.25), (5.0, 0.0), (6.5, 0.5), (2.0, 7.5), (7.0, 0.05), (9.0, 1e-9), (30.0, 0.0), (46.3, 44.7), (5.0e3, 1.0e3),
       (3.0e4, 1.0), (3.0e8, 1.0e8)]
for T in (Float32, Float64)
    a = CU.CuArray(T[p[1] for p in pts]); b = CU.CuArray(T[p[2] for p in pts]); o1 = CU.zeros(T, length(pts)); o2 = CU.zeros(T, length(pts))
    for (name, kern) in (("faddeeva_w_upper_reim", k_upper), ("faddeeva_w_approx_reim", k_approx))
        buf = IOBuffer()
        CU.@device_code_llvm io = buf dump_module = true CU.@cuda launch = false kern(o1, o2, a, b)
        k = CU.@cuda launch = false kern(o1, o2, a, b)
        d, e, y = stats(String(take!(buf)))
        k(o1, o2, a, b; threads=32, blocks=1); CU.synchronize()
        host = [name == "faddeeva_w_upper_reim" ? faddeeva_w_upper_reim(T(p[1]), T(p[2])) : faddeeva_w_approx_reim(T(p[1]), T(p[2])) for p in pts]
        dev = collect(zip(Array(o1), Array(o2)))
        u = maximum(abs(complex(dv...) - complex(h...)) / eps(abs(complex(h...))) for (dv, h) in zip(dev, host))
        @printf("%-7s %-38s double ops %4d, fpext to double %3d, dynamic calls %d; device against host on %d points: %.3g ulps of |w|\n",
                string(T), name, d, e, y, length(pts), u)
    end
    etas = T === Float64 ? (1.0e-4, 3.0e-4, 1.0e-3, 0.05, 0.5) : (0.01, 0.03, 0.05, 0.2, 0.9)
    q = [(eta, r * cos(t), r * sin(t)) for eta in etas for r in (0.3, 1.0, 3.0, 8.0) for t in (0.2, 0.9, 1.4)]
    s1 = CU.CuArray(T[sqrt(1 + e) for (e, _, _) in q]); s2 = CU.CuArray(T[sqrt(1 - e) for (e, _, _) in q])
    x = CU.CuArray(T[v[2] for v in q]); y = CU.CuArray(T[v[3] for v in q]); p1 = CU.zeros(T, length(q)); p2 = CU.zeros(T, length(q))
    for (name, kern) in (("_cuda_gaussian_beambeam_kick", k_kick), ("_cuda_gaussian_beambeam_kick_response", k_resp))
        buf = IOBuffer()
        CU.@device_code_llvm io = buf dump_module = true CU.@cuda launch = false kern(p1, p2, s1, s2, x, y)
        k = CU.@cuda launch = false kern(p1, p2, s1, s2, x, y)
        d, e, yd = stats(String(take!(buf)))
        k(p1, p2, s1, s2, x, y; threads=64, blocks=1); CU.synchronize()
        @printf("%-7s %-38s double ops %4d, fpext to double %3d, dynamic calls %d; launched on %d points (etas %s), all finite %s\n",
                string(T), name, d, e, yd, length(q), string(etas), all(isfinite, Array(p1)) && all(isfinite, Array(p2)))
    end
end

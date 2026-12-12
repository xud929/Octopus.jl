# Unit F6 (rounding simplification batch, third session, 2026-12-12), PROBE ONLY: a Float32 Faddeeva candidate on the
# device. (1) A standalone kernel over the candidate (`@cuda launch=false`: an InvalidIRError would throw), its
# registers and local memory, its PTX searched for any Float64 operation (`.f64`, `cvt.f64`, `cvt.f32.f64`); launched
# on the accuracy probe's point sets (U3's grid, ring, the dense near-axis scan, the near-round arguments, the |z| = 6
# edge, the far field) and held to the host's values BITWISE (the count of points whose bits differ, and the largest
# difference in ulps of |w|): the error-free transformations need the device to round every product and sum as the
# host does (an `fadd(fmul)` contracted to an `fma` by the PTX backend would change them). (2) With F6_VARIANT
# installed over Octopus's Float32 method (f6_variants.jl; `src` leaves src/'s), the strong beam's real kernels in
# Float32 and in Float64 (one slice, five, misaligned, chromatic, near round, the cuda.jl lines, the composed line)
# tracked one turn on CUDA and on the CPU: the largest CPU-CUDA difference in ulps of each coordinate's scale, and the
# device LLVM IR CUDA.jl prints for the kernels the turn compiled (`@device_code_llvm`), its lines holding `double`.
# F6_CAND=octopus takes Octopus's own `faddeeva_w_upper_reim` for (1).
# Run: F6_CAND=f6_dw22 F6_VARIANT=cand:f6_dw22 numactl --cpunodebind=0 --membind=0 jl-F6 --project=. --threads=4 f6_device.jl
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
include(joinpath(@__DIR__, "f6_variants.jl"))
include(joinpath(@__DIR__, "f6_candidates.jl"))
const CAND = Symbol(get(ENV, "F6_CAND", "f6_dw22"))
const VARIANT = get(ENV, "F6_VARIANT", "src")
f6_install!(VARIANT)
# F6_CAND=octopus: Octopus's own `faddeeva_w_upper_reim` (src/ as it stands)
const CF = CAND === :octopus ? O.faddeeva_w_upper_reim : getfield(Main, CAND)
println("nvidia-smi compute apps: ", replace(strip(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String)), "\n" => "; "))

function wkernel(outr, outi, zr, zi, f)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    if i <= length(zr)
        @inbounds outr[i], outi[i] = f(zr[i], zi[i])
    end
    return nothing
end
p32(v) = unique([(Float32(x), Float32(y)) for (x, y) in v])
rng = Random.Xoshiro(20261212)
pts = vcat(p32([(xr, yi) for xr in range(0, 14; length=57) for yi in vcat([0.0, 1e-3, 0.01, 0.05], range(0.1, 14; length=40))]),
           p32([(r * cos(th), r * sin(th)) for r in (6.0, 6.5, 7.5, 9.0, 12.0, 16.0, 25.0, 40.0) for th in range(0, pi / 2; length=31)]),
           p32([(x, y) for y in (0.0, 1e-12, 1e-8, 1e-4, 1e-2, 0.1, 0.5, 1.0, 2.0, 4.0, 6.99) for x in 0.0:0.01:30.0]),
           p32([(r * cos(th), r * sin(th)) for r in (5.9, 5.99, 5.999, 6.0, 6.001, 6.01, 6.1) for th in range(0, pi / 2; length=91)]),
           p32([(r * cos(th), r * sin(th)) for r in (40.0, 1.0e3, 1.0e6, 1.0e9, 1.0e15, 1.0e18, 5.0e18, 1.0e25, 1.0e30)
                for th in range(0, pi / 2; length=31)]),
           p32([(12 * rand(rng), 12 * rand(rng)) for _ in 1:200_000]))
zr = CU.CuArray(Float32[p[1] for p in pts]); zi = CU.CuArray(Float32[p[2] for p in pts])
outr = CU.zeros(Float32, length(pts)); outi = CU.zeros(Float32, length(pts))
k = CU.@cuda launch = false wkernel(outr, outi, zr, zi, CF)
k(outr, outi, zr, zi, CF; threads=256, blocks=cld(length(pts), 256))
CU.synchronize()
dev = collect(zip(Array(outr), Array(outi)))
hst = [CF(p...) for p in pts]
ndiff = count(i -> dev[i] !== hst[i], eachindex(pts))
du = maximum(i -> max(abs(dev[i][1] - hst[i][1]), abs(dev[i][2] - hst[i][2])) / eps(Float32(hypot(hst[i]...))), eachindex(pts))
ptx = sprint(io -> CU.code_ptx(io, wkernel, Tuple{CU.CuDeviceVector{Float32,1},CU.CuDeviceVector{Float32,1},
                                                  CU.CuDeviceVector{Float32,1},CU.CuDeviceVector{Float32,1},typeof(CF)}))
f64 = [l for l in split(ptx, "\n") if occursin(r"\.f64|cvt\.f32\.f64|cvt\.f64", l)]
nfma = count(l -> occursin("fma.rn.f32", l), split(ptx, "\n"))
nmul = count(l -> occursin("mul.rn.f32", l) || occursin(r"\bmul\.f32", l), split(ptx, "\n"))
@printf("STANDALONE %s: %d registers, %d B local; %d points: %d differ bitwise from the host, max %.3g ulps of |w|; PTX lines with a Float64 operation: %d; fma.rn.f32 %d, mul.f32 %d\n",
        CAND, CU.registers(k), CU.memory(k).local, length(pts), ndiff, du, length(f64), nfma, nmul)
foreach(l -> println("   f64: ", strip(l)), first(f64, 10))
if ndiff > 0
    for i in first(findall(i -> dev[i] !== hst[i], eachindex(pts)), 10)
        println("   differs at ", pts[i], ": device ", dev[i], " host ", hst[i])
    end
end
flush(stdout)

thin(; kw...) = O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6), kw...)
cases = [("thin elliptic, one slice", GaussianStrongBeamSpec(; ns=1, thin=thin())),
         ("sliced elliptic, 5 slices", GaussianStrongBeamSpec(; ns=5, sigz=0.01, thin=thin())),
         ("misaligned elliptic", GaussianStrongBeamSpec(; ns=1, x_offset=1.0e-4, thin=thin())),
         ("chromatic elliptic", GaussianStrongBeamSpec(; ns=1, thin=thin(virtual_drift=ChromaticDrift()))),
         ("near round eta 0.05", GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
                                                       sigma=(100.0e-6 * sqrt(1.05 / 0.95), 100.0e-6)))),
         ("cuda.jl two beams line", O._cross_backend_strong_beam_line(:two_beams)),
         ("cuda.jl elliptic between drifts", O._cross_backend_strong_beam_line(:elliptic_between_drifts))]
# The device code of a kernel's first compile, every module CUDA.jl prints (`@device_code_llvm`: the entry kernel and
# the functions it calls), searched for a Float64 operation (`double`); NOT an exhaustive device-IR claim when a kernel
# was compiled before (a cached kernel prints nothing: reported as 0 bytes).
function devir(f)
    io = IOBuffer()
    CU.@device_code_llvm io = io f()
    s = String(take!(io))
    return length(s), count(l -> occursin("double", l), split(s, "\n"))
end
function kernels(T)
    base = O._contract_default_initial_rep(2000, T)
    for (label, s) in vcat(cases, [("composed line", O._cross_backend_composed_line(T))])
        el = label == "composed line" ? s : O._cross_backend_in_precision(s, T)
        rep = Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...)
        cpu = Phase6DRep((copy(a) for a in coordinate_arrays(base))...)
        msg = try
            nbytes, ndouble = devir(() -> (O._cross_backend_track!(rep, el, CUDAExecutionPolicy(), 1); CU.synchronize()))
            O._cross_backend_track!(cpu, el, CPUThreadsExecutionPolicy(), 1)
            worst = 0.0; wc = ""
            for (k, (a, b)) in enumerate(zip(coordinate_arrays(cpu), coordinate_arrays(rep)))
                bb = Array(b); S = maximum(abs, a)
                d = maximum(abs.(Float64.(a) .- Float64.(bb))) / Float64(eps(T(S)))
                d > worst && (worst = d; wc = ("x", "px", "y", "py", "z", "pz")[k])
            end
            @sprintf("tracked on CUDA; CPU-CUDA max %.3g ulps of the scale (%s); device LLVM IR %d bytes, %d lines with `double`", worst, wc, nbytes, ndouble)
        catch err
            "FAILED: " * first(sprint(showerror, err), 300)
        end
        @printf("KERNEL %-7s %-34s %s\n", T, label, msg)
    end
end
kernels(Float32)
kernels(Float64)

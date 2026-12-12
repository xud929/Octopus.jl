# Unit U3 (2026-12-11), PROBE ONLY: the strong beam's kick cost per particle per kick on its real kernels, CUDA and CPU,
# with the Faddeeva function each variant evaluates, set by @eval-redefining Octopus's methods BEFORE any kernel
# compiles, one variant per process (U3_VARIANTS):
#   base        the base tree's device form (N = 32 Weideman, unfused Horner, Johnson's CF thresholds 4000 / 1e7) on
#               the device and the host's erfcx on the CPU (7931719), in both precisions;
#   src         src/ as it stands (N = 40, fused Horner, CF thresholds 2e4 / 2e8; Float32 evaluated in Float64 and
#               rounded, the Float32 methods);
#   native-f32  src/ with the Float32 methods deleted, so Float32 evaluates in Float32 (the generic body).
# Strong beam: the 110 x 12 um elliptic beam (the regime table's, one slice) and the same beam in 5 slices (sigz 0.01).
# Tracked beams, N = 1e5 and 1e6: U3_BEAM=matched (default) a Gaussian beam of the strong beam's own sizes (x 110 um,
# y 12 um, momenta 1e-5, z 0.01, pz 1e-4; fixed seed), whose kicks evaluate w(z) where Weideman's form runs (|z| < 6);
# U3_BEAM=point the first N particles of `_contract_default_initial_rep(N, T)` (the class point's beam). Per variant,
# T and beam: 3 warm-up calls, then the median of 7 timed calls of `track!(rep, (op,), 10)` (10 kicks per call, CUDA
# synchronized), in ns per particle per kick, and a bitwise hash of the tracked px (the variants must differ for the
# @eval to have reached the kernel). The GPU's other processes are listed before and after (nvidia-smi), its
# utilization sampled before and after each CUDA measurement. Earlier runs of this probe (one process for three
# variants, a sum checksum that cannot tell them apart): u3_cost_pointbeam.out, u3_cost_matched_oneprocess.out,
# u3_cost_{base,new,new-wide}.out (before src/ had its Float32 methods).
# Run: U3_VARIANTS=<v> numactl --cpunodebind=0 --membind=0 jl-U3 --project=. --threads=16 u3_cost.jl
using Octopus, Printf, SpecialFunctions
const O = Octopus
const CU = O.CUDA
println("nvidia-smi before: ", replace(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String), "\n" => "; "))

const OLD_L = 4.756828460010884
const OLD_C = (-1.3025521217935973e-12, 3.741291998426988e-12, 8.027224718265558e-12, -2.1544363515424436e-11,
    -5.54421994425347e-11, 1.165792323787329e-10, 4.153751717583809e-10, -5.231007640937868e-10, -3.208014326405717e-9,
    8.124811240461938e-10, 2.3797553774795865e-8, 2.293044236434394e-8, -1.4813078923203715e-7, -4.184076397434344e-7,
    4.255833137983833e-7, 4.401531732076136e-6, 6.821031943091138e-6, -2.1409619205520203e-5, -0.00013075449254951188,
    -0.0002453298026994233, 0.00039259136069880185, 0.0045195411053458034, 0.019006155784844825, 0.05730440352983683,
    0.14060716226893633, 0.2954445107150855, 0.5460139720639329, 0.9019254893647994, 1.3455441692345438,
    1.8256696296324815, 2.2635372999002663, 2.5722534081245687)
"""The base tree's `_faddeeva_w_cf_reim` (Johnson's thresholds 4000 and 1e7)."""
@inline function old_cf(zr::T, zi::T) where {T}
    ispi = T(O.FADDEEVA_WEIDEMAN_INVSQRTPI)
    x = abs(zr); y = zi; xs = zr
    if x + y > T(4000)
        if x + y > T(1e7)
            if x > y
                yax = y / xs; denom = ispi / (xs + yax * y); return denom * yax, denom
            else
                xya = xs / y; denom = ispi / (xya * xs + y); return denom, denom * xya
            end
        else
            dr = xs * xs - y * y - T(0.5); di = 2 * xs * y
            denom = ispi / (dr * dr + di * di)
            return denom * (xs * di - y * dr), denom * (xs * dr + y * di)
        end
    end
    c0, c1, c2, c3, c4 = T(3.9), T(11.398), T(0.08254), T(0.1421), T(0.2023)
    nu = floor(c0 + c1 / (c2 * x + c3 * y + c4))
    wr = xs; wi = y
    nu = T(0.5) * (nu - one(T))
    while nu > T(0.4)
        invden = nu / (wr * wr + wi * wi)
        wr, wi = xs - wr * invden, y + wi * invden
        nu -= T(0.5)
    end
    invden = ispi / (wr * wr + wi * wi)
    return invden * wi, invden * wr
end
"""The base tree's `faddeeva_w_upper_reim` (N = 32, unfused Horner)."""
@inline function old_upper(zr::T, zi::T) where {T}
    x = abs(zr); y = zi
    if y > T(7) || (x > T(6) && (y > T(0.1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return old_cf(zr, y)
    end
    L = T(OLD_L)
    denr = L + zi; deni = -zr
    zrZ, ziZ = O._cdiv_reim(L - zi, zr, denr, deni)
    pr = zero(T); pim = zero(T)
    for c in OLD_C
        pr, pim = O._cmul_reim(pr, pim, zrZ, ziZ)
        pr += T(c)
    end
    den2r, den2i = O._cmul_reim(denr, deni, denr, deni)
    tr, ti = O._cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = O._cdiv_reim(T(O.FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end

function drop_float32_methods!()
    for f in (O.faddeeva_w_upper_reim, O.faddeeva_w_approx_reim), m in methods(f)
        m.sig == Tuple{typeof(f),Float32,Float32} && Base.delete_method(m)
    end
end
function set_variant!(v)
    if v == "base"
        drop_float32_methods!()
        @eval O @inline faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real} = Main.old_upper(zr, zi)
        @eval O @inline faddeeva_w(z::Complex{T}) where {T<:Union{Float32,Float64}} = erfcx(-im * z)
    elseif v == "native-f32"
        drop_float32_methods!()
    else
        v == "src" || error("unknown variant $(v)")
    end
end

spec(ns) = GaussianStrongBeamSpec(; ns=ns, sigz=0.01, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
    beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))
timed(policy, op, base, ondevice) = timed_ops(policy, (op,), base, ondevice)
function timed_ops(policy, ops, base, ondevice)
    rep = ondevice ? Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...) :
                     Phase6DRep((copy(a) for a in coordinate_arrays(base))...)
    sync() = ondevice ? CU.synchronize() : nothing
    for _ in 1:3
        track!(rep, ops, 10; policy=policy); sync()
    end
    ts = Float64[]
    for _ in 1:7
        t0 = time_ns(); track!(rep, ops, 10; policy=policy); sync(); push!(ts, (time_ns() - t0))
    end
    return sort(ts)[4], foldl((h, v) -> hash(reinterpret(UInt64, Float64(v)), h), Array(rep.px); init=UInt64(0))
end
using Random
const BEAM = get(ENV, "U3_BEAM", "matched")
function matched(N, ::Type{T}) where {T}
    rng = Random.Xoshiro(20261211)
    Phase6DRep(T.(110.0e-6 .* randn(rng, N)), T.(1.0e-5 .* randn(rng, N)), T.(12.0e-6 .* randn(rng, N)),
               T.(1.0e-5 .* randn(rng, N)), T.(0.01 .* randn(rng, N)), T.(1.0e-4 .* randn(rng, N)))
end
gpu_util() = strip(read(`nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader`, String))
# The variant is set at top level, BEFORE the measuring loop: a method defined inside a top-level `for` is invisible to
# the rest of that loop (the loop runs in the world age it started in), which is why u3_cost_{base,new,new-wide}.out
# and u3_cost_{src,native-f32,base2}.out (that version) measured src/ under every name (equal px hashes).
const VARIANT = get(ENV, "U3_VARIANTS", "src")
set_variant!(VARIANT)
for v in (VARIANT,)
    for T in (Float64, Float32), ns in (1, 5), N in (100_000, 1_000_000)
        base = BEAM == "matched" ? matched(N, T) : O._contract_default_initial_rep(N, T)
        op = compile_runtime(O._cross_backend_in_precision(spec(ns), T))
        u0 = gpu_util()
        tg, sg = timed(CUDAExecutionPolicy(), op, base, true)
        u1 = gpu_util()
        tc, sc = N == 100_000 ? timed(CPUThreadsExecutionPolicy(), op, base, false) : (NaN, UInt64(0))
        @printf("%-9s %-7s ns %d N %-8d CUDA %8.3f ns/particle/kick (%.3f ms per 10 turns; px hash %016x; GPU util %s before, %s after)   CPU %d threads %8.2f ns/particle/kick (px hash %016x)\n",
                v, T, ns, N, tg / (10 * N * ns), tg / 1e6, sg, u0, u1, Threads.nthreads(), tc / (10 * N * ns), sc)
        flush(stdout)
    end
end
# The whole-line cost (docs/experiences.md, "A fused kernel's registers are its heaviest member's"): a ring of 4
# FODO cells (quadrupoles L 0.5 k1 +-0.36, sextupoles L 0.2, drifts, sector bends L 3 at 2 pi / 16; nst 1, order 2,
# case L's cell) with the strong beam (5 slices) at its end, and the same ring without the beam, one fused CUDA kernel
# per turn; ns per particle per turn, N = 1e6, the matched beam (the ring's optics are not matched to it: it is a cost
# fixture, 10 turns per call, losses none expected at this amplitude).
if get(ENV, "U3_LINE", "1") == "1"
    for T in (Float64, Float32)
        P_(s) = O._cross_backend_in_precision(s, T)
        qf = P_(QuadrupoleSpec(; L=0.5, k1=0.36, nst=1, integrator_order=2, fringe=:none))
        qd = P_(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=1, integrator_order=2, fringe=:none))
        sf = P_(SextupoleSpec(; L=0.2, k2=1.0, nst=1, integrator_order=2, fringe=:none))
        sd = P_(SextupoleSpec(; L=0.2, k2=-2.0, nst=1, integrator_order=2, fringe=:none))
        d18, d20 = P_(DriftSpec(; L=1.8)), P_(DriftSpec(; L=2.0))
        bend = P_(SBendSpec(; L=3.0, angle=2pi / 16, nst=1, integrator_order=2, bend_fringe=true, fringe=:none))
        cell = (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)
        ring = Tuple(compile_runtime(s) for _ in 1:4 for s in cell)
        beam = compile_runtime(P_(spec(5)))
        N = 1_000_000
        base = BEAM == "matched" ? matched(N, T) : O._contract_default_initial_rep(N, T)
        for (label, ops) in (("ring + strong beam (5 slices)", (ring..., beam)), ("ring alone", ring))
            u0 = gpu_util()
            tg, sg = timed_ops(CUDAExecutionPolicy(), ops, base, true)
            u1 = gpu_util()
            @printf("%-9s %-7s LINE %-30s N %d CUDA %8.3f ns/particle/turn (%.3f ms per 10 turns; px hash %016x; GPU util %s before, %s after)\n",
                    VARIANT, T, label, N, tg / (10 * N), tg / 1e6, sg, u0, u1)
            flush(stdout)
        end
    end
end
println("nvidia-smi after: ", replace(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String), "\n" => "; "))

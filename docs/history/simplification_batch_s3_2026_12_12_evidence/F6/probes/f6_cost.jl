# Unit F6 (rounding simplification batch, third session, 2026-12-12), PROBE ONLY: the strong beam's cost on its real
# kernels (unit U3's u3_cost.jl fixtures) for several Float32 Faddeeva variants IN ONE PROCESS (A/B): each variant
# installed by @eval over Octopus's Float32 method AT TOP LEVEL, then measured by a function called at top level, so
# the call runs in the newest world and both backends recompile (a top-level `for` runs in the world age it started
# in: docs/experiences.md). Variants, in order (F6_COST_VARIANTS): base (the tree before unit U3: Weideman N = 32,
# unfused Horner, Johnson's thresholds 4000 / 1e7, evaluated in Float32), src (the committed Float64 evaluation,
# rounded), native (src/'s N = 40 body in Float32) and the f6_candidates.jl names. Per variant: the Float32 kick of
# the 110 x 12 um elliptic beam (1 and 5 slices) on 1e6 matched particles on CUDA, ns per particle per slice kick
# (median of 7 timed calls of 10 turns after 3 warm-ups), with a hash of the tracked px (the variants must differ for
# the @eval to have reached the kernel; `wide` is the committed Float64 evaluation, `src` F6's Float32 method on F6's
# tree and the Float64 evaluation on the base); the Float32 turn of U3's 40-element ring with the 5-slice beam at its end
# and of the ring alone (one fused kernel), ns per particle per turn; and (F6_CPU=1) the CPU kick at 1e5 particles.
# Float64 measured under the first and last variants (its methods untouched: equal hashes expected). nvidia-smi's
# compute processes and the GPU utilization recorded before and after every measurement.
# Run: F6_COST_VARIANTS=base,src,f6_dw22 numactl --cpunodebind=0 --membind=0 jl-F6 --project=. --threads=16 f6_cost.jl
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
include(joinpath(@__DIR__, "f6_variants.jl"))
include(joinpath(@__DIR__, "f6_candidates.jl"))
apps() = replace(strip(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String)), "\n" => "; ")
gpu_util() = strip(read(`nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader`, String))
println("nvidia-smi compute apps before (this process ", getpid(), "): ", apps())

const OLD_L = 4.756828460010884
const OLD_C = (-1.3025521217935973e-12, 3.741291998426988e-12, 8.027224718265558e-12, -2.1544363515424436e-11,
    -5.54421994425347e-11, 1.165792323787329e-10, 4.153751717583809e-10, -5.231007640937868e-10, -3.208014326405717e-9,
    8.124811240461938e-10, 2.3797553774795865e-8, 2.293044236434394e-8, -1.4813078923203715e-7, -4.184076397434344e-7,
    4.255833137983833e-7, 4.401531732076136e-6, 6.821031943091138e-6, -2.1409619205520203e-5, -0.00013075449254951188,
    -0.0002453298026994233, 0.00039259136069880185, 0.0045195411053458034, 0.019006155784844825, 0.05730440352983683,
    0.14060716226893633, 0.2954445107150855, 0.5460139720639329, 0.9019254893647994, 1.3455441692345438,
    1.8256696296324815, 2.2635372999002663, 2.5722534081245687)
"""The tree before unit U3: its device form (N = 32, unfused Horner, Johnson's thresholds 4000 / 1e7) in Float32."""
@inline function f6_old_upper(zr::Float32, zi::Float32)
    T = Float32
    x = abs(zr); y = zi
    if y > T(7) || (x > T(6) && (y > T(0.1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        ispi = T(O.FADDEEVA_WEIDEMAN_INVSQRTPI); xs = zr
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

spec(ns) = GaussianStrongBeamSpec(; ns=ns, sigz=0.01, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
    beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))
function matched(N, ::Type{T}) where {T}
    rng = Random.Xoshiro(20261211)
    Phase6DRep(T.(110.0e-6 .* randn(rng, N)), T.(1.0e-5 .* randn(rng, N)), T.(12.0e-6 .* randn(rng, N)),
               T.(1.0e-5 .* randn(rng, N)), T.(0.01 .* randn(rng, N)), T.(1.0e-4 .* randn(rng, N)))
end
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
function ring_ops(::Type{T}) where {T}
    P_(s) = O._cross_backend_in_precision(s, T)
    qf = P_(QuadrupoleSpec(; L=0.5, k1=0.36, nst=1, integrator_order=2, fringe=:none))
    qd = P_(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=1, integrator_order=2, fringe=:none))
    sf = P_(SextupoleSpec(; L=0.2, k2=1.0, nst=1, integrator_order=2, fringe=:none))
    sd = P_(SextupoleSpec(; L=0.2, k2=-2.0, nst=1, integrator_order=2, fringe=:none))
    d18, d20 = P_(DriftSpec(; L=1.8)), P_(DriftSpec(; L=2.0))
    bend = P_(SBendSpec(; L=3.0, angle=2pi / 16, nst=1, integrator_order=2, bend_fringe=true, fringe=:none))
    cell = (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)
    return Tuple(compile_runtime(s) for _ in 1:4 for s in cell), compile_runtime(P_(spec(5)))
end
const DO_CPU = get(ENV, "F6_CPU", "1") == "1"
function measure(variant, precisions)
    N = 1_000_000
    for T in precisions
        base = matched(N, T)
        for ns in (1, 5)
            op = compile_runtime(O._cross_backend_in_precision(spec(ns), T))
            a0, u0 = apps(), gpu_util()
            tg, sg = timed_ops(CUDAExecutionPolicy(), (op,), base, true)
            u1 = gpu_util()
            @printf("KICK %-14s %-7s slices %d N %d CUDA %7.3f ns/particle/kick (%.3f ms per 10 turns; px hash %016x; GPU util %s -> %s; apps %s)\n",
                    variant, T, ns, N, tg / (10 * N * ns), tg / 1e6, sg, u0, u1, a0)
            flush(stdout)
        end
        ring, beam = ring_ops(T)
        for (label, ops) in (("ring + strong beam (5 slices)", (ring..., beam)), ("ring alone", ring))
            a0, u0 = apps(), gpu_util()
            tg, sg = timed_ops(CUDAExecutionPolicy(), ops, base, true)
            u1 = gpu_util()
            @printf("LINE %-14s %-7s %-30s N %d CUDA %7.3f ns/particle/turn (%.3f ms per 10 turns; px hash %016x; GPU util %s -> %s; apps %s)\n",
                    variant, T, label, N, tg / (10 * N), tg / 1e6, sg, u0, u1, a0)
            flush(stdout)
        end
        if DO_CPU
            Nc = 100_000
            basec = matched(Nc, T)
            for ns in (1, 5)
                op = compile_runtime(O._cross_backend_in_precision(spec(ns), T))
                tc, sc = timed_ops(CPUThreadsExecutionPolicy(), (op,), basec, false)
                @printf("CPU  %-14s %-7s slices %d N %d CPU %d threads %7.2f ns/particle/kick (px hash %016x)\n",
                        variant, T, ns, Nc, Threads.nthreads(), tc / (10 * Nc * ns), sc)
                flush(stdout)
            end
        end
    end
end
# src/'s Float32 method's body (F6's tree), to re-install it after another variant replaced the method
@inline f6_src32(zr::Float32, zi::Float32) = (ax = abs(zr); fma(ax, ax, zi * zi) >= O.FADDEEVA_W32_ASYMPTOTIC_R2 ?
    O._faddeeva_w32_asymptotic(zr, zi) : O._faddeeva_w32_weideman(zr, zi))
function install!(v)
    if v == "base"
        f6_install_w!(:(Main.f6_old_upper))
    elseif v == "wide"
        f6_install_w!(:(Main.f6_wide))
    elseif v == "src"
        isdefined(O, :FADDEEVA_W32_N) ? f6_install_w!(:(Main.f6_src32)) : f6_install_w!(:(Main.f6_wide))
    elseif v == "native"
        f6_install_w!(:(Main.f6_native))
    else
        f6_install_w!(:(Main.$(Symbol(v))))
    end
end
const VARIANTS = split(get(ENV, "F6_COST_VARIANTS", "base,src,f6_dw22"), ",")
# each install and each measurement through `Core.eval`, which runs in the newest world even from inside this loop
for (k, v) in enumerate(VARIANTS)
    precs = (k == 1 || k == length(VARIANTS)) ? (Float32, Float64) : (Float32,)
    Core.eval(Main, :(install!($(String(v)))))
    Core.eval(Main, :(measure($(String(v)), $(precs))))
end
println("nvidia-smi compute apps after: ", apps())

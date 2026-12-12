# rv2_fr_steps.jl (reviewer RV2, 2026-12-12): unit U5's Forest-Ruth set is consistent in T as COEFFICIENTS
# (`_forest_ruth_coefficients(T)`: 2 d1 + 2 d2 == 1, 2 k1 + k2 == 1), but the order-4 kernels apply their products with
# the step, `d1 = c1 * hstep`, `d2 = c2 * hstep`, `k1 = c3 * hstep`, `k2 = c4 * hstep`, each rounded in T. Is the step
# consistent (2 d1 + 2 d2 == hstep, 2 k1 + k2 == hstep in exact arithmetic of the applied values)?
#
#   (a) for T in Float32, Float64: the relative step-sum defects (2 d1 + 2 d2 - h) / h and (2 k1 + k2 - h) / h of the
#       applied values (summed exactly in BigFloat), for case L's steps (L 0.5, 0.2 and 3.0 over nst 1 and 4) and for
#       20000 random steps in [0.01, 5]; beside them the old set's (each constant rounded alone, the base's kernels);
#   (b) the effect on tracking: case L at 8 cells (`_rounding_case_l`'s line, order 4) with its quadrupoles at L = 0.5
#       (case L's, a power of two: the products exact) and at L = 0.37 (k1 L kept), Float32, nst 1 and 4, read by the
#       rounding reader's CPU arm (`_rounding_read`, 400 particles, 20 turns, the element-boundary scale) under three
#       kernels: the tree; the old set (the Float32 helper replaced, in this process only, by the four constants rounded
#       one by one); and the tree's set with the applied steps formed consistently (d2 = hstep / 2 - d1, exact by
#       Sterbenz; k2 = hstep - 2 k1), an `@eval` of the order-4 `track_particle` of `LatticeMagnet` in this process only.
#       Printed per turn 1, 3, 10, 20: the worst coordinate's distance from the 256-bit result in ulps of its scale and
#       "need k" = d / sqrt(P), P = ops x turns (unit U0's census measure, U5's table).
# Usage: julia --project=. --threads=4 rv2_fr_steps.jl [a|b|both] [quadrupole lengths for (b), comma-separated; default 0.5,0.37]
using Octopus, Printf, Random, Logging
const O = Octopus

function step_defects(::Type{T}, h::T, set) where {T}
    c1, c2, c3, c4 = set
    d1 = c1 * h; d2 = c2 * h; k1 = c3 * h; k2 = c4 * h
    B(v) = BigFloat(v)
    dd = setprecision(BigFloat, 512) do
        Float64((2 * B(d1) + 2 * B(d2) - B(h)) / B(h)), Float64((2 * B(k1) + B(k2) - B(h)) / B(h))
    end
    return dd
end
oldset(::Type{T}) where {T} = (T(O._FR_D1), T(O._FR_D2), T(O._FR_K1), T(O._FR_K2))

function part_a()
    println("(a) relative step-sum defects of the applied steps, (2 d1 + 2 d2 - h)/h and (2 k1 + k2 - h)/h, in eps(T)")
    for T in (Float32, Float64)
        new = O._forest_ruth_coefficients(T); old = oldset(T)
        for (L, nst) in ((0.5, 1), (0.5, 4), (0.2, 1), (0.2, 4), (3.0, 1), (3.0, 4), (0.37, 1), (0.37, 4))
            h = T(L) / nst
            dn, kn = step_defects(T, h, new); do_, ko = step_defects(T, h, old)
            @printf("  %-7s L %-5g nst %d hstep %-12s  helper: drift %7.3f kick %7.3f | old set: drift %7.3f kick %7.3f\n",
                    string(T), L, nst, repr(h), dn / eps(T), kn / eps(T), do_ / eps(T), ko / eps(T))
        end
        rng = MersenneTwister(20261212)
        hs = [T(0.01 + 4.99 * rand(rng)) for _ in 1:20000]
        for (name, set) in (("helper", new), ("old set", old))
            D = [step_defects(T, h, set) for h in hs]
            dnz = count(d -> d[1] != 0, D); knz = count(d -> d[2] != 0, D)
            @printf("  %-7s 20000 random hsteps in [0.01, 5], %-8s: drift defect nonzero %5d, max |.| %6.3f eps, mean %+7.4f eps; kick defect nonzero %5d, max |.| %6.3f eps, mean %+7.4f eps\n",
                    string(T), name, dnz, maximum(abs(d[1]) for d in D) / eps(T), sum(d[1] for d in D) / length(D) / eps(T),
                    knz, maximum(abs(d[2]) for d in D) / eps(T), sum(d[2] for d in D) / length(D) / eps(T))
        end
    end
end

function case_l_variant(::Type{T}, ncell::Integer; Lq, nst, order=4) where {T}
    P(s) = O._cross_backend_in_precision(s, T)
    beta0, _ = O.reference_beta_gamma(275.0e9, O.PMASS_EV)
    angle = 2pi / 16
    k1 = 0.36 * 0.5 / Lq
    qf = P(QuadrupoleSpec(; L=Lq, k1=k1, nst=nst, integrator_order=order, fringe=:none))
    qd = P(QuadrupoleSpec(; L=Lq, k1=-k1, nst=nst, integrator_order=order, fringe=:none))
    sf = P(SextupoleSpec(; L=0.2, k2=1.0, nst=nst, integrator_order=order, fringe=:none))
    sd = P(SextupoleSpec(; L=0.2, k2=-2.0, nst=nst, integrator_order=order, fringe=:none))
    d18, d20 = P(DriftSpec(; L=1.8 + (0.5 - Lq))), P(DriftSpec(; L=2.0))
    bend = P(SBendSpec(; L=3.0, angle=angle, nst=nst, integrator_order=order, bend_fringe=true, fringe=:none))
    rf = P(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=O.PMASS_EV,
                            charge=1, phase=0.0))
    return (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 10 * ncell)...)
end

const TURNS = 20
function read_variant(label, Lq, nst)
    el = case_l_variant(Float32, 8; Lq=Lq, nst=nst)
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, Float32; turns=TURNS, arms=:cpu)
    end
    nops = length(el)
    out = String[]
    for t in (1, 3, 10, 20)
        rows = [x for x in r.rows if x.t == t]
        j = argmax([x.d_cpu for x in rows])
        push!(out, @sprintf("t%-2d %6.1f ulps (%s), need %5.2f", t, rows[j].d_cpu, rows[j].c, rows[j].d_cpu / sqrt(nops * t)))
    end
    @printf("  %-34s Lq %-5g nst %d | verified %s, %d violations | %s\n", label, Lq, nst, r.verified, length(r.violations), join(out, " | "))
    flush(stdout)
end

function part_b()
    println("(b) case L at 8 cells, order 4, Float32, CPU arm against the 256-bit reference, the worst coordinate per turn")
    lqs = length(ARGS) >= 2 ? parse.(Float64, split(ARGS[2], ",")) : [0.5, 0.37]
    configs = Tuple((lq, n) for lq in lqs for n in (1, 4))
    for (Lq, nst) in configs
        read_variant("tree", Lq, nst)
    end
    # the old set, in this process only
    @eval O @inline _forest_ruth_coefficients(::Type{Float32}) = (Float32(_FR_D1), Float32(_FR_D2), Float32(_FR_K1), Float32(_FR_K2))
    for (Lq, nst) in configs
        Base.invokelatest(read_variant, "old set (base kernels)", Lq, nst)
    end
    @eval O @inline function _forest_ruth_coefficients(::Type{T}) where {T}
        d1 = T(_FR_D1); k1 = T(_FR_K1)
        return (d1, one(T) / 2 - d1, k1, one(T) - 2 * k1)
    end
    @eval O @inline _forest_ruth_coefficients(::Type{Float32}) = (d1 = Float32(_FR_D1); k1 = Float32(_FR_K1); (d1, 0.5f0 - d1, k1, 1.0f0 - 2 * k1))
    # the applied steps consistent: the order-4 branch of `track_particle(::Symplectic6DMap, ::LatticeMagnet)`
    src = read(joinpath(pkgdir(O), "src", "elements", "lattice_magnets.jl"), String)
    i = first(findfirst("@inline function track_particle(::Symplectic6DMap, elem::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C},", src))
    j = last(findnext("\nend\n", src, i))
    body = src[i:j]
    old = "d1 = c1 * hstep; d2 = c2 * hstep\n            k1 = c3 * hstep; k2 = c4 * hstep"
    occursin(old, body) || error("the order-4 branch's step lines were not found")
    Core.eval(O, Meta.parse(replace(body, old => "d1 = c1 * hstep; d2 = hstep / 2 - d1\n            k1 = c3 * hstep; k2 = hstep - 2 * k1")))
    for (Lq, nst) in configs
        Base.invokelatest(read_variant, "applied steps consistent", Lq, nst)
    end
end

which_ = isempty(ARGS) ? "both" : ARGS[1]
t0 = time()
which_ in ("a", "both") && part_a()
which_ in ("b", "both") && part_b()
@printf("elapsed %.1f s\n", time() - t0)

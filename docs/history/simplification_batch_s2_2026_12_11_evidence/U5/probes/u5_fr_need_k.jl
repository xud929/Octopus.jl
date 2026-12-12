# Unit U5, part A (2026-12-11): the need k on case L, Float32 and Float64, order 4, N = 400, at 1 / 3 / 10 / 20 turns, before
# and after the Forest-Ruth coefficients became one set consistent in T (`_forest_ruth_coefficients`). U0's probe
# (U0/probes/u0_fr_coeff.jl, s1 evidence) re-evaluated four kernel methods by line number; this one needs no seam in a
# kernel: on a tree that has the helper, the reference's set is replaced by a BigFloat method of the helper.
#   reference "as the census builds it": the 256-bit instance's own set (d1 = BigFloat(_FR_D1), d2 = 1/2 - d1, ...);
#   reference "with the T-rounded set": d1 = BigFloat(Float32(_FR_D1)), d2 = 1/2 - d1, ... (Float32 lines only), so the
#     reference integrates the Float32 arm's integrator exactly and the distance is the arm's arithmetic alone.
# On the base tree (no helper) only the first column is meaningful; the second is printed as "n/a".
# Run (CPU only):
#   numactl --cpunodebind=1 --membind=1 <jl-U5> --project=<tree> --threads=4 <this file>
# The census library is U0's (copied to u5_census_lib.jl / u5_seams.jl, re-pointed at the loaded Octopus).
include(joinpath(@__DIR__, "u5_census_lib.jl"))
const HAS_HELPER = isdefined(Octopus, :_forest_ruth_coefficients)
const U5_ROUND32 = Ref(false)
if HAS_HELPER
    @eval Octopus @inline function _forest_ruth_coefficients(::Type{BigFloat})
        d1 = Main.U5_ROUND32[] ? BigFloat(Float32(_FR_D1)) : BigFloat(_FR_D1)
        k1 = Main.U5_ROUND32[] ? BigFloat(Float32(_FR_K1)) : BigFloat(_FR_K1)
        return (d1, one(BigFloat) / 2 - d1, k1, one(BigFloat) - 2 * k1)
    end
end
println("tree: ", pkgdir(Octopus), " | helper: ", HAS_HELPER)
const KTURNS = [1, 3, 10, 20]
function case_l_var(::Type{T}, ncell::Int; nst::Int=1, order::Int=2) where {T}
    P_(s) = O._cross_backend_in_precision(s, T)
    beta0, _ = reference_beta_gamma(275.0e9, PMASS_EV)
    angle = 2pi / 16
    qf = P_(QuadrupoleSpec(; L=0.5, k1=0.36, nst=nst, integrator_order=order, fringe=:none))
    qd = P_(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=nst, integrator_order=order, fringe=:none))
    sf = P_(SextupoleSpec(; L=0.2, k2=1.0, nst=nst, integrator_order=order, fringe=:none))
    sd = P_(SextupoleSpec(; L=0.2, k2=-2.0, nst=nst, integrator_order=order, fringe=:none))
    d18, d20 = P_(DriftSpec(; L=1.8)), P_(DriftSpec(; L=2.0))
    bend = P_(SBendSpec(; L=3.0, angle=angle, nst=nst, integrator_order=order, bend_fringe=true, fringe=:none))
    rf = P_(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV,
                             charge=1, phase=0.0))
    return (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 10 * ncell)...)
end
function fr_main()
    N = 400
    for (cells, nst) in ((8, 1), (32, 1), (32, 4)), T in (Float32, Float64)
        base = O._contract_default_initial_rep(N, T)
        el = case_l_var(T, cells; nst=nst, order=4)
        n = length(el)
        cs = quiet(() -> series(el, CPU, base, KTURNS))
        big_el = bigT(el, T)
        res = Dict{Bool,Any}()
        for r32 in (HAS_HELPER && T === Float32 ? (false, true) : (false,))
            U5_ROUND32[] = r32
            # the design memo keys a BigFloat element's design not at all (formed in its own type), so nothing stale
            R, selem, nops = quiet(() -> ref_snaps(big_el, widen_rep(base, BigFloat), maximum(KTURNS), el))
            res[r32] = (R, selem)
        end
        U5_ROUND32[] = false
        for t in KTURNS
            cells_ = String[]
            for r32 in (false, true)
                if !haskey(res, r32)
                    push!(cells_, (r32 ? "reference with the T-rounded set" : "reference as the census builds it") * ": n/a")
                    continue
                end
                R, selem = res[r32]
                dc = absdist(cs[t], R[t])
                ks = [dc[k][1] / Float64(eps(T(selem[t][k]))) / sqrt(n * t) for k in 1:6]
                j = argmax(ks)
                push!(cells_, @sprintf("%s: need %.3g on %s (d %.4g ulps)", r32 ? "reference with the T-rounded set" : "reference as the census builds it",
                                       ks[j], COORDS[j], dc[j][1] / Float64(eps(T(selem[t][j])))))
            end
            println(@sprintf("FR | case L %d cells nst %d order 4 | %s | N %d | t=%2d | P %5d | ", cells, nst, T, N, t, n * t), join(cells_, " | "))
        end
        flush(stdout)
    end
    println("FR DONE")
end
fr_main()

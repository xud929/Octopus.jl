# U0, C3 cause check (tree 65d772b; CPU only, PROBE ONLY): is the Float32 order-4 accumulation on case L (the need k
# rising with the turns, py) the Forest-Ruth coefficients' rounding to Float32? The kernels form the step's drifts and
# kicks as `T(_FR_D1) * hstep` etc. (src/elements/lattice_magnets.jl:1973-1974, 2065-2066, 2156, 2475-2476) from the Float64
# constants `_FR_*` (:28-32); a 256-bit reference widens the Float64 constants (BigFloat(_FR_D1)), while the Float32 arm
# rounds them to Float32: a code constant the widening through T does not reach (the note's section 3, `SQRTPI`).
# The probe re-evaluates those four methods with `T(_FR_X)` replaced by `Main.u0_fr(T, _FR_X)`: the value itself for
# Float32 and Float64 (the arms unchanged), and for BigFloat the constant rounded through Float32 when U0_ROUND32[] is
# set (a reference whose code constants are the Float32 arm's). The need k (envX 1) is read with both references on the
# Float32 case L lines at order 4, N = 400, 1..20 turns.
include(joinpath(@__DIR__, "u0_census_lib.jl"))
const U0_ROUND32 = Ref(false)
u0_fr(::Type{T}, c) where {T} = T(c)
u0_fr(::Type{BigFloat}, c) = U0_ROUND32[] ? BigFloat(Float32(c)) : BigFloat(c)
let src = read(joinpath(WT, "src/elements/lattice_magnets.jl"), String)
    lines = split(src, '\n')
    n = 0
    for start in (1955, 2061, 2151, 2451)
        stop = findnext(l -> l == "end", lines, start)
        body = join(lines[start:stop], '\n')
        occursin("_FR_", body) || error("no _FR_ constant in the method at line $(start)")
        body = replace(body, r"T\((_FR_[DK][12])\)" => s"Main.u0_fr(T, \1)")
        Core.eval(Octopus, Meta.parse(body))
        n += 1
    end
    println("re-evaluated $(n) methods with the Forest-Ruth constants through u0_fr")
end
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
        for r32 in (false, true)
            U0_ROUND32[] = r32 && T === Float32
            R, selem, nops = quiet(() -> ref_snaps(big_el, widen_rep(base, BigFloat), maximum(KTURNS), el))
            res[r32] = (R, selem)
        end
        U0_ROUND32[] = false
        for t in KTURNS
            cells_ = String[]
            for r32 in (false, true)
                R, selem = res[r32]
                dc = absdist(cs[t], R[t])
                ks = [dc[k][1] / Float64(eps(T(selem[t][k]))) / sqrt(n * t) for k in 1:6]
                j = argmax(ks)
                push!(cells_, @sprintf("%s: need %.3g on %s (d %.4g ulps)", r32 ? "reference with T-rounded FR constants" : "reference as the census builds it",
                                       ks[j], COORDS[j], dc[j][1] / Float64(eps(T(selem[t][j])))))
            end
            println(@sprintf("FR | case L %d cells nst %d order 4 | %s | N %d | t=%2d | P %5d | ", cells, nst, T, N, t, n * t), join(cells_, " | "))
        end
        flush(stdout)
    end
    println("FR DONE")
end
fr_main()

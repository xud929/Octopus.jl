# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_nudge.jl (reviewer RV, 2026-12-12): does the 256-bit
# reference's verification (`_verify_exact_reference`: leaves, the 2^-180 nudge, the 512-bit run) see a data path narrowed
# inside a kernel's code (not a stored leaf)? The witness: the elliptic strong beam of the set (60 x 20 um, eta 0.8),
# Float64, the CPU arm, 400 particles, one turn. (1) as on the tree; (2) the arm's Float64 w(z) degraded by a relative
# 1e-11 (a defect X must see) against the genuine 256-bit w(z); (3) the same degraded arm against a reference whose
# BigFloat w(z) goes through the arm's Float64 function (`@eval`-redefined, the narrowing a Float64-grade helper in the
# BigFloat path would be). Each read prints the reader's verification verdict and the CPU arm's distance from exact.
# Then the nudge check's own quantity on (3), per coordinate: the largest relative output change for the 2^-180 nudge.
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
el = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.5, 0.2), alpha=(0.0, 0.0),
                                                                  sigma=(60.0e-6, 20.0e-6)))
function readit(label)
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, Float64; turns=1, arms=:cpu, n=400)
    end
    d = Dict(row.c => row.d_cpu for row in r.rows if row.t == 1)
    @printf("%-90s verified %-5s violations %d; CPU from exact: x %.3g px %.3g y %.3g py %.3g ulps\n", label, r.verified,
            length(r.violations), d[:x], d[:px], d[:y], d[:py])
    foreach(v -> println("      RED ", first(v, 260)), r.violations)
    return r
end
function nudge_per_coordinate(label)
    base = O._contract_default_initial_rep(16, Float64)
    cpu = O._contract_policy(CPUThreadsBackend)
    out = O._with_exact_reference(Float64) do
        setprecision(BigFloat, 256) do
            bel = O._cross_backend_exact_reference(el, Float64)
            b16 = O._rounding_widen(base, BigFloat)
            tr(rep) = (r = O._rounding_host(rep); O._cross_backend_track!(r, bel, cpu, 1); r)
            r0 = tr(b16)
            res = String[]
            for (k, name) in enumerate(O._COORDINATE_NAMES)
                # the nudge on one input coordinate alone; the response of every output coordinate
                arrays = [copy(a) for a in coordinate_arrays(b16)]
                arrays[k] = map(v -> v * (1 + big(2.0)^-180), arrays[k])
                r1 = tr(O.Phase6DRep(arrays...))
                resp = [maximum(i -> (a = coordinate_arrays(r0)[j][i]; b = coordinate_arrays(r1)[j][i]; (isfinite(a) && a != 0) ? Float64(abs(b - a) / abs(a)) : 0.0),
                                eachindex(coordinate_arrays(r0)[j])) for j in 1:6]
                push!(res, "nudge $(name): " * join(("$(O._COORDINATE_NAMES[j]) $(resp[j] == 0 ? "0" : @sprintf("%.2g", resp[j]))" for j in 1:6), " "))
            end
            res
        end
    end
    println("  per-input nudge responses (largest relative output change), $(label):")
    foreach(s -> println("      ", s), out)
end

readit("(1) the tree as it is")
nudge_per_coordinate("the genuine reference")
# (2) the arm's Float64 w(z) degraded by a relative 1e-11
@eval O @inline faddeeva_w(z::Complex{T}) where {T<:Union{Float32,Float64}} =
    complex(faddeeva_w_approx_reim(real(z), imag(z))...) * T(1 + 1.0e-11)
Base.invokelatest(readit, "(2) the arm's Float64 w(z) off by 1e-11 relative, the genuine 256-bit w(z)")
# (3) the reference's BigFloat w(z) narrowed through the arm's (degraded) Float64 function
@eval O function faddeeva_w(z::Complex{BigFloat})
    return Complex{BigFloat}(faddeeva_w(Complex{Float64}(Float64(real(z)), Float64(imag(z)))))
end
Base.invokelatest(readit, "(3) the same arm against a reference whose BigFloat w(z) is the arm's Float64 function")
Base.invokelatest(nudge_per_coordinate, "the narrowed reference")

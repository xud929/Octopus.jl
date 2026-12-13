# numactl --cpunodebind=1 --membind=1 jl-D --project=. --threads=4 d_scaled_redfirst.jl (unit D, 2026-12-13; the reviewer's
# RV3-10): the scaled exact bound's branch on a synthetic CUDA arm, as rounding_float64.jl's unit-D testset reads it (F7's
# quadrupole at its second turn, the survival gate bypassed through `_ROUNDING_SURVIVAL`, y moved k ulps at turn 2), with
# the scaling as built and then disabled (`_declared_exact_scaled` redefined to false in this process): with it, k = 32768
# green and 2^24 red; without it, 32768 red (the test's red first).
using Octopus, Logging
const O = Octopus
f7 = O._cross_backend_in_precision(QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=0.45e-3, y_offset=0.45e-3), Float64)
function moved(C1, k)
    out = Dict{Int,Any}()
    for (t, rep) in C1
        r = O._rounding_host(rep)
        if t == 2
            a = O.coordinate_arrays(r)[3]
            q = eps(O._rounding_maxabs(rep)[3])
            for i in eachindex(a)
                isfinite(a[i]) && (a[i] += (isodd(i) ? 1 : -1) * k * q)
            end
        end
        out[t] = r
    end
    return out
end
readk(k) = Base.ScopedValues.with(O._ROUNDING_SURVIVAL => (m, t) -> 0.0) do
    with_logger(NullLogger()) do
        O._rounding_read("the scaled branch, y moved $(k) ulps at turn 2", f7, Float64; turns=2, cuda_series=C1 -> moved(C1, k))
    end
end
xy(v) = occursin("CUDA y ", v) && occursin("from the 256-bit result", v)
function show(tag)
    for k in (32768, 2^24)
        r = Base.invokelatest(readk, k)
        println(tag, " k ", k, ": X on CUDA y ", any(xy, r.violations) ? "RED" : "green")
        foreach(v -> println("    RED ", first(v, 260)), filter(xy, r.violations))
        foreach(n -> println("    NOTE ", first(n, 260)), filter(n -> occursin("CUDA y ", n) && occursin("t2", "t$(2)") && occursin("2 turns", n), r.notes))
    end
end
println("# tree ", readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`))
show("scaled as built")
@eval O _declared_exact_scaled(d::DeclaredClass, ::Type{T}, c::Symbol) where {T} = false
@eval O _declared_exact_limit(d::DeclaredClass, ::Type{T}, c::Symbol, envX::Real) where {T} = Float64(_declared_exact(d, T, c))
show("scaling disabled")

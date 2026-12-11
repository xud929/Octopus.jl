# FX2 probe: the partials of a dual element's design from the kernel's forms in the dual type (the value from the
# Float64 formation), against the 256-bit dual formation of 2f4c92c, on every case of the two derivative testsets
# ("A parameter derivative passes the drift-kick route ..." and "A parameter derivative through a stored design
# ..."), plus nested duals (a second derivative) and the R1 probe's cell. Reports the largest partial difference in
# units of the case's largest partial, and each testset bound (central difference, complex step) on the new route.
using Octopus, ForwardDiff, Printf
const O = Octopus
const FD = ForwardDiff
replace_value(x::FD.Dual{T}, v) where {T} = FD.Dual{T}(replace_value(FD.value(x), v), FD.partials(x))
replace_value(x::Real, v) = oftype(x, v)
replace_value(x::Union{Tuple,NamedTuple}, v) = map(replace_value, x, v)
replace_value(::Nothing, ::Nothing) = nothing
primal_arg(a::Tuple) = map(primal_arg, a)
primal_arg(a) = O._primal(a)
const MODE = Ref(:wide)
const PREC = Ref(0)
function newform(::Type{D}, f, args) where {D}
    d = if PREC[] == -1
        f(O._ExactForms(), map(a -> O._design_convert(D, a), args)...)
    elseif PREC[] == 0
        f(O._KernelForms(), map(a -> O._design_convert(D, a), args)...)
    else
        W = O._design_wide(D)
        setprecision(BigFloat, PREC[]) do
            O._design_round(D, f(O._ExactForms(), map(a -> O._design_convert(W, a), args)...))
        end
    end
    P = typeof(O._primal(one(D)))
    p = O._formed_design(P, f, map(primal_arg, args))
    return replace_value(d, p)
end
O.eval(quote
    function _formed_design(::Type{D}, f, args::Tuple) where {D<:$(FD.Dual)}
        $(MODE)[] === :kernel && return $(newform)(D, f, args)
        W = _design_wide(D)
        W === D && return f(_KernelForms(), map(a -> _design_convert(D, a), args)...)
        return setprecision(BigFloat, _DESIGN_PRECISION) do
            _design_round(D, f(_ExactForms(), map(a -> _design_convert(W, a), args)...))
        end
    end
end)
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
cases = (("dk bend angle", p -> SBendSpec(L=1.0, angle=p, nst=4, bend_model=:drift_kick), 0.1),
         ("dk bend order 4 k1", p -> SBendSpec(L=1.0, angle=0.1, k1=p, nst=3, integrator_order=4, bend_model=:drift_kick), 0.3),
         ("dk bend h off K0", p -> SBendSpec(L=1.0, h=p, b0=0.1, nst=4, bend_model=:drift_kick), 0.12),
         ("curved mult K0 h/2", p -> MultipoleSpec(L=1.0, h=0.1, kn=(p,), nst=4), 0.05),
         ("curved mult K0 tie", p -> MultipoleSpec(L=0.1, h=1.0, kn=(p,), nst=4), 1.5),
         ("curved quad K0 k1", p -> QuadrupoleSpec(L=0.5, k1=p, h=0.05, kn=(0.05,), nst=2), 0.1),
         ("curved mult order 4 k2", p -> MultipoleSpec(L=1.0, h=0.1, kn=(0.1, 0.2, p), nst=4, integrator_order=4), 2.0),
         ("exact bend order 4 angle", p -> SBendSpec(L=1.0, angle=p, k1=0.3, nst=3, integrator_order=4), 0.1),
         ("exact bend b0", p -> SBendSpec(L=1.0, h=0.1, b0=p, kn=(0.0, 0.2), nst=4), 0.12),
         ("weak field b0", p -> SBendSpec(L=0.5, h=0.3, b0=p, bend_fringe=false), 0.1),
         ("straight-frame b0", p -> SBendSpec(L=1.0, h=0.0, b0=p, k1=0.2, nst=2, integrator_order=4), 0.1),
         ("dk order 4 angle", p -> SBendSpec(L=1.0, angle=p, nst=3, integrator_order=4, bend_model=:drift_kick), 0.1),
         ("dk order 2 h", p -> SBendSpec(L=1.0, h=p, b0=0.1, nst=4, bend_model=:drift_kick), 0.12),
         ("b0 through 0 quad", p -> QuadrupoleSpec(L=0.5, k1=0.3, b0=p, nst=4), 0.0),
         ("b0 through 0 curved", p -> SBendSpec(L=1.0, h=0.1, b0=p, nst=4), 0.0),
         ("R1 cell bend h=b0", p -> SBendSpec(L=1.1, h=p, b0=p, k1=0.3, e1=0.05, e2=0.05, nst=4, integrator_order=4), 0.18),
         ("arc bend dk o4 angle", p -> SBendSpec(L=2.0, angle=p, k1=-0.05, k2=0.3, nst=4, integrator_order=4, bend_model=:drift_kick), 2pi / 32),
         ("arc bend exact o4 angle", p -> SBendSpec(L=2.0, angle=p, k1=-0.05, k2=0.3, nst=4, integrator_order=4), 2pi / 32))
partial(v) = v isa FD.Dual ? FD.partials(v)[1] : zero(v)
@printf("%-26s %12s %12s %12s %12s %10s\n", "case", "new-old/sc", "cs-new/sc", "cs-old/sc", "fd-new rel", "2nd rel")
PREC[] = parse(Int, get(ENV, "FX2_PREC", "0"))
println("partials precision ", PREC[] == 0 ? "kernel forms in the dual type" : PREC[] == -1 ? "exact forms in the dual type" : PREC[])
for (label, f, p0) in cases
    g(p) = compile_runtime(f(p))(u0...)
    res = Dict{Symbol,Any}()
    for mode in (:wide, :kernel)
        MODE[] = mode
        plus = g(FD.Dual(p0, 1.0))
        v = g(p0)
        @assert all(k -> FD.value(plus[k]) == v[k] || iszero(p0), 1:6) "value $(label) $(mode)"
        d2 = FD.derivative(p -> FD.derivative(q -> g(q)[2], p), p0)
        res[mode] = ([partial(plus[k]) for k in 1:5], d2)
    end
    zc = compile_runtime(f(complex(p0, 1.0e-20)))(complex.(u0)...)
    cs = [imag(zc[k]) / 1.0e-20 for k in 1:5]
    δ = 1.0e-6 * max(abs(p0), 0.1)
    lo, hi = g(p0 - δ), g(p0 + δ)
    fdv = [(hi[k] - lo[k]) / (2δ) for k in 1:5]
    old, new = res[:wide][1], res[:kernel][1]
    sc = maximum(abs, old)
    fdworst = maximum(k -> abs(new[k] - fdv[k]) / (1.0e-9 + 1.0e-6 * abs(new[k])), 1:5)  # <= 1 passes
    @printf("%-26s %12.3e %12.3e %12.3e %12.3e %10.3e\n", label, maximum(abs, new .- old) / sc,
            maximum(abs, cs .- new) / sc, maximum(abs, cs .- old) / sc, fdworst,
            abs(res[:kernel][2] - res[:wide][2]) / max(abs(res[:wide][2]), 1e-300))
end

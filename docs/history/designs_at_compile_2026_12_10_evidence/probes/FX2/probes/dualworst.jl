# FX2 probe: the sweep's worst second derivative (dualsweep.jl) against a 256-bit reference: the BigFloat element's
# nested-dual derivative (its own design, formed in its type), so each route's distance from exact is read, not
# only their distance from each other.
using Octopus, ForwardDiff, Printf
const O = Octopus
const FD = ForwardDiff
const MODE = Ref(:new)
O.eval(quote
    function _formed_design(::Type{D}, f, args::Tuple) where {D<:$(FD.Dual)}
        P = typeof(_primal(zero(D)))
        _design_wide(P) === P && return f(_KernelForms(), map(a -> _design_convert(D, a), args)...)
        $(MODE)[] === :wide && return _formed_design_wide(D, f, args)
        value = _formed_design(P, f, _design_primal(args))
        partials = $(MODE)[] === :exactf64 ? f(_ExactForms(), map(a -> _design_convert(D, a), args)...) :
                   $(MODE)[] === :big128 ? setprecision(BigFloat, 128) do
                       _design_round(D, f(_ExactForms(), map(a -> _design_convert(_design_wide(D), a), args)...))
                   end : _design_partials(D, f, args)
        return _design_with_value(partials, value)
    end
end)
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
pd(c) = c isa FD.Dual ? FD.partials(c)[1] : zero(c)
for (h, b0, L, k1, nst, order) in ((-0.004725655648925987, -0.009424333319669076, 0.3, 0.556938215264348, 3, 2),
                                   (0.1, 0.1, 1.0, 0.3, 3, 4), (0.18, 0.18, 1.1, 0.3, 4, 4))
    mk(p, T) = O._cross_backend_in_precision(SBendSpec(L=L, h=p, b0=b0, k1=k1, nst=nst, integrator_order=order,
                                                       bend_fringe=false), T)
    r = Dict{Symbol,Vector{Float64}}()
    for m in (:new, :wide, :exactf64, :big128)
        MODE[] = m
        r[m] = [Float64(pd(pd(c))) for c in compile_runtime(mk(FD.Dual(FD.Dual(h, 1.0), 1.0), Float64))(u0...)]
    end
    ref = setprecision(BigFloat, 256) do
        hb = big(h)
        op = O._lattice_magnet(SBendSpec(L=big(L), h=FD.Dual(FD.Dual(hb, big(1.0)), big(1.0)), b0=big(b0), k1=big(k1), nst=nst,
                                         integrator_order=order, bend_fringe=false), Symplectic6DMap(),
                               FD.Dual{Nothing,FD.Dual{Nothing,BigFloat,1},1})
        [pd(pd(c)) for c in op(big.(u0)...)]
    end
    s = Float64(maximum(abs, ref))
    @printf("h %.4g b0 %.4g L %.2g: second derivatives' distance from the 256-bit element, of the largest: kernel forms %.3e, wide %.3e, exact forms in Float64 %.3e, 128-bit %.3e\n",
            h, b0, L, (maximum(abs, r[m] .- Float64.(ref)) / s for m in (:new, :wide, :exactf64, :big128))...)
    for m in (:new, :exactf64, :big128)
        MODE[] = m
        x = FD.Dual(FD.Dual(h * (1 + 1e-9), 1.0), 1.0)
        compile_runtime(mk(x, Float64))
        t = minimum(@elapsed(compile_runtime(mk(FD.Dual(FD.Dual(h * (1 + i * 1e-12), 1.0), 1.0), Float64))) for i in 1:20)
        t1 = minimum(@elapsed(compile_runtime(mk(FD.Dual(h * (1 + i * 1e-12), 1.0), Float64))) for i in 1:20)
        @printf("   %-9s compile: dual %.1f us, nested %.1f us (fresh values)\n", m, t1 * 1e6, t * 1e6)
    end
end

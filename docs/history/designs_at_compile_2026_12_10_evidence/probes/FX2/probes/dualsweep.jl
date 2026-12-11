# FX2 probe: a random sweep of exact bends (the route whose dual partials come from the kernel's forms): the tracked
# first derivative (one dual) and second derivative (nested) of all six coordinates in h, b0 and L, this tree's
# route against the 256-bit dual formation (`_formed_design_wide`, 2f4c92c's route), in units of the case's largest
# derivative. 300 bends: h, b0 over the regimes (sector, departure, weak, b0 = 2h band, straight frame), L, nst,
# integrator order, k1.
using Octopus, ForwardDiff, Random, Printf
const O = Octopus
const FD = ForwardDiff
const MODE = Ref(:new)
O.eval(quote
    function _formed_design(::Type{D}, f, args::Tuple) where {D<:$(FD.Dual)}
        $(MODE)[] === :wide && return _formed_design_wide(D, f, args)
        P = typeof(_primal(zero(D)))
        value = _formed_design(P, f, _design_primal(args))
        value === nothing && return nothing
        partials = _design_partials(D, f, args)
        partials === nothing && return _formed_design_wide(D, f, args)
        return _design_with_value(partials, value)
    end
end)
rng = Random.Xoshiro(91)
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
w1 = 0.0; w2 = 0.0; worst1 = ""; worst2 = ""
n = 0
for i in 1:300
    L = rand(rng, (0.3, 0.5, 1.0, 2.0)); h = (rand(rng) < 0.15 ? 0.0 : (rand(rng) < 0.5 ? 1 : -1) * 10.0^(-3 + 3 * rand(rng)) / L)
    r = rand(rng)
    b0 = h == 0 ? 0.05 + 0.3 * rand(rng) : r < 0.3 ? h : r < 0.5 ? h * (0.5 + 2 * rand(rng)) : r < 0.65 ? 2h * (1 + 0.04 * randn(rng)) : h * rand(rng)
    k1 = rand(rng) < 0.5 ? 0.0 : randn(rng); nst = rand(rng, 1:4); order = rand(rng, (2, 4))
    which = rand(rng, (:h, :b0, :L))
    mk(p) = SBendSpec(L=which === :L ? p : L, h=which === :h ? p : h, b0=which === :b0 ? p : b0, k1=k1, nst=nst,
                      integrator_order=order, bend_fringe=false)
    p0 = which === :h ? h : which === :b0 ? b0 : L
    (which === :h && h == 0) && continue
    compile_runtime(mk(p0)) isa O.LatticeMagnet || continue
    typeof(compile_runtime(mk(p0))).parameters[9] === true || continue
    res = map((:new, :wide)) do m
        MODE[] = m
        pd(c) = c isa FD.Dual ? FD.partials(c)[1] : 0.0
        d1 = [pd(c) for c in compile_runtime(mk(FD.Dual(p0, 1.0)))(u0...)]
        d2 = [pd(pd(c)) for c in compile_runtime(mk(FD.Dual(FD.Dual(p0, 1.0), 1.0)))(u0...)]
        (d1, d2)
    end
    s1 = maximum(abs, res[2][1]); s2 = maximum(abs, res[2][2])
    e1 = maximum(abs, res[1][1] .- res[2][1]) / s1
    e2 = s2 == 0 ? 0.0 : maximum(abs, res[1][2] .- res[2][2]) / s2
    global n += 1
    e1 > w1 && (global w1 = e1; global worst1 = "h=$h b0=$b0 L=$L k1=$k1 nst=$nst order=$order in $which")
    e2 > w2 && (global w2 = e2; global worst2 = "h=$h b0=$b0 L=$L k1=$k1 nst=$nst order=$order in $which")
end
@printf("exact bends swept: %d\nfirst derivatives: worst %.3e of the largest (%s)\nsecond derivatives: worst %.3e of the largest (%s)\n",
        n, w1, worst1, w2, worst2)

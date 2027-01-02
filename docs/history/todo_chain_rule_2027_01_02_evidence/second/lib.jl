# The author's adapted helpers, with the verdict of four rules for each link: `agree` (the patch), `compiled` and
# `followed` (each exit alone), `strict` (1e-10 + 4 eps on the partials, against the last cavity as compiled) and `local_` (strict, plus
# the roundoff of a declared quotient e0/mc2, which is not carried along the line).
# Shared helpers of the rule review. `walk` repeats the loop of `_validate_reference_chain` over thin and PTC
# specs with the package's own functions and returns every link's numbers. `go` is the real task.
using Octopus, ForwardDiff, Printf, Random
const O, FD = Octopus, ForwardDiff
const F = 394e6
const AT0 = (0.003, 0.002, -0.0001, -0.0003, 0.0, 0.002)       # on the RF phase
const GEN = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
D(x, p...) = FD.Dual(x, p...)
acc(a, phi; g=3.0, kw...) = ThinAcceleratingCavitySpec(F; strength=a, gamma0=g, phase=phi, kw...)
ring(g; a=0.02, phase=0.2, kw...) = ThinRFCavitySpec(F; strength=a, gamma0=g, phase=phase, kw...)
vacc(v, phi; e0, mc2, kw...) = ThinAcceleratingCavitySpec(F; voltage=v, e0=e0, mc2=mc2, phase=phi, kw...)
vring(e0, mc2; v=1e7, phase=0.2, kw...) = ThinRFCavitySpec(F; voltage=v, e0=e0, mc2=mc2, phase=phase, kw...)
ptc(g; a=0.02, kw...) = RFCavitySpec(; L=0.25, frequency=F, strength=a, gamma0=g, kw...)
g1(spec) = compile_runtime(spec).gamma1
function go(line; u=GEN, T=promote_type(map(numeric_type, line)...), context=nothing, turns=1, kw...)
    r = Phase6DRep(map(v -> [T(v)], u)...)
    text = try
        if context === nothing
            execute!(TrackingTask(line; kw...), r; turns)
        else
            Base.ScopedValues.with(() -> execute!(TrackingTask(line; kw...), r; turns), O._REFERENCE_CONTEXT => context)
        end
        "ACCEPTED"
    catch e
        e isa InterruptException && rethrow()
        sprint(showerror, e)
    end
    return text, r[1]
end
short(t) = t == "ACCEPTED" ? t : occursin("their derivatives differ", t) ? "refused (derivatives differ)" : first(replace(t, "\n" => " "), 220)
# all partials of a (nested) dual, by order of appearance
comps(x::FD.Dual) = Float64[comps(FD.value(x)); reduce(vcat, map(comps, collect(FD.partials(x).values)))]
comps(x) = [Float64(x)]
const X = Base.get_extension(Octopus, :OctopusForwardDiffExt)
bound(x) = X._fd_each(v -> v.e, x)
number(x) = X._fd_each(v -> v.x, x)
const RULE = Symbol(get(ENV, "RULE", "agree"))
function link(spec, ref=nothing)
    if O._is_thin_reference_cavity(kind(spec))
        op = compile_runtime(spec)
        g = O._chain_number(op.gamma0)
        e = max(Float64(eps(float(typeof(real(op.gamma0))))), O._declared_reference_eps(spec))
        return (; g, e, exit=op isa O.ThinAcceleratingCavity ? O._turn_exit_gamma(op) : g, terms=O._chain_terms(g, op, spec, ref), acc=op isa O.ThinAcceleratingCavity,
                as_compiled=op isa O.ThinAcceleratingCavity ? O._chain_number(op.gamma1) : g)
    end
    g, e = O._ptc_chain_gamma(spec, ref)
    return (; g, e=max(e, O._declared_reference_eps(spec)), exit=g, terms=O._chain_terms(g, nothing, spec, ref), acc=false, as_compiled=g)
end
plus(x, rtol) = X._fd_each(v -> X._Rounded(v.x, v.e + rtol*abs(v.x)), x)
within(a, b) = X._fd_partials_vanish(a - b)
bare(x) = X._fd_each(v -> X._Rounded(v, 0.0), x)
# the local rule: an energy declared as e0/mc2 is good to `LOCAL` roundings of its two terms, and nothing else is excused
const LOCAL = 4
lsize(x) = X._fd_each(abs, O._chain_number(x))
function local_size(spec, g)
    e0, mc2 = O._turn_nominal(O.getparam(spec, :e0, nothing)), O._turn_nominal(O.getparam(spec, :mc2, nothing))
    (e0 === nothing || !(g isa FD.Dual)) && return zero(lsize(g))
    m = lsize(mc2)
    return lsize(e0)/(2O._primal(m) - m)
end
function walk(specs)
    out = []
    running, last_, pe, prevsize, compiled_ = nothing, nothing, 0.0, 0.0, nothing
    for spec in specs
        l = link(spec)
        own = l.e*LOCAL*local_size(spec, l.g)
        if running !== nothing
            v0, v1 = O._chain_value(l.g), O._chain_value(running)
            ok = abs(v0 - v1)/v1 <= O._cavity_reference_rtol(l.e, pe)
            near = O._chain_near(l.terms)
            agree = O._chain_derivatives_agree(near, last_, l.e, pe)
            rtol = O._cavity_reference_rtol(l.e, pe); a = something(near, X._Rounded(0))
            compiled, followed = last_ === nothing ? (agree, agree) : map(b -> within(plus(a, rtol), plus(b, rtol)), last_)
            b = last_ === nothing ? X._Rounded(0) : first(last_); f = last_ === nothing ? X._Rounded(0) : last_[2]
            strict = within(plus(bare(l.g), rtol), plus(bare(compiled_), rtol))
            # a + own*(±1): the quotient's rounding, as an error bound
            lo = X._fd_each((x, s) -> X._Rounded(x, rtol*abs(x) + s), promote(l.g, own + prevsize)...)
            local_ = within(lo, plus(bare(compiled_), rtol))
            verdict = (; new=agree, agree, strict, local_, compiled, followed)[RULE]
            D_ = a - b
            push!(out, (; ok, agree=verdict, new=agree, strict, local_, compiled, followed, d=number(D_), a=number(a + 0*b), b=number(b + 0*a),
                        f=number(f + 0*a), bc=bound(a - b), bf=bound(a - f), S=bound(D_)/(16*max(l.e, pe)), e=max(l.e, pe), q=0.0))
        end
        last_ = O._chain_leave(l.terms, last_)
        prevsize = l.acc ? zero(own) : own
        running, pe, compiled_ = l.exit, l.e, l.as_compiled
    end
    return out
end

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
function link(spec)
    thin = O._is_thin_reference_cavity(kind(spec))
    if thin
        op = compile_runtime(spec)
        g = O._chain_number(op.gamma0)
        e = max(Float64(eps(float(typeof(real(op.gamma0))))), O._declared_reference_eps(spec))
        isacc = op isa O.ThinAcceleratingCavity
        return (; g, e, exit=isacc ? O._turn_exit_gamma(op) : g, gain=isacc ? O._chain_gain(op) : nothing, size=O._chain_declared_size(spec, g))
    end
    g, e = O._ptc_chain_gamma(spec, nothing)
    return (; g, e=max(e, O._declared_reference_eps(spec)), exit=g, gain=nothing, size=O._chain_declared_size(spec, g))
end
# -> vector of (accepted, mismatch, allowed, S) for links 2..n
function walk(specs)
    out = []
    running, carried, pe = nothing, nothing, 0.0
    for spec in specs
        l = link(spec)
        if running !== nothing
            v0, v1 = O._chain_value(l.g), O._chain_value(running)
            ok = abs(v0 - v1)/v1 <= O._cavity_reference_rtol(l.e, pe)
            agree = O._chain_derivatives_agree(l.g, running, l.size, carried, l.e, pe)
            S = something(l.size, abs(v0)) + something(carried, abs(v1))
            push!(out, (; ok, agree, d=l.g - running, a=l.g, b=running, S, e=max(l.e, pe)))
        end
        carried = O._chain_advance(O._chain_larger(l.size, carried), l.gain)
        running, pe = l.exit, l.e
    end
    return out
end

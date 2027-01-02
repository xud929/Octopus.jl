# The helpers of both reviews for the strict rule. Every named verdict of the second review is the rule of the tree.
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
# One link as the check sees it: the declared energy, the exit, and e0 with mc2 beside a voltage.
function link(spec, ref=nothing)
    acc = false
    if O._is_thin_reference_cavity(kind(spec))
        op = compile_runtime(spec)
        g, acc = O._chain_number(op.gamma0), op isa O.ThinAcceleratingCavity
        e = Float64(eps(float(typeof(real(op.gamma0)))))
        exit = O._chain_exit(op)
    else
        g, e = O._ptc_chain_gamma(spec, ref)
        exit = g
    end
    declared = O._primal(g) === g ? nothing : (e0=O._turn_nominal(O.getparam(spec, :e0)), mc2=O._turn_nominal(O.getparam(spec, :mc2)))
    return (; g, e=max(e, O._declared_reference_eps(spec)), exit, declared, acc)
end
over(f, x::FD.Dual{T}) where {T} = FD.Dual{T}(over(f, FD.value(x)), FD.Partials(map(y -> over(f, y), FD.partials(x).values)))
over(f, x) = f(x)
# -> vector for links 2..n: ok (the values agree), agree (the partials do), d = a - b, the energies a and b, S scaled so
# that 16*e*S is the tolerance of the first clause, and q, the largest mismatch over the tolerance that serves it best.
function walk(specs)
    out = []
    running, pe = nothing, 0.0
    for spec in specs
        l = link(spec)
        if running !== nothing
            v0, v1 = O._chain_value(l.g), O._chain_value(running)
            ok = abs(v0 - v1)/v1 <= O._cavity_reference_rtol(l.e, pe)
            agree = O._chain_derivatives_agree(l.g, running, l.declared, l.e, pe)
            a, b = promote(l.g, running); tol = O._cavity_reference_rtol(l.e, pe)
            ca, cb = comps(a), comps(b)
            r(x, y, t) = x == y ? 0.0 : abs(x - y)/(t*(abs(x) + abs(y)))
            q = r.(ca, cb, tol)
            if l.declared !== nothing && l.declared.e0 !== nothing
                _, x, y = promote(l.g, l.declared.e0, running*l.declared.mc2)
                q = min.(q, r.(comps(x), comps(y), 4l.e))
            end
            e = max(l.e, pe)
            push!(out, (; ok, agree, new=agree, strict=agree, local_=agree, compiled=agree, followed=agree, d=a - b, a, b,
                        S=(over(abs, a) + over(abs, b))*(tol/16e), e, q=maximum(q)))
        end
        running, pe = l.exit, l.e
    end
    return out
end

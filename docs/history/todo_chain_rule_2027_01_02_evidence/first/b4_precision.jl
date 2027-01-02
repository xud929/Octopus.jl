# False refusal: the residue was formed in Float32, two links later both neighbours are Float64.
include("lib.jl")
T = typeof(D(1.0, 1.0))
m = D(938.27208816f6, 1f0)
bad = Float32[]
for g in Float32.(20:3000) ./ 10f0
    first_ = vring(g*m, m)
    gg = compile_runtime(first_).gamma0
    v = O._primal(gg)
    l = (first_, ring(gg), ring(v; numeric_type=T))
    ws = walk(l)
    all(w -> w.ok && w.agree, ws) || push!(bad, g)
end
println("Float32 e0 = g*m, mc2 = m, then gamma0 = compile_runtime(first).gamma0, then the plain number: refused for ", length(bad), " of ", length(20:3000))
if !isempty(bad)
    g = bad[1]
    f = vring(g*m, m); gg = compile_runtime(f).gamma0
    println("g=$g gamma0=$gg")
    println(" task, three links: ", short(first(go((f, ring(gg), ring(O._primal(gg); numeric_type=T))))))
    println(" task, without the middle one: ", short(first(go((f, ring(O._primal(gg); numeric_type=T))))))
    nm(h) = (mm = 938.27208816f6*(1f0 + h); vring(g*mm, mm))
    println(" numeric lines at mc2*(1+h), h = 0, 1e-3, 0.5: ", [short(first(go((nm(h), ring(O._primal(gg)), ring(O._primal(gg)))))) for h in (0f0, 1f-3, 0.5f0)])
end
# live and static use the same rule
if !isempty(bad)
    g = bad[1]; f = vring(g*m, m); gg = compile_runtime(f).gamma0; v = O._primal(gg)
    println(" live: ", short(first(go((ring(TurnValue([v]; name="g", nominal=v); numeric_type=T), f, ring(gg), ring(v; numeric_type=T))))))
end

# s_ir_closure.jl (unit S, 2026-12-13; lead RV2-13 (c)): the Float32 Faddeeva function's host-IR check, the base's text (the
# function's IR alone) and dump_module=true against the invoked closure (the testset's), on the tree as it is and with
# a helper planted @noinline holding a double operation (an @eval in this process only).
# Usage: julia --project=. s_ir_closure.jl
using Octopus, InteractiveUtils
# every method instance the optimized code of f(types...) invokes, transitively (the helpers that did not inline)
function invoked_closure(f, types)
    out = Tuple{Any,Any}[(f, types)]
    seen = Set{Any}([Tuple{typeof(f),types.parameters...}])
    i = 1
    while i <= length(out)
        g, ts = out[i]; i += 1
        for (ci, _) in code_typed(g, ts; optimize=true), st in ci.code
            st isa Expr && st.head === :invoke || continue
            x = st.args[1]
            mi = x isa Core.CodeInstance ? x.def : x
            mi isa Core.MethodInstance || continue
            sig = mi.specTypes
            sig in seen && continue
            push!(seen, sig)
            ft = sig.parameters[1]
            isdefined(ft, :instance) || continue
            push!(out, (ft.instance, Tuple{sig.parameters[2:end]...}))
        end
    end
    return out
end
println(invoked_closure(faddeeva_w_upper_reim, Tuple{Float32,Float32}))
@eval Octopus @noinline _faddeeva_two_sum(a::Float32, b) = (s = Float32(sqrt(Float64(a) * Float64(b) + 1.0e-300) + a + b); bb = s - a; (s, (a - (s - bb)) + (b - bb)))
c = invoked_closure(faddeeva_w_upper_reim, Tuple{Float32,Float32})
println(c)
for (g, ts) in c
    ir = sprint(io -> code_llvm(io, g, ts; debuginfo=:none))
    println(g, " ", ts, " double: ", occursin("double", ir))
end
ir = sprint(io -> code_llvm(io, faddeeva_w_upper_reim, (Float32, Float32); debuginfo=:none))
println("the base check's text: double ", occursin("double", ir))
ir = sprint(io -> code_llvm(io, faddeeva_w_upper_reim, (Float32, Float32); debuginfo=:none, dump_module=true))
println("dump_module: double ", occursin("double", ir))

# U4 · Suite parser and definition-time draws

c598718601604db2a4f2aa25c6b1782f

Start 1798831847
End 1798831891

Read `test/suite_structure.jl:1–218` and `test/suite/core.jl:1953–2001` in full. `git rev-parse HEAD` returned `bd71f8d8a3e38c9a2ef189e2bdf2fd5752a48572` and `git status --porcelain` was empty before and after. Used Julia 1.12.4, one Julia thread, one OpenBLAS thread, a private first depot and CUDA hidden. Executed the parser and scanner against synthetic inputs.

### LEAD U4-1 [Moderate, confidence high] test/suite/core.jl:1978

Claim: Nine definitions consumed a default draw at load time without a scanner report, including methods on callable receivers and stored callbacks.
Mechanism: `suite_units` retains the complete expression at `test/suite_structure.jl:148`. The typed fixture checks deferred bodies and return annotations but lacks a type expression that draws while Julia constructs the method. The scanner misses that execution boundary even when the unit retains `rand`.
Repro: Run the command below. Cases 1–7 and 17–18 each gave `(1,0,0)` for definition draws, additional call draws and scanner reports.

```sh
julia --startup-file=no --project=. - <<'JL'
using Random
include("test/suite_structure.jl")
include("test/parallel_driver.jl")
println((VERSION,Threads.nthreads()))
for (def, use) in [
 ("f(::typeof(rand()))::Float64 = 1.0", "f(1.0)"),
 ("function f(::typeof(rand())); 1.0; end", "f(1.0)"),
 ("@inline f(x::typeof(rand())) = x","f(1.0)"),
 ("begin f(x::typeof(rand())) = x end","f(1.0)"),
 ("global f(x::typeof(rand())) = x","f(1.0)"),
 ("(v::Op{typeof(rand())})(x) = x","Op{Float64}()(1.0)"),
 ("function (::Op{typeof(rand())})(x); x; end","Op{Float64}()(1.0)"),
 ("a::Float64 = rand()", "a"),
 ("const a::Float64 = rand()", "a"),
 ("((v::Op{T})(x::T)::typeof(rand())) where T = x","Op{Float64}()(1.0)"),
 ("f(::Float64)::typeof(rand()) = 1.0","f(1.0)"),
 ("@inline f(x::Float64) = rand()","f(1.0)"),
 ("f(x = rand()) = x", "f()"),
 ("f(x::typeof(rand(rng))) = x","f(1.0)"),
 ("callback = x -> rand()", "callback(1.0)"),
 ("callback = function (x); rand(); end", "callback(1.0)"),
 ("callback = function (::typeof(rand())); 1.0; end","callback(1.0)"),
 ("callback = (x::typeof(rand())) -> x","callback(1.0)")]
 m = Module()
 Core.eval(m, :(using Random))
 Core.eval(m, :(struct Op{T} end))
 Core.eval(m, :(const rng = Xoshiro(7)))
 u = only(suite_units(def))
 hits = pw_rng_escapes(Dict("probe.jl"=>[u]))
 Random.seed!(991)
 states = [copy(Random.default_rng())]
 for _ in 1:3
     rand()
     push!(states,copy(Random.default_rng()))
 end
 draws() = findfirst(==(copy(Random.default_rng())), states)-1
 Random.seed!(991)
 seed = copy(Random.get_tls_seed())
 try
     Core.eval(m,u.expr)
     @assert seed == Random.get_tls_seed()
     n = draws()
     Core.eval(m,Meta.parse(use))
     @assert seed == Random.get_tls_seed()
     println((def,u.kind,u.name,:rand in unit_symbols(u),n,draws()-n,length(hits)))
 catch e
     println((def,e))
 end
end
JL
```

## Controls and limits

All 18 statements yielded one unit containing `:rand` and preserved the task seed at both observations. The two typed bindings gave `(1,0,1)`. Cases 10–13 and 15–16 gave `(0,1,0)`. The explicit generator gave `(0,0,0)`. Both receiver definitions and the receiver return control were classified as `:method` with owner name `Op` at `test/suite_structure.jl:83–87`. An initial receiver control omitted the parentheses around the annotated signature and Julia threw `UndefVarError` for `T`. The corrected case 10 scopes `where T` around the whole signature.

The scanner was exercised as a consumer. Its implementation, the full suite, GPU execution and a modified candidate were outside this unit.

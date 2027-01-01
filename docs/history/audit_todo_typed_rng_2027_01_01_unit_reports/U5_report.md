# U5 — Typed assignments and method definitions

3e9c1950d20840e9b04c0baf9725998f

Unix start 1798787772, end 1798787824. Clean isolated checkout at `b299ecb86e26d072857bf493cebff44e3909adb3` before and after. Read `test/parallel_driver.jl:1180–1238` line by line. Executed isolated Julia 1.12.4 probes with one thread, a private first depot and CUDA hidden. No suite or GPU execution under the review budget.

### LEAD U5-1 [Moderate, confidence high] test/parallel_driver.jl:1194
Claim: Typed assignments and typed constants consume a draw at load time without a diagnostic.
Mechanism: `_pw_is_definition` skips any `::` left side. Julia parses a typed binding with a symbol under `::` and a typed method with a call there. The `const` handler delegates to the same test.
Repro: Run the command below. Rows 1–5 give `(draws, reports)` of `(1,1), (1,0), (1,1), (1,0), (1,1)`.

### LEAD U5-2 [Minor, confidence high] test/parallel_driver.jl:1215
Claim: Outside the initial hypothesis, wrapped method definitions and assigned closures can trigger a diagnostic for a deferred draw.
Mechanism: Line 1233 filters only the outer expression. The recursive call visits bodies under `begin`, `global` and arrow expressions. The typed assignment bug currently masks this for typed closure bindings.
Repro: Run the command below. Rows 12–14 each yield `(0,1)`. Rows 15–16 give `(0,0)` and row 17 gives `(1,0)` for an eager draw before returning a closure.

### LEAD U5-3 [Minor, confidence high] test/parallel_driver.jl:1233
Claim: Outside the initial hypothesis, a draw in the argument type of a method can execute at definition time without a diagnostic.
Mechanism: The filter skips the entire method, including its argument type expression.
Repro: Run the command below. Row 18 yields `(1,0)`. The return annotation and default argument controls in rows 19–20 each yield `(0,0)`.

## Execution and clean controls

Rows 6–10 cover ordinary, annotated, `where`, long-form and `@inline` methods. Each yielded `(0,0)`. The explicit generator in row 11 also yielded `(0,0)`. `Meta.show_sexpr(u.expr)` exposed the left-side distinction. Each probe evaluated a fresh module's statement after resetting the default RNG and compared the next draw with the first two draws from the same seed.

```sh
CUDA_VISIBLE_DEVICES="" OPENBLAS_NUM_THREADS=1 julia --startup-file=no --threads=1 --project=. - <<'JL'
using Test, Random
include("test/suite_structure.jl")
include("test/parallel_driver.jl")
for s in ["a = rand()", "a::Float64 = rand()", "const a = rand()",
          "const a::Float64 = rand()", "global a::Float64 = rand()",
          "f(x) = rand()", "f(x)::Float64 = rand()",
          "(f(x::T)::Float64) where T = rand()",
          "function f(x)::Float64; rand(); end", "@inline f(x)::Float64 = rand()",
          "a::Float64 = rand(Xoshiro(9))", "begin f(x)::Float64 = rand() end",
          "global f(x)::Float64 = rand()", "a = x -> rand()",
          "a::Function = x -> rand()", "a::Function = function f(x)::Float64; rand(); end",
          "a::Function = let x = rand(); y -> x + y end",
          "f(x::typeof(rand()))::Float64 = x", "f(x)::typeof(rand()) = x",
          "f(x = rand())::Float64 = x"]
    u = only(suite_units(s))
    m = Module()
    Core.eval(m, :(using Random))
    Random.seed!(991)
    a, b = rand(), rand()
    Random.seed!(991)
    Core.eval(m, u.expr)
    x = rand()
    @assert a != b && x in (a, b)
    println((s, Int(x == b), length(pw_rng_escapes(Dict("u" => [u])))))
end
JL
```

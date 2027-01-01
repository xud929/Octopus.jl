# U3 · Definition-time RNG calls in the suite scanner

125ace1ecaad473585a231c92ca5c631

Start 1798831815
End 1798831914

Read `test/parallel_driver.jl:1160–1249` in full at `bd71f8d8a3e38c9a2ef189e2bdf2fd5752a48572`. Checked `git rev-parse HEAD` and empty `git status --porcelain` before and after. Ran Julia 1.12.4 with one Julia thread, one OpenBLAS thread, a private first depot and CUDA hidden. Included the suite parser and driver directly.

### LEAD U3-1 [Moderate, confidence high] test/parallel_driver.jl:1207

Claim: The scanner missed all 28 of 40 observations in which a method definition consumed at least one default draw.

Mechanism: Lines 1194–1195 classify a definition and line 1207 returns before descending into its signature. Julia evaluates positional and keyword types and `where` bounds at definition time. The later `unique` at line 1245 means several draws of one kind in a statement should yield one name.

Repro: Run the command below. Its last three fields are scalar draws at definition, additional draws on invocation and scanner reports. All 40 last fields were zero. Both syntaxes gave identical counts. The first positional type drew once, twice with a second optional positional and three times with a defaulted keyword. Each keyword type drew once at definition and again if explicitly supplied. Each `where` bound drew once. The combined return annotation and bound drew once in each phase. Both stored closures drew once in each phase. The annotated callable receiver and `@inline` each drew once at definition.

```sh
julia --startup-file=no --project=. - <<'JL'
using Test, Random
include("test/suite_structure.jl")
include("test/parallel_driver.jl")
println((VERSION, Threads.nthreads(), ENV["OPENBLAS_NUM_THREADS"], ENV["CUDA_VISIBLE_DEVICES"]))
state() = (copy(Random.default_rng()), copy(Random.get_tls_seed()))
Random.seed!(991)
states = [(x=state(); rand(); x) for i=0:16]
function check(s,call)
    m=Module()
    Core.eval(m,:(using Random))
    ex,invoke=Meta.parse(s),Meta.parse(call)
    r=pw_rng_escapes(Dict("p.jl"=>suite_units(s)))
    Random.seed!(991)
    @assert state()==states[1]
    Core.eval(m,ex)
    d=only(findall(==(state()),states))-1
    Core.eval(m,invoke)
    c=only(findall(==(state()),states))-1-d
    println((s,call,d,c,length(r)))
end
for (sig,b,call) in [
    ("f(x::typeof(rand()))::Float64","x","f(2.)"),
    ("f(::typeof(rand()))","2.","f(2.)"),
    ("f(x::typeof(rand())=rand())","x","f()"),
    ("f(x=rand())","x","f()"),
    ("f(x; y=rand())","y","f(2.)"),
    ("f(x; y::typeof(rand())=2.)","y","f(2.)"),
    ("f(x; y::typeof(rand())=2.)","y","f(2.;y=3.)"),
    ("f(x)::typeof(rand())","x","f(2.)"),
    ("f(x)","rand()","f(2.)"),
    ("f(x::T) where {T<:typeof(rand())}","x","f(2.)"),
    ("f(x::T) where {T>:typeof(rand())}","x","f(2.)"),
    ("f(x::typeof(rand()), y=rand())","y","f(2.)"),
    ("f(x::typeof(rand()); y=rand())","y","f(2.)"),
    ("f(x::typeof(rand(Xoshiro(3))))","x","f(2.)"),
    ("f(x::typeof(rand())...)","x","f(2.)"),
    ("f((x,y)::Tuple{typeof(rand()),Float64})","x","f((2.,3.))"),
    ("(f(x::T)::typeof(rand())) where {T<:typeof(rand())}","x","f(2.)")]
    check("$sig = $b",call)
    check("function $sig; $b; end",call)
end
check("f = (x::typeof(rand())) -> rand()","f(2.)")
check("f = function(x::typeof(rand()));rand();end","f(2.)")
check("f = (x=rand()) -> x","f()")
check("@inline f(x::typeof(rand()))=x","f(2.)")
check("(x::typeof(rand()))(y)=y","(2.)(3.)")
check("rand(x::Float64)=x","rand(2.)")
JL
```

## Controls and limits

All 12 observations with no draw at definition correctly produced no reports. Untyped positional and keyword defaults, the isolated return type, the body and the closure default each drew once on invocation. The explicit generator and method named `rand` left the default state unchanged in both phases. The reference compared the default RNG and task seed together against each of 17 states in a fresh Julia process. An earlier probe placed an annotation inside a destructured tuple. Julia refused that syntax. Annotating the entire tuple worked and drew once at load.

No suite, GPU, patched scanner, shard join or physics calculation ran in this reading unit.

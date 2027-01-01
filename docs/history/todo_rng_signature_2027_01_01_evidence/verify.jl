# Run from the checkout root, including on the original revision.
using Random, Test
include(abspath("test/suite_structure.jl"))
include(abspath("test/parallel_driver.jl"))

state() = (copy(Random.default_rng()), copy(Random.get_tls_seed()))
reports(source) = pw_rng_escapes(Dict("p.jl" => [only(suite_units(source; filename="p.jl"))]))
message(name) = ["p.jl:1 (top-level statement 1) calls $name outside any testset unit"]

# Match both states with an independent sequence. Optional arguments can
# generate multiple methods and evaluate the same type more than once.
function replay(source, call, load_draws, call_draws)
    m = Module()
    Core.eval(m, :(using Random))
    Core.eval(m, :(struct Op{T} end))
    Random.seed!(991)
    states = [state()]
    for _ in 1:8
        rand()
        push!(states, state())
    end
    Random.seed!(991)
    @assert state() == first(states)
    Base.include_string(m, source, "p.jl")
    loaded = only(findall(==(state()), states)) - 1
    Base.include_string(m, call)
    called = only(findall(==(state()), states)) - 1 - loaded
    hits = reports(source)
    println(join((source, call, loaded, called, length(hits)), '\t'))
    @test (loaded, called) == (load_draws, call_draws)
    @test hits == (loaded > 0 ? message("rand") : String[])
end

println("Julia ", VERSION, ", threads ", Threads.nthreads())
@testset "Signature checks" begin
    saved = state()
    try
        println("source\tcall\tload draws\tcall draws\treports")
        for (sig, body, call, load, invoke) in (
            ("f(x::typeof(rand()))::Float64", "x", "f(2.)", 1, 0),
            ("f(::typeof(Random.rand()))", "1.", "f(2.)", 1, 0),
            ("f(x::typeof(rand())=rand())", "x", "f()", 1, 1),
            ("f(x::typeof(rand()), y=rand())", "y", "f(2.)", 2, 1),
            ("f(x::typeof(rand()); y=rand())", "y", "f(2.)", 3, 1),
            ("f(x; y::typeof(rand())=2.)", "y", "f(2.)", 1, 0),
            ("f(x; y::typeof(rand())=2.)", "y", "f(2.; y=3.)", 1, 1),
            ("f(x::T) where T>:typeof(rand())", "x", "f(2.)", 1, 0),
            ("(f(x::T)::typeof(rand())) where {T<:typeof(rand())}", "x", "f(2.)", 1, 1),
            ("f(x::typeof(rand())...)", "x", "f(2.)", 1, 0),
            ("f((x,y)::Tuple{typeof(rand()),Int})", "x", "f((2.,1))", 1, 0),
            ("Op{typeof(rand())}(x)", "x", "Op{Float64}(2.)", 1, 0),
            ("(v::Op{typeof(rand())})(x)", "x", "Op{Float64}()(2.)", 1, 0),
            ("f(x=rand(); y=rand())", "y", "f()", 0, 2),
            ("f(x)::typeof(rand())", "x", "f(2.)", 0, 1),
            ("f(x::typeof(rand(Xoshiro(7))))", "rand()", "f(2.)", 0, 1),
            ("rand(x::Float64)", "x", "rand(2.)", 0, 0),
        )
            replay("$sig = $body", call, load, invoke)
            replay("function $sig; $body; end", call, load, invoke)
        end
        replay("cb = (x::typeof(rand())) -> rand()", "cb(2.)", 1, 1)
        replay("cb = function (::typeof(rand())); rand(); end", "cb(2.)", 1, 1)
        replay("cb = (x=rand()) -> x", "cb()", 0, 1)
        replay("cb = (x::typeof(rand())=rand()) -> x", "cb()", 1, 1)
        replay("cb = function (x::T) where T<:typeof(rand()); x; end", "cb(2.)", 1, 0)
        replay("@inline f(x::typeof(rand())) = x", "f(2.)", 1, 0)
        replay("global f(x::typeof(rand())) = x", "f(2.)", 1, 0)
        replay("a::Float64 = rand()", "a", 1, 0)
        replay("const a::typeof(rand()) = 1.", "a", 1, 0)
        # A reseed at definition changes the task seed as well.
        s = "f(x::(Random.seed!(17); Float64)) = Random.seed!(18)"
        m = Module()
        Core.eval(m, :(using Random))
        Random.seed!(17)
        expected = state()
        Random.seed!(991)
        @test all(state() .!= expected)
        Base.include_string(m, s)
        @test state() == expected
        @test reports(s) == message("seed!")
    finally
        copy!(Random.default_rng(), saved[1])
        copy!(Random.get_tls_seed(), saved[2])
        @assert state() == saved
    end
end

@testset "Layout and contrary controls" begin
    for name in _PW_RNG_CALLS
        @test reports("f(x::typeof($name())) = x") == message(name)
        @test isempty(reports("f(x=$name())::typeof($name()) = $name()"))
    end
    dir = "test/suite"
    files = filter(endswith(".jl"), readdir(dir))
    units = Dict(f => suite_units(read(joinpath(dir, f), String); filename=f) for f in files)
    @test isempty(pw_rng_escapes(units))
    @test isempty(suite_cross_references(units))
    shared = units["common.jl"]
    push!(shared, only(suite_units("function f(x::typeof(rand())); randn(); end")))
    @test pw_rng_escapes(units) ==
          ["common.jl:1 (top-level statement $(length(shared))) calls rand outside any testset unit"]
end
println("OCT-RNG-SIGNATURE verified")

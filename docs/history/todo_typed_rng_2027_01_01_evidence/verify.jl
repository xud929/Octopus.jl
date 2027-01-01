# Run from the checkout root. Compare the layout check with actual load-time
# draws from Julia's default RNG in a fresh module for each statement.
using Random, Test
include(abspath("test/suite_structure.jl"))
include(abspath("test/parallel_driver.jl"))

function consumes_draw(source)
    m = Module()
    Core.eval(m, :(using Random))
    Random.seed!(991)
    before = copy(Random.default_rng())
    rand()
    after = copy(Random.default_rng())
    Random.seed!(991)
    Base.include_string(m, source)
    observed = copy(Random.default_rng())
    @assert before != after && observed in (before, after)
    return observed == after
end

println("Julia ", VERSION, ", threads ", Threads.nthreads())
@testset "File initializers and deferred bodies" begin
    for source in (
        "x = rand()", "const x = rand()", "x::Float64 = rand()",
        "const x::Float64 = Random.rand()", "global x::Float64 = rand()",
        "x::Float64 = rand(Xoshiro(4))", "x::typeof(rand()) = 1.0",
        "f() = rand()", "f()::Float64 = rand()", "(f(x::T)::T) where T = rand()",
        "function f(x)::Float64; rand(); end", "@inline f(x)::Float64 = rand()",
        "begin f(x)::Float64 = rand() end", "global f(x)::Float64 = rand()",
        "x = y -> rand()", "x::Function = y -> rand()",
        "x::Function = function f(y)::Float64; rand(); end",
        "x::Function = let y = rand(); z -> y + z end",
        "x::Float64 = (() -> rand())()", "x = (function (); rand(); end)()",
        "x::Float64 = @something rand() (y -> y)",
        "x = @something rand() (f()::Float64 = 2.0)",
        "x = map(i -> rand(), 1:1)", "x = map(1:1) do i; rand(); end",
    )
        units = suite_units(source; filename="probe.jl")
        @assert length(units) == 1
        reports = pw_rng_escapes(Dict("probe.jl" => units))
        expected = consumes_draw(source) ? ["probe.jl:1 (top-level statement 1) calls rand outside any testset unit"] : String[]
        println(source, " draws=", length(expected), " reports=", length(reports))
        @test reports == expected
    end
end

@testset "Live suite" begin
    dir = "test/suite"
    files = filter(endswith(".jl"), readdir(dir))
    scheduled = pw_suite_files(joinpath(dir, "common.jl"))
    @test !isempty(scheduled) && sort(vcat("common.jl", scheduled)) == files
    @test Set(scheduled) == Set(keys(pw_read_minutes("test/suite_minutes.tsv")))
    units = Dict(f => suite_units(read(joinpath(dir, f), String); filename=f) for f in files)
    @test isempty(suite_cross_references(units))
    @test isempty(pw_rng_escapes(units))
    count_units = sum(length, values(units))
    bracketed = count(u -> pw_testset_unit(u.kind, u.expr), Iterators.flatten(values(units)))
    @test 0 < bracketed < count_units
    println(length(files), " files, ", count_units, " expressions, ", bracketed, " testset units")
    # Check the same census after adding one known escape in the shared file.
    push!(units["common.jl"], only(suite_units("const probe::Float64 = rand()")))
    k = length(units["common.jl"])
    @test pw_rng_escapes(units) == ["common.jl:1 (top-level statement $k) calls rand outside any testset unit"]
end
println("OCT-RNG-TYPED-GLOBAL verified")

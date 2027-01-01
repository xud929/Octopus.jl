# Use the stage 2 fixture itself, then observe what the two include paths
# actually leave outside a testset unit. Run from the checkout root.
using Test, Random
include(abspath("test/suite_structure.jl"))
include(abspath("test/parallel_driver.jl"))

function fixtures!(out, ex)
    ex isa Expr || return
    if ex.head === :call && first(ex.args) === :suite_units &&
       any(a -> Meta.isexpr(a, :parameters) && Expr(:kw, :filename, "sig.jl") in a.args, ex.args)
        push!(out, last(ex.args))
    end
    foreach(a -> fixtures!(out, a), ex.args)
end

snapshot() = (copy(Random.default_rng()), copy(Random.get_tls_seed()))
function restore(saved)
    copy!(Random.default_rng(), saved[1])
    copy!(Random.get_tls_seed(), saved[2])
end
function sandbox()
    m = Module()
    Core.eval(m, :(using Random, Test))
    Core.eval(m, :(struct Op{T} end))
    Core.eval(m, :(const rng = Xoshiro(7)))
    return m
end

@testset "Stage 2 signature fixture" begin
    fixtures = String[]
    fixtures!(fixtures, Meta.parseall(read("test/suite/core.jl", String)))
    units = suite_units(only(fixtures))
    changed = Int[]
    for u in units
        m = sandbox()
        Random.seed!(991)
        before = snapshot()
        Core.eval(m, deepcopy(u.expr))
        after = snapshot()
        @test before[2] == after[2]
        before == after || push!(changed, u.first)
    end
    @test 0 < length(changed) < length(units)
    hits = pw_rng_escapes(Dict("sig.jl" => units))
    @test [parse(Int, match(r"^sig\.jl:(\d+) ", h)[1]) for h in hits] == changed
    println(length(units), " statements, changed state on lines ", changed)
end

@testset "Both includes see definition-time draws outside the bracket" begin
    mktempdir() do dir
        source = """
            f(x::typeof(rand())) = randn()
            @testset "inside" begin
                Random.seed!(12)
                @test f(1.) isa Float64
            end
            """
        file = joinpath(dir, "probe.jl")
        write(file, source)
        bracket = pw_bracket(snapshot, restore)
        Random.seed!(991)
        before = snapshot()
        rand()
        after = snapshot()
        @test before != after
        for worker in (false, true)
            m = sandbox()
            restore(before)
            if worker
                rep = pw_open_report(joinpath(dir, "report.tsv"), "probe.jl", pw_process_facts())
                try
                    @test pw_include(file, rep; into=m, bracket) == (2, 0)
                finally
                    close(rep.io)
                end
            else
                @test pw_include_sequential(file; into=m, bracket) == 2
            end
            @test snapshot() == after
        end
        @test pw_rng_escapes(Dict("probe.jl" => suite_units(source))) ==
              ["probe.jl:1 (top-level statement 1) calls rand outside any testset unit"]
    end
end

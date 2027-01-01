# Pass the original test/suite_structure.jl as the first argument.
using Test
include(abspath("test/suite_structure.jl"))
include(abspath("test/parallel_driver.jl"))
module Original
include(abspath(only(ARGS)))
end

# File spans can move with the test edits. Compare both parsers on the same bytes.
function describe(parser, text, file)
    [(u.kind, u.name, u.first, u.last, parser.unit_names(u), parser.unit_method_owners(u))
     for u in parser.suite_units(text; filename=file)]
end
@testset "Suite parser consumers" begin
    dir = "test/suite"
    for file in filter(endswith(".jl"), readdir(dir))
        text = read(joinpath(dir, file), String)
        @test describe(Original, text, file) == describe(Main, text, file)
    end
    for source in ("(f::Foo)(x)::Int = x", "((f::Foo)(x::T)::T) where T = x",
                   "function (f::Foo)(x)::Int; x; end")
        u = only(suite_units(source))
        @test (u.kind, u.name, unit_method_owners(u)) == (:method, "Foo", (:Foo,))
    end
end

# Syntax controls only. No RNG or setter is invoked with invented arguments.
escapes(source) = pw_rng_escapes(Dict("p" => suite_units(source; filename="p")))
@testset "RNG syntax neighbours" begin
    @test !isempty(_PW_RNG_CALLS)
    for name in _PW_RNG_CALLS
        for lhs in ("a", "const a", "a::Any", "const a::Any")
            @test escapes("$lhs = $name()") == ["p:1 (top-level statement 1) calls $name outside any testset unit"]
        end
        for lhs in ("f()", "f()::Any", "(f(x::T)::T) where T")
            @test isempty(escapes("$lhs = $name()"))
        end
    end
    @test isempty(escapes("const a::Expr = :(rand())"))
    @test isempty(escapes("@testset \"T\" begin a::Float64 = rand() end"))
    @test isempty(escapes("if _lane_gate(\"T\"); a::Float64 = rand(); end"))
    @test isempty(escapes("const x::Float64 = rand(rng)"))
    @test escapes("begin f()::Float64 = rand(); x::Float64 = randn(); end") ==
          ["p:1 (top-level statement 1) calls randn outside any testset unit"]
end

# Replay the actual mixed fixture. A successful parse alone can hide a
# lowering error or a draw at a different time from the one expected.
using Random
function collect_fixtures!(out, ex)
    ex isa Expr || return
    if ex.head === :call && first(ex.args) === :suite_units && last(ex.args) isa String &&
       any(arg -> Meta.isexpr(arg, :parameters) && Expr(:kw, :filename, "typed.jl") in arg.args, ex.args)
        push!(out, last(ex.args))
    end
    foreach(a -> collect_fixtures!(out, a), ex.args)
end
@testset "Load the mixed fixture" begin
    sources = String[]
    collect_fixtures!(sources, Meta.parseall(read("test/suite/core.jl", String)))
    units = suite_units(only(sources); filename="typed.jl")
    m = Module()
    Core.eval(m, :(using Random))
    Core.eval(m, :(rng = Xoshiro(5)))
    changes = Int[]
    for u in units
        before = copy(Random.default_rng())
        Core.eval(m, deepcopy(u.expr))
        if before != copy(Random.default_rng())
            push!(changes, u.first)
        end
    end
    messages = pw_rng_escapes(Dict("typed.jl" => units))
    @test !isempty(changes) && length(changes) < length(units)
    @test [parse(Int, match(r"^typed\.jl:(\d+) ", msg)[1]) for msg in messages] == changes
    println(length(units), " statements, changed state on lines ", changes)
end

# U6 · Suite parser and layout coverage

218d8daf9b104538bb52ecdcf0eca273

Unix start `1798787797`, end `1798787881`. Clean isolated checkout at `b299ecb86e26d072857bf493cebff44e3909adb3` before and after. Julia 1.12.4, one CPU thread, private first depot, CUDA hidden. Read `test/suite_structure.jl:1–212`, `test/runtests.jl:243–288` and `test/suite/core.jl:1950–1976` line by line. Inspected the file list at `test/suite/common.jl:23`. Ran parser and consumer probes only. Suite execution and GPU checks were outside this assignment.

### LEAD U6-1 [moderate, confidence high] test/runtests.jl:280

Claim: The check reports one of three implicit global draws in a nine-unit input.
Mechanism: The parser preserves all nine expressions, including both typed initializers. The escape check returns only line 1. The existing fixture at `test/suite/core.jl:1953–1975` lacks typed initializers.
Repro: Run the mixed probe below. Expect one diagnostic on the base, with three required. Cross-file diagnostics correctly name both `b` and `c`. All method bodies, the testset and the explicit generator stay quiet.

### LEAD U6-2 [minor, confidence high] test/suite_structure.jl:41

Claim: Outside the RNG hypothesis, the layout checker misses references to certain typed bindings from a second file.
Mechanism: Tuple name extraction retains bare symbols only. Explicit `global` and semicolon groups fall through to `:other` at line 102. The definition index at line 189 omits those names.
Repro: Run the final loop below. The six snippets each bind `a`. Cross-file diagnostic counts are `1, 1, 0, 0, 0, 0`. An initial probe read new bindings from an older Julia world and produced errors and warnings. Reading `a` within the same included source corrected the probe.

## Live census and reproduction

All 31 files matched the driver list including `common.jl`. The minutes table matched the 30 scheduled files. All 1,679 expressions agreed individually with Julia’s parser. Both live diagnostics were empty.

Run from the checkout root with `julia --startup-file=no --threads=1 --project=. -` and this input.

```julia
include("test/suite_structure.jl")
include("test/parallel_driver.jl")
d = "test/suite"
files = filter(endswith(".jl"), readdir(d))
units = Dict(f => suite_units(read(joinpath(d,f),String); filename=f) for f in files)
raw(s,f) = filter(a -> !(a isa LineNumberNode), Meta.parseall(s; filename=f).args)
@assert all(f -> getfield.(units[f],:expr) == raw(read(joinpath(d,f),String),f), files)
listed = only(u for u in units["common.jl"] if u.name=="_SUITE_FILES").expr.args[1].args[2].args
@assert sort(vcat("common.jl",listed)) == files
@assert Set(listed) == Set(keys(pw_read_minutes("test/suite_minutes.tsv")))
@show length(files) sum(length,values(units)) suite_cross_references(units) pw_rng_escapes(units)

s = """
a = rand()
b::Float64 = rand()
const c::Float64 = rand()
d()::Float64 = rand()
(e(x::T)::T) where T = rand()
f(x) = rand()
function g(x)::Float64
    rand()
end
@testset "t" begin
    rand()
end
h::Float64 = rand(rng)
"""
u = suite_units(s; filename="mix.jl")
@assert getfield.(u,:expr) == raw(s,"mix.jl")
@show length(u) pw_rng_escapes(Dict("mix.jl"=>u))
@show suite_cross_references(Dict("mix.jl"=>u, "use.jl"=>suite_units("z = b + c")))
for v in ("a, b = (1,2)", "a::Float64 = 1", "a::Float64, b = (1,2)",
          "const a::Float64, b = (1,2)", "global a::Float64 = 1",
          "a::Float64 = 1; b::Float64 = 2")
    @show Base.include_string(Module(),v*"\na")
    @show length(suite_cross_references(Dict("v.jl"=>suite_units(v),
                                              "use.jl"=>suite_units("print(a)"))))
end
```

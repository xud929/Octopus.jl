# julia --project=. --threads=4 tools/harness/verify.jl
# Standard output is the protected-title manifest. The full gate still owns
# the numerical witnesses, negative controls and completeness of this table.
using Octopus
const O = Octopus
const root = normpath(joinpath(@__DIR__, "..", ".."))
@assert realpath(pkgdir(O)) == realpath(root)
@assert registry_snapshot_markdown(build_registry()) == read(joinpath(root, "docs/registry_snapshot.md"), String)
suite = Meta.parseall(read(joinpath(root, "test/suite/common.jl"), String))
table = only(e for e in suite.args if Meta.isexpr(e, :const) &&
             Meta.isexpr(e.args[1], :(=)) && e.args[1].args[1] == :ROUNDING_DECLARATION_WITNESSES)
witnesses = Core.eval(@__MODULE__, table.args[1].args[2])
rows = O._todo_open_rows()
@assert !isnothing(rows) && !isempty(witnesses)
for T in (Float32, Float64)
    labels = Dict(k => w.inside isa String ? w.inside : getfield(w.inside, Symbol(T)) for (k, w) in witnesses)
    instances = Dict(r.label => r for r in O._rounding_instances(T; labels=Set(values(labels))))
    titles = Set{String}()
    for (regime, label) in labels
        inst = instances[label]
        ops = O._rounding_compiled_ops(inst.element)
        members = O._rounding_declared_members(ops, T; turns=max(inst.turns, 1))
        for (_, d) in members, c in O._declared_causes(d)
            c.regime == regime && union!(titles, c.todo_rows)
        end
    end
    @assert !isempty(titles)
    for title in sort!(collect(titles))
        @assert haskey(rows, title) title
        println(T, '\t', title)
    end
end

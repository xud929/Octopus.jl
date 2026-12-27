# On reuse clear only the odd (beam 1) slots. The new turns have no
# settlements from beam 2, so the duplicate guard cannot see its stale data.
src = read(joinpath(pkgdir(Octopus), "src/tasks/strongstrong/interface.jl"), String)
signature = "function _pic_begin_mesh_pairs!("
body = signature * first(split(last(split(src, signature)), "\nend")) * "\nend"
needle = "fill!(resize!(rec.pending, 2 * length(pair_pos)), nothing)"
@assert occursin(needle, body)
injection = "isempty(rec.pending) ? $needle : fill!(view(rec.pending, 1:2:length(rec.pending)), nothing)"
Base.include_string(Octopus, replace(body, needle => injection), "stale-direction-injection")

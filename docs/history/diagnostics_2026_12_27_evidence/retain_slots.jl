# Negative control. Reuse stale slots in a private test process.
src = read(joinpath(pkgdir(Octopus), "src/tasks/strongstrong/interface.jl"), String)
signature = "function _pic_begin_mesh_pairs!("
body = signature * first(split(last(split(src, signature)), "\nend")) * "\nend"
needle = "fill!(resize!(rec.pending, 2 * length(pair_pos)), nothing)"
@assert occursin(needle, body)
Base.include_string(Octopus, replace(body, needle =>
    "isempty(rec.pending) && " * needle), "stale-slots-injection")

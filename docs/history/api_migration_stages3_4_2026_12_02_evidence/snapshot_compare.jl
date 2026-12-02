# Field-by-field comparison of two machine snapshots (a bundle merged across its includes), bare Julia.
# Usage: julia --startup-file=no compare.jl OLD NEW  -> prints every differing flattened path.
using TOML
function flat!(out, x, path)
    if x isa AbstractDict
        for (k, v) in x
            flat!(out, v, isempty(path) ? String(k) : path * "." * String(k))
        end
    elseif x isa AbstractVector
        for (i, v) in enumerate(x)
            flat!(out, v, path * "[$i]")
        end
    else
        out[path] = x
    end
    return out
end
function load(entry)
    out = Dict{String,Any}()
    doc = TOML.parsefile(entry)
    for inc in get(doc, "include", String[])
        flat!(out, TOML.parsefile(joinpath(dirname(entry), inc)), "")
    end
    delete!(doc, "include")
    flat!(out, doc, "")
    return out
end
a, b = load(ARGS[1]), load(ARGS[2])
removed = sort!([k for k in keys(a) if !haskey(b, k)])
added = sort!([k for k in keys(b) if !haskey(a, k)])
changed = sort!([k for k in keys(a) if haskey(b, k) && !isequal(a[k], b[k])])
println("paths: old ", length(a), ", new ", length(b), "; unchanged ", count(k -> haskey(b, k) && isequal(a[k], b[k]), keys(a)))
for k in removed; println("REMOVED ", k, " = ", repr(a[k])); end
for k in added; println("ADDED   ", k, " = ", repr(b[k])); end
for k in changed; println("CHANGED ", k, ": ", repr(a[k]), " -> ", repr(b[k])); end

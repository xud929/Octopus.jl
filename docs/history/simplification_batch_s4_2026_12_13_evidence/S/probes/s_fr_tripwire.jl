# s_fr_tripwire.jl (unit S, 2026-12-13; lead RV2-4): the Forest-Ruth source tripwire's two predicates on RV2's synthetic
# spellings (`rv2_fr_tripwire.jl`'s list) and on src/: the base's line pattern (a conversion `[A-Z]\w*(_FR_[DK][12])` on
# a code line holding no backtick) against the new one (every code occurrence of a `_FR_` constant in the parsed file,
# named by its top-level definition and innermost enclosing expression; the testset's allow-list decides).
# Usage: julia --startup-file=no s_fr_tripwire.jl <src dir>
function fr_occurrences(text::AbstractString, file::AbstractString)
    out = Tuple{String,String,String}[]
    name(x) = x isa Symbol ? String(x) :
              x isa Expr && x.head in (:call, :where, :(::), :curly) ? name(x.args[1]) : string(x)
    function owner(st)
        while st isa Expr && st.head === :macrocall
            st = st.args[end]
        end
        st isa Expr || return "toplevel"
        st.head === :const && return owner(st.args[1])
        st.head in (:function, :(=)) && return name(st.args[1])
        return "toplevel $(st.head)"
    end
    function walk(x, own, parent)
        if x isa Symbol && occursin(r"^_FR_[ADK][12]?$", String(x))
            push!(out, (file, own, string(parent)))
        elseif x isa Expr
            foreach(a -> walk(a, own, x), x.args)
        end
    end
    foreach(st -> walk(st, owner(st), st), Meta.parseall(text; filename=file).args)
    return out
end
old_hit(line) = !startswith(strip(line), "#") && !occursin('`', line) && occursin(r"(?<![\w.])[A-Z]\w*\(_FR_[DK][12]\)", line)
println("synthetic lines inside a kernel function: the base's pattern / the parsed scan (occurrences outside the allow-list)")
for line in ("d2 = T(_FR_D2) * hstep", "d2 = convert(T, _FR_D2) * hstep", "d2 = oftype(hstep, _FR_D2) * hstep",
             "d2 = _FR_D2 * hstep", "d2 = eltype(x)(_FR_D2) * hstep", "d2 = T(_FR_A * _FR_D1) * hstep",
             "k2 = T(1 - 2 * _FR_K1) * hstep", "d2 = T(_FR_D2) * hstep   # see `_forest_ruth_coefficients`")
    hits = fr_occurrences("function _a_kernel(hstep::T, x) where {T}\n    $(line)\nend\n", "x.jl")
    println("  ", rpad(old_hit(line) ? "caught" : "MISSED", 8), rpad(isempty(hits) ? "MISSED" : "caught ($(length(hits)))", 12), line)
end
src = ARGS[1]
println("src/ ($(src)): every occurrence the parsed scan finds")
for (dir, _, files) in walkdir(src), f in files
    endswith(f, ".jl") || continue
    foreach(o -> println("  ", o), fr_occurrences(read(joinpath(dir, f), String), relpath(joinpath(dir, f), src)))
end

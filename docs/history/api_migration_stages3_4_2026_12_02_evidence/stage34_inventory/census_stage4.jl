# Static census (bare Julia, no Octopus) for stage 4: every Beam(...), Lattice(...),
# BeamParams(...)/{T}(...) and positional Beam{...}(...) call in the .jl files and the fenced
# julia blocks of the .md files, with the physical keywords each passes.
#   julia --startup-file=no census_stage4.jl > census_stage4.log
const ROOTS = ("src", "ext", "test", "validation", "profiling", "examples", "docs")
files = String[]
for d in ROOTS, (root, _, fs) in walkdir(d), f in fs
    occursin(".ipynb_checkpoints", root) && continue
    (endswith(f, ".jl") || endswith(f, ".md")) && push!(files, joinpath(root, f))
end
sort!(files)
function target(e)
    e isa Expr && e.head === :call || return nothing
    c = e.args[1]
    c === :Beam && return "Beam"
    c === :Lattice && return "Lattice"
    c === :BeamParams && return "BeamParams"
    c isa Expr && c.head === :curly && c.args[1] === :BeamParams && return "BeamParams{T}"
    c isa Expr && c.head === :curly && c.args[1] === :Beam && return "Beam{...}(positional)"
    return nothing
end
function kwinfo(e)
    names = Symbol[]; splat = false; npos = 0
    for a in e.args[2:end]
        if a isa Expr && a.head === :parameters
            for p in a.args
                if p isa Expr && p.head === :kw; push!(names, p.args[1] isa Symbol ? p.args[1] : :__expr)
                elseif p isa Symbol; push!(names, p)
                elseif p isa Expr && p.head === :...; splat = true
                end
            end
        elseif a isa Expr && a.head === :kw
            push!(names, a.args[1] isa Symbol ? a.args[1] : :__expr)
        elseif a isa Expr && a.head === :...
            splat = true
        else
            npos += 1
        end
    end
    return names, splat, npos
end
rows = NamedTuple[]
function walk(ex, file, line, block)
    ex isa Expr || return
    t = target(ex)
    if t !== nothing
        names, splat, npos = kwinfo(ex)
        flat = intersect(names, [:charge, :mc2, :E0, :r0])
        cls = if t == "Beam"
            (:reference in names ? "REFERENCE" : !isempty(flat) ? "FLAT(" * join(sort(string.(flat)), ",") * ")" : splat ? "SPLAT" : "NONE") *
            (:npart in names ? "+npart" : "")
        elseif t == "Lattice"
            :reference in names ? "REFERENCE" : splat ? "SPLAT" : "NO-REFERENCE"
        elseif startswith(t, "BeamParams")
            isempty(flat) && !(:npart in names) && npos == 0 ? "ZERO" :
              npos == 5 ? "POSITIONAL5" :
              (length(intersect(names, [:charge, :mc2, :E0])) == 3 ? "FULL" : "PARTIAL") * "(" * join(sort(string.(names)), ",") * ")"
        else
            "POSITIONAL(npos=$(npos))"
        end
        push!(rows, (; file, line, block, target=t, cls, text=replace(string(ex), r"\s+" => " ")[1:min(end, 150)]))
    end
    l = line
    for a in ex.args
        a isa LineNumberNode ? (l = a.line) : walk(a, file, l, block)
    end
end
for f in files
    text = read(f, String)
    occursin(r"Beam\(|Lattice\(|BeamParams|Beam\{", text) || continue
    if endswith(f, ".jl")
        ex = try Meta.parseall(text; filename=f) catch; println("PARSEFAIL ", f); continue end
        walk(ex, f, 0, 0)
    else
        lines = split(text, '\n'); i = 1; b = 0
        while i <= length(lines)
            if startswith(strip(lines[i]), "```julia")
                j = i + 1
                while j <= length(lines) && !startswith(strip(lines[j]), "```"); j += 1; end
                b += 1
                ex = try Meta.parseall(join(lines[i+1:j-1], '\n')) catch; println("PARSEFAIL $f block $b"); nothing end
                ex === nothing || walk(ex, f, i, b)
                i = j + 1
            else
                i += 1
            end
        end
    end
end
area(f) = startswith(f, "docs/history") ? "docs/history" : first(splitpath(f))
counts = Dict{Tuple{String,String,String},Int}()
for r in rows
    cl = r.target == "Beam" ? replace(r.cls, r"\(.*\)" => "") : startswith(r.target, "BeamParams") ? replace(r.cls, r"\(.*\)" => "") : r.cls
    k = (r.target, area(r.file), cl); counts[k] = get(counts, k, 0) + 1
end
println("CENSUS4 files: ", length(files), " calls: ", length(rows))
for k in sort!(collect(keys(counts))); println("COUNT ", rpad(k[1], 24), rpad(k[2], 14), rpad(k[3], 22), counts[k]); end
for r in sort(rows; by=r -> (r.target, r.file, r.line))
    println("ROW ", r.target, "\t", r.cls, "\t", r.file, ":", r.line, r.block > 0 ? " (block $(r.block))" : "", "\t", r.text)
end

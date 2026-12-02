# Static census (no Octopus loaded) of every call to Beam(...), LumpedRadSpec(...)/{T}(...),
# ElementSpec{:lumped_radiation}(...), and the strong-beam constructors, classified by the
# size keywords they pass, a module-qualified head (`Octopus.LumpedRadSpec{T}(...)`) included.
# Run from the repository root:
#   julia --startup-file=no docs/history/api_migration_stages3_4_2026_12_02_evidence/stage34_inventory/census_sigma.jl > census_sigma.log
# Revised in the 3+4 pair's correction batch (2026-12-02, lead S3-1 of the stage-3 review): the
# stage-3 version (`census_sigma_partA.jl` beside this file, as first run in the stage-3 plan's
# Part A) compared the call head with bare symbols only, so a qualified head parsed as `Expr(:., :Octopus,
# QuoteNode(:LumpedRadSpec))` (inside a `curly` for the typed form) matched nothing and three live
# legacy sites (test/mpi_seam_check_fixture.jl:45, :226; test/phase_space_reset_probe.jl:51) were
# absent from its output. `bare` strips the qualification before the comparison.
const ROOTS = ("src", "ext", "test", "validation", "profiling", "examples", "docs")
files = String[]
for d in ROOTS, (root, _, fs) in walkdir(d), f in fs
    (endswith(f, ".jl") || endswith(f, ".md")) && push!(files, joinpath(root, f))
end
sort!(files)
callee(e) = e isa Expr && e.head === :call ? e.args[1] : nothing
# `Octopus.X` -> `:X`, `Octopus.X{T}` -> `X{T}` with a bare head; anything else as it is.
bare(c) = c isa Expr && c.head === :. && length(c.args) == 2 && c.args[2] isa QuoteNode ? c.args[2].value :
          c isa Expr && c.head === :curly ? Expr(:curly, bare(c.args[1]), c.args[2:end]...) : c
qualified(e) = (c = callee(e); c != bare(c))          # structural: `bare` rebuilds a curly head
function target(e)
    c = bare(callee(e))
    c === :Beam && return "Beam"
    c === :LumpedRadSpec && return "LumpedRadSpec"
    c isa Expr && c.head === :curly && c.args[1] === :LumpedRadSpec && return "LumpedRadSpec{T}"
    c isa Expr && c.head === :curly && c.args[1] === :ElementSpec && length(c.args) == 2 &&
        c.args[2] == QuoteNode(:lumped_radiation) && return "ElementSpec{:lumped_radiation}"
    c in (:GaussianStrongBeamSpec, :ThinStrongBeamSpec) && return string(c)
    c isa Expr && c.head === :curly && c.args[1] in (:GaussianStrongBeamSpec, :ThinStrongBeamSpec) && return string(c.args[1]) * "{T}"
    return nothing
end
function kwnames(e)
    names = Symbol[]; splat = false
    for a in e.args[2:end]
        if a isa Expr && a.head === :parameters
            for p in a.args
                if p isa Expr && p.head === :kw; push!(names, p.args[1] isa Symbol ? p.args[1] : :__expr)
                elseif p isa Symbol; push!(names, p)
                elseif p isa Expr && p.head === :...; splat = true
                elseif p isa Expr && p.head === :(=); push!(names, p.args[1] isa Symbol ? p.args[1] : :__expr)
                else; push!(names, :__other) end
            end
        elseif a isa Expr && a.head === :kw
            push!(names, a.args[1] isa Symbol ? a.args[1] : :__expr)
        elseif a isa Expr && a.head === :...
            splat = true
        end
    end
    return names, splat
end
rows = NamedTuple[]
function walk(ex, file, line, block)
    ex isa Expr || return
    t = target(ex)
    if t !== nothing
        names, splat = kwnames(ex)
        push!(rows, (; file, line, block, target=(qualified(ex) ? "Octopus." : "") * t, sigma=(:sigma in names), emit=(:emit in names),
                     optics=(:optics in names), is_excitation=(:is_excitation in names),
                     method=(:tracking_method in names), splat,
                     text=rstrip(replace(string(ex), r"\s+" => " ")[1:min(end, 140)])))   # rstrip: no trailing blank at the cut
    end
    l = line
    for a in ex.args
        a isa LineNumberNode ? (l = a.line) : walk(a, file, l, block)
    end
end
parsefail = String[]
for f in files
    text = read(f, String)
    occursin(r"Beam\(|LumpedRadSpec|lumped_radiation|StrongBeamSpec", text) || continue
    if endswith(f, ".jl")
        ex = try Meta.parseall(text; filename=f) catch; push!(parsefail, f); continue end
        walk(ex, f, 0, 0)
    else
        # fenced ```julia blocks of a markdown file, parsed one by one
        lines = split(text, '\n'); i = 1; b = 0
        while i <= length(lines)
            if startswith(strip(lines[i]), "```julia") || strip(lines[i]) == "```jl"
                j = i + 1
                while j <= length(lines) && !startswith(strip(lines[j]), "```"); j += 1; end
                b += 1
                code = join(lines[i+1:j-1], '\n')
                ex = try Meta.parseall(code) catch; push!(parsefail, "$f block $b"); nothing end
                ex === nothing || walk(ex, f, i, b)
                i = j + 1
            else
                i += 1
            end
        end
    end
end
plain(t) = replace(t, r"^Octopus\." => "")
cls(r) = plain(r.target) == "Beam" ? (r.sigma && r.emit ? "BOTH" : r.sigma ? "SIGMA" : r.emit ? "EMIT" : r.splat ? "SPLAT" : "DEFAULT") :
         startswith(plain(r.target), "LumpedRad") || startswith(plain(r.target), "ElementSpec") ?
             (r.sigma ? "SIGMA" : r.emit ? "EMIT" : r.splat ? "SPLAT" : "NO-SIZE") :
         (r.sigma ? "SIGMA" : r.splat ? "SPLAT" : "OTHER")
area(f) = startswith(f, "docs/history") ? "docs/history(frozen)" : first(splitpath(f))
counts = Dict{Tuple{String,String,String},Int}()
for r in rows
    k = (r.target, area(r.file), cls(r)); counts[k] = get(counts, k, 0) + 1
end
println("CENSUS files scanned: ", length(files), "  calls: ", length(rows), "  parse failures: ", length(parsefail))
for k in sort!(collect(keys(counts)))
    println("COUNT ", rpad(k[1], 32), rpad(k[2], 22), rpad(k[3], 8), counts[k])
end
for f in parsefail; println("PARSEFAIL ", f); end
for r in sort(rows; by=r -> (r.target, r.file, r.line))
    println("ROW ", r.target, "\t", cls(r), "\t", r.file, ":", r.line, (r.block > 0 ? " (block $(r.block))" : ""),
            "\tis_excitation=", r.is_excitation, " method=", r.method, " optics=", r.optics, "\t", r.text)
end

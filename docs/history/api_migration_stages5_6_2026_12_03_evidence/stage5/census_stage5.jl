# Static census (bare Julia, no Octopus) for API migration stage 5: every TrackingTask(...),
# StrongStrongTask(...) and execute!(...) call in the .jl files and the fenced julia blocks of the
# .md files under src ext test validation profiling examples docs, classified by spelling.
#   cd <repo> && julia --startup-file=no census_stage5.jl > census_stage5.log
const ROOTS = ("src", "ext", "test", "validation", "profiling", "examples", "docs")
files = String[]
for d in ROOTS, (root, _, fs) in walkdir(d), f in fs
    occursin(".ipynb_checkpoints", root) && continue
    (endswith(f, ".jl") || endswith(f, ".md")) && push!(files, joinpath(root, f))
end
sort!(files)
# Names bound to a Machine somewhere in the same parsed unit (heuristic, static): x = Machine(...),
# read_machine(...), parse_machine(...), with_overrides(m, :X, ...) (machine form: 3+ positional with a
# Symbol/String second), x = t.machine, x = <name>.machine, and function arguments typed ::Machine.
const MACHINE_CALLS = (:Machine, :read_machine, :parse_machine)
function collect_machine_names!(names::Set{Symbol}, ex)
    ex isa Expr || return
    if ex.head === :(=) && ex.args[1] isa Symbol
        rhs = ex.args[2]
        if rhs isa Expr && rhs.head === :call
            f = rhs.args[1]
            f in MACHINE_CALLS && push!(names, ex.args[1])
            f isa Expr && f.head === :. && length(f.args) == 2 && f.args[2] isa QuoteNode &&
                f.args[2].value in MACHINE_CALLS && push!(names, ex.args[1])
            if f === :with_overrides
                pos = [a for a in rhs.args[2:end] if !(a isa Expr && a.head in (:parameters, :kw))]
                length(pos) >= 3 && (pos[2] isa QuoteNode || pos[2] isa String) && push!(names, ex.args[1])
            end
        elseif rhs isa Expr && rhs.head === :. && length(rhs.args) == 2 && rhs.args[2] == QuoteNode(:machine)
            push!(names, ex.args[1])
        end
    elseif ex.head === :(::) && length(ex.args) == 2 && ex.args[1] isa Symbol && ex.args[2] === :Machine
        push!(names, ex.args[1])
    end
    for a in ex.args; collect_machine_names!(names, a); end
end
positional(e) = [a for a in e.args[2:end] if !(a isa Expr && a.head in (:parameters, :kw))]
splatted(e) = any(a -> a isa Expr && a.head === :..., e.args[2:end])
function argclass(a, mnames)
    a isa Symbol && return a in mnames ? "MACHINE_VAR" : "VAR"
    a isa QuoteNode && return "SYMBOL"
    a isa String && return "STRING"
    a === :nothing && return "NOTHING"
    a isa Expr || return "LITERAL"
    a.head === :call && a.args[1] in MACHINE_CALLS && return "MACHINE_CALL"
    a.head === :call && a.args[1] === :Lattice && return "LATTICE_CALL"
    a.head === :call && a.args[1] === :BeamLine && return "BEAMLINE_CALL"
    a.head === :call && a.args[1] === :with_overrides && return "WITH_OVERRIDES"
    a.head === :ref && return (a.args[1] isa Symbol && a.args[1] in mnames) ? "MACHINE_INDEX" : "INDEX"
    a.head === :tuple && return "TUPLE"
    a.head === :vect && return "VECTOR"
    a.head === :. && return "PROPERTY"
    a.head === :... && return "SPLAT"
    return "EXPR(" * string(a.head) * ")"
end
rows = NamedTuple[]
function walk(ex, file, line, block, mnames)
    ex isa Expr || return
    if ex.head === :call && ex.args[1] in (:TrackingTask, :StrongStrongTask, :execute!)
        f = ex.args[1]; pos = positional(ex)
        cls = join((argclass(a, mnames) for a in pos), ",")
        form = if f === :TrackingTask
            isempty(pos) ? "NOARG" : pos[1] isa Expr || pos[1] isa Symbol ?
                (argclass(pos[1], mnames) in ("MACHINE_VAR", "MACHINE_CALL") ? "RETIRE:TrackingTask(machine)" : "KEEP") : "KEEP"
        elseif f === :StrongStrongTask
            if length(pos) == 3 && argclass(pos[2], mnames) in ("SYMBOL", "STRING") ; "RETIRE:StrongStrongTask(machine,:A,:B)"
            elseif length(pos) == 1 && !splatted(ex); "RETIRE?:StrongStrongTask(one-arg)"
            elseif length(pos) == 2 && any(a -> argclass(a, mnames) in ("MACHINE_VAR", "MACHINE_CALL"), pos); "RETIRE?:StrongStrongTask(machine-as-line)"
            else "KEEP" end
        else
            n = length(pos)
            splatted(ex) ? "SPLAT" : n == 1 ? "EXECUTE(task)" : n == 2 ? "EXECUTE(task,x)" : n == 3 ? "EXECUTE(task,x,y)" : "EXECUTE(n=$(n))"
        end
        push!(rows, (; file, line, block, f=String(f), form, cls,
                     text=replace(string(ex), r"\s+" => " ")[1:min(end, 140)]))
    end
    l = line
    for a in ex.args
        a isa LineNumberNode ? (l = a.line) : walk(a, file, l, block, mnames)
    end
end
for f in files
    text = read(f, String)
    occursin(r"TrackingTask\(|StrongStrongTask\(|execute!\(", text) || continue
    units = Tuple{Any,Int,Int}[]
    if endswith(f, ".jl")
        ex = try Meta.parseall(text; filename=f) catch; println("PARSEFAIL ", f); continue end
        push!(units, (ex, 0, 0))
    else
        lines = split(text, '\n'); i = 1; b = 0
        while i <= length(lines)
            if startswith(strip(lines[i]), "```julia")
                j = i + 1
                while j <= length(lines) && !startswith(strip(lines[j]), "```"); j += 1; end
                b += 1
                ex = try Meta.parseall(join(lines[i+1:j-1], '\n')) catch; println("PARSEFAIL $f block $b"); nothing end
                ex === nothing || push!(units, (ex, i, b))
                i = j + 1
            else
                i += 1
            end
        end
    end
    mnames = Set{Symbol}()
    for (ex, _, _) in units; collect_machine_names!(mnames, ex); end
    for (ex, l, b) in units; walk(ex, f, l, b, mnames); end
end
area(f) = startswith(f, "docs/history") ? "docs/history" : first(splitpath(f))
counts = Dict{Tuple{String,String,String},Int}()
for r in rows
    k = (r.f, area(r.file), r.form); counts[k] = get(counts, k, 0) + 1
end
println("CENSUS5 files: ", length(files), " calls: ", length(rows))
for k in sort!(collect(keys(counts))); println("COUNT ", rpad(k[1], 18), rpad(k[2], 14), rpad(k[3], 42), counts[k]); end
for r in sort(rows; by=r -> (r.f, r.form, r.file, r.line))
    println("ROW ", r.f, "\t", r.form, "\t", r.cls, "\t", r.file, ":", r.line, r.block > 0 ? " (block $(r.block))" : "", "\t", r.text)
end

#=
Move top-level suite blocks and file-level helpers between the suite's files,
by title and by name (the 2026-11-27 suite split, docs/design/testing_lanes.md
section 1). The suite is `test/runtests.jl` (the driver) plus the files it
includes from `test/suite/`; each file is self-contained but for
`test/suite/common.jl`, which the driver's layout tripwire enforces. This tool
is how a testset changes file without being retyped: it cuts the unit out of
one file verbatim, with the comment run directly above it, appends it to
another in source order, and REPORTS the file-level helpers the moved units
still reach for in the source file, so that they can be moved too (into the
destination when only moved units use them, into `common.jl` when both sides
do). Units are read through the parser (`test/suite_structure.jl`), never
by indentation.

    julia --startup-file=no test/move_testsets.jl --from test/suite/a.jl \
        --to test/suite/b.jl --titles titles.txt \
        [--names helper1,helper2] [--spans a-b,c-d] [--gap-comments] [--dry-run]

`--titles` names a file with one title per line: of a column-0
`@testset "<title>"` or of a lane-gated `if _lane_gate("<title>")` block.
`--names` lists file-level definitions (functions, structs, consts, macros,
one-line methods, assignments) to move by name; a moved struct takes along
the `Module.method(...)` definitions that mention it. `--dry-run` prints the
plan and the report and writes nothing. Exit status 1 when a title or name is
not found exactly once (names: at least once), else 0. Blank lines between
units stay where they are; a run of three or more left by a cut is folded to
two. A comment separated from the unit below it by a blank line is not part
of that unit and stays behind unless `--gap-comments` is given: read the plan.

Two selectors added for the parallel gate's stage 2 (2026-12-05), which
emptied `legacy.jl`. `--spans a-b,...` selects UNTITLED units (`:block`, an
`if`/`let` with no title of its own, and `:other`, e.g. a bare string) by
their parsed line span: each `a-b` must equal one such unit's first-last
span (the parser's, comment prefix excluded) on the tree being cut, or the
run refuses; take the spans from a fresh parse of that tree, never from an
earlier census. `--gap-comments` takes along, with each moved unit, the
section comment above it: the contiguous comment run directly above the
blank lines that separate it from the unit's own prefix, within the gap
after the previous unit, the blank lines between included; a run that
begins on the file's first line is the file's header and stays. The plan
prints each such run's span and first line.
=#

include(joinpath(@__DIR__, "suite_structure.jl"))

const _USAGE = "usage: julia --startup-file=no test/move_testsets.jl --from F --to G [--titles TITLES_FILE] [--names a,b] [--spans a-b,c-d] [--gap-comments] [--dry-run]"

function parse_args(args)
    opts = Dict{String,Any}("dry-run" => false, "gap-comments" => false, "titles" => String[], "names" => String[],
                            "spans" => Tuple{Int,Int}[])
    i = 1
    while i <= length(args)
        a = args[i]
        if a == "--dry-run"
            opts["dry-run"] = true
        elseif a == "--gap-comments"
            opts["gap-comments"] = true
        elseif a in ("--from", "--to", "--titles", "--names", "--spans")
            i < length(args) || error(_USAGE)
            v = args[i + 1]
            if a == "--titles"
                append!(opts["titles"], filter(!isempty, strip.(readlines(v))))
            elseif a == "--names"
                append!(opts["names"], filter(!isempty, strip.(split(v, ','))))
            elseif a == "--spans"
                for sp in filter(!isempty, strip.(split(v, ',')))
                    m = match(r"^(\d+)-(\d+)$", sp)
                    m === nothing && error("--spans: $(repr(sp)) is not a-b\n" * _USAGE)
                    push!(opts["spans"], (parse(Int, m[1]), parse(Int, m[2])))
                end
            else
                opts[a[3:end]] = v
            end
            i += 1
        else
            error("unknown argument $(repr(a))\n" * _USAGE)
        end
        i += 1
    end
    haskey(opts, "from") && haskey(opts, "to") || error(_USAGE)
    return opts
end

function main(args)
    opts = parse_args(args)
    from, to = opts["from"], opts["to"]
    text = read(from, String)
    lines = split(text, '\n'; keepempty=true)
    units = suite_units(text; filename=from)
    chosen = falses(length(units))
    missing = String[]
    for title in opts["titles"]
        hits = findall(u -> u.kind in (:testset, :gated) && u.name == title, units)
        length(hits) == 1 || (push!(missing, "title $(repr(title)): $(length(hits)) matches"); continue)
        chosen[hits[1]] = true
    end
    for name in opts["names"]
        hits = findall(u -> u.kind === :def && name in unit_names(u), units)
        isempty(hits) && (push!(missing, "name $(repr(name)): no definition"); continue)
        chosen[hits] .= true
        for (k, u) in enumerate(units)            # a struct takes its Module.method definitions along
            u.kind === :method && Symbol(name) in unit_symbols(u) && (chosen[k] = true)
        end
    end
    for (a, b) in opts["spans"]
        hits = findall(u -> u.kind in (:block, :other) && u.first == a && u.last == b, units)
        length(hits) == 1 || (push!(missing, "span $(a)-$(b): no untitled unit (:block or :other) spans exactly these lines"); continue)
        chosen[hits[1]] = true
    end
    if !isempty(missing)
        foreach(m -> println(stderr, "NOT FOUND: ", m), missing)
        exit(1)
    end
    moved = findall(chosen)
    isempty(moved) && error("nothing selected")
    owned = falses(length(lines))
    for k in moved, i in units[k].prefix:units[k].last
        owned[i] = true
    end
    # --gap-comments: the section comment above a moved unit, across the blank lines below it
    sections = Tuple{Int,Int,Int}[]                 # (unit index, run's first line, run's last line)
    if opts["gap-comments"]
        for k in moved
            floor = k == 1 ? 0 : units[k - 1].last
            p = units[k].prefix - 1
            while p > floor && _su_blank(lines[p])
                p -= 1
            end
            p == units[k].prefix - 1 && continue    # no blank line: the prefix already took any comment
            q = p
            while q > floor && _su_comment(lines[q])
                q -= 1
            end
            (q == p || q + 1 == 1) && continue       # no comment run, or the file's header
            push!(sections, (k, q + 1, p))
            for i in q + 1:units[k].prefix - 1
                owned[i] = true
            end
        end
    end
    moved_text = join([lines[i] for i in eachindex(lines) if owned[i]], "\n")
    remaining = String[]
    blanks = 0
    for i in eachindex(lines)
        owned[i] && continue
        if isempty(strip(lines[i]))
            blanks += 1
            blanks <= 2 && push!(remaining, String(lines[i]))
        else
            blanks = 0
            push!(remaining, String(lines[i]))
        end
    end
    # ---- the plan ----
    println("plan: $(length(moved)) units, $(count(owned)) lines from $(from) to $(to)")
    for k in moved
        u = units[k]
        label = isempty(u.name) ? String(lines[u.first])[1:min(end, 80)] : u.name
        println("  $(u.prefix == u.first ? "" : "$(u.prefix)+")$(u.first)-$(u.last)  $(u.kind)  $(label)")
        for (j, a, b) in sections
            j == k && println("      with its section comment $(a)-$(b): $(String(lines[a])[1:min(end, 80)])")
        end
    end
    # ---- the report: helpers across the cut, both directions ----
    moved_syms = union(Set{Symbol}(), (unit_symbols(units[k]) for k in moved)...)
    kept = [u for (k, u) in enumerate(units) if !chosen[k]]
    kept_syms = union(Set{Symbol}(), (unit_symbols(u) for u in kept)...)
    println("\nhelpers the moved units still reach for in $(from) (move them too, or into common.jl):")
    left = [u for u in kept if u.kind === :def && any(Symbol(n) in moved_syms for n in unit_names(u))]
    for u in left
        # a `Module.method(::T)` definition travels with its struct T, so it is not a second user
        others = [v for v in kept if v !== u && !(v.kind === :method && any(Symbol(n) in unit_symbols(v) for n in unit_names(u)))]
        both = any(Symbol(n) in union(Set{Symbol}(), (unit_symbols(v) for v in others)...) for n in unit_names(u))
        println("  $(u.name) (line $(u.first)) -- used by the moved text", both ? " AND by the remaining file: common.jl" : " only: move it along")
    end
    isempty(left) && println("  none")
    println("\nmoved helpers the remaining file still uses (they belong in common.jl instead):")
    back = [units[k] for k in moved if units[k].kind === :def && any(Symbol(n) in kept_syms for n in unit_names(units[k]))]
    foreach(u -> println("  $(u.name) (line $(u.first))"), back)
    isempty(back) && println("  none")
    opts["dry-run"] && (println("\ndry run: nothing written"); return)
    # ---- write ----
    dest = isfile(to) ? read(to, String) : "# $(basename(to)): suite units moved from $(basename(from)) by test/move_testsets.jl\n"
    endswith(dest, "\n") || (dest *= "\n")
    open(to, "w") do io
        write(io, dest, "\n", moved_text, "\n")
    end
    open(from, "w") do io
        write(io, join(remaining, "\n"))
        endswith(remaining[end], "\n") || write(io, "\n")
    end
    # both results must still parse: the cut is verified, not assumed
    suite_units(read(to, String); filename=to)
    suite_units(read(from, String); filename=from)
    println("\nwritten: $(to) (+$(count(owned)) lines), $(from) ($(length(remaining)) lines); both parse")
end

main(ARGS)

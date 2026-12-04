# API migration stage 7 (ruling 47): the per-site `sigma` round-trip table, STATIC part. Bare Julia, no
# Octopus. Reads the census log of `census_sigma.jl` (the 3+4 evidence census, run on the current tree), takes
# every `Beam` / `LumpedRadSpec` / `LumpedRadSpec{T}` / `ElementSpec{:lumped_radiation}` call of class SIGMA or
# BOTH outside docs/history, re-parses the file, finds the call at that line and evaluates its `beta`, `sigma`
# (and `optics`) keyword expressions where they are literals, literal arithmetic, or names bound to such in the
# same file (`const X = (...)`, `X = (...)`, a NamedTuple field `ele.sigma` of a literal NamedTuple bound in the
# file). The site's numeric type is the typed head (`{Float32}`) or the `Beam` type argument (`Float64`,
# `Float32`) when literal, else `Float64`; a type variable (`T`) marks the site `run-time`. For every valued site:
#   emit = sigma .^ 2 ./ beta         (the expression form the moved source writes, evaluated as written)
#   rt_i = sqrt(T(beta[i]) * T(emit[i]))   (the code's own expression: Beam.jl `_normalize_emit!` after
#                                           `_tuple_typed`; radiation.jl after `_fixed_tuple`)
# and the row says per plane whether rt_i === T(sigma[i]) (bitwise) and the deviation in ulps of T(sigma[i]).
# Unit-default beta (no `beta`, no `optics`): beta = (1, 1, 1); the round trip is sqrt(x*x) == x, checked, not
# assumed. A site whose values this part cannot evaluate is listed `unvalued` for the run-time part.
#   julia --startup-file=no sigma_roundtrip.jl <census_sigma.log> <out.tsv> <repo-root> [--runtime <prelude log tsv>]
#   julia --startup-file=no sigma_roundtrip.jl --moved <table.tsv>      # on the moved tree: every moved site's emit = the table's
# Also written: <out.tsv>.titles.txt, the suite testsets holding the sites still unvalued (the run-time part's list).
const CENSUS = ARGS[1]; const OUT = length(ARGS) >= 2 ? ARGS[2] : ""; const ROOT = length(ARGS) >= 3 && ARGS[1] != "--moved" ? ARGS[3] : pwd()
const FROZEN = Set(["validation/api_migration_preservation.jl", "validation/api_migration_ramp_preservation.jl",
                    "validation/api_migration_acceleration_baseline.jl", "profiling/benchmark_track_cpu.jl",
                    "profiling/benchmark_collide_cpu.jl", "profiling/machine_description_parity.jl"])
const PINS = Set(["test/suite/emittance_interface.jl", "test/suite/beam_reference.jl"])   # the deprecated route's own pins
struct Site; file::String; line::Int; head::String; cls::String; text::String; end
function sites()
    out = Site[]
    for l in eachline(CENSUS)
        startswith(l, "ROW ") || continue
        f = split(l, '\t')
        head, cls, where = String(f[1][5:end]), String(f[2]), String(f[3])
        # The Gaussian beam and the radiation element only: the strong beam's `sigma` is another campaign's.
        (head in ("Beam", "Octopus.Beam") || occursin("LumpedRad", head) || occursin("lumped_radiation", head)) || continue
        cls in ("SIGMA", "BOTH") || continue
        m = match(r"^([^:]+):(\d+)", where); m === nothing && continue
        file = String(m.captures[1]); startswith(file, "docs/history") && continue
        push!(out, Site(file, parse(Int, m.captures[2]), head, cls, length(f) >= 5 ? String(f[5]) : ""))
    end
    out
end
# --- the parse: the call node at the site's line, by head and keyword
callee(e) = e isa Expr && e.head === :call ? e.args[1] : nothing
bare(c) = c isa Expr && c.head === :. && length(c.args) == 2 && c.args[2] isa QuoteNode ? c.args[2].value :
          c isa Expr && c.head === :curly ? Expr(:curly, bare(c.args[1]), c.args[2:end]...) : c
function target_kind(e)
    c = bare(callee(e))
    c === :Beam && return :Beam
    c === :LumpedRadSpec && return :Rad
    c isa Expr && c.head === :curly && c.args[1] === :LumpedRadSpec && return :Rad
    c isa Expr && c.head === :curly && c.args[1] === :ElementSpec && length(c.args) == 2 && c.args[2] == QuoteNode(:lumped_radiation) && return :Rad
    nothing
end
function kwargs_of(e)
    kws = Dict{Symbol,Any}()
    for a in e.args[2:end]
        if a isa Expr && a.head === :parameters
            for p in a.args
                p isa Expr && p.head === :kw && p.args[1] isa Symbol && (kws[p.args[1]] = p.args[2])
                p isa Symbol && (kws[p] = p)
            end
        elseif a isa Expr && a.head === :kw && a.args[1] isa Symbol
            kws[a.args[1]] = a.args[2]
        end
    end
    kws
end
positionals(e) = [a for a in e.args[2:end] if !(a isa Expr && a.head in (:parameters, :kw))]
# A call that splats keywords (`kw...`) may receive its sizes or `beta` from the splat: the table cannot see them.
has_splat(e) = any(a -> a isa Expr && (a.head === :... || (a.head === :parameters && any(x -> x isa Expr && x.head === :..., a.args))), e.args[2:end])
function find_call!(found, ex, line, want_line)
    ex isa Expr || return
    l = line
    if ex.head === :call && target_kind(ex) !== nothing && l == want_line
        push!(found, ex)
    end
    for a in ex.args
        a isa LineNumberNode ? (l = a.line) : find_call!(found, a, l, want_line)
    end
end
# --- bindings a site may read: the file's TOP-LEVEL assignments (`const X = ...`, `X = ...`) and the
# assignments inside the top-level expression that holds the call (its testset, let or function). A name
# bound more than once in that scope is ambiguous and left unbound (the site is then `unvalued`), so a name
# reused across testsets never lends a wrong value.
function assignments!(acc, ex)
    ex isa Expr || return
    if ex.head === :(=) && ex.args[1] isa Symbol
        push!(get!(acc, ex.args[1], Any[]), ex.args[2])
    elseif ex.head === :const
        assignments!(acc, ex.args[1])
    end
    for a in ex.args; assignments!(acc, a); end
end
function scoped_bindings(file_ex, want_line)
    top = Dict{Symbol,Vector{Any}}()
    enclosing = nothing
    for (i, e) in enumerate(file_ex.args)
        e isa LineNumberNode && continue
        # the top-level expression's line span: from its line to the next top-level line
        if e isa Expr && (e.head === :(=) || e.head === :const)
            assignments!(top, e)
        end
    end
    lines = [a.line for a in file_ex.args if a isa LineNumberNode]
    exprs = [a for a in file_ex.args if !(a isa LineNumberNode)]
    for (k, e) in enumerate(exprs)
        first_line = k <= length(lines) ? lines[k] : 0
        last_line = k < length(lines) ? lines[k + 1] - 1 : typemax(Int)
        if first_line <= want_line <= last_line
            enclosing = e; break
        end
    end
    local_acc = Dict{Symbol,Vector{Any}}()
    enclosing === nothing || assignments!(local_acc, enclosing)
    b = Dict{Symbol,Any}()
    for (k, v) in top
        length(v) == 1 && (b[k] = v[1])
    end
    for (k, v) in local_acc          # the enclosing scope wins; a name bound twice there is ambiguous
        length(v) == 1 ? (b[k] = v[1]) : delete!(b, k)
    end
    b
end
# --- literal evaluation: numbers, tuples, +-*/^, parenthesized, Float32(x)/Float64(x), names and fields through bindings
const LIT_FUNCS = Dict(:+ => +, :- => -, :* => *, :/ => /, :^ => ^, :sqrt => sqrt, :Float32 => Float32, :Float64 => Float64,
                       # the broadcast forms a moved site writes (`sigma .^ 2 ./ beta`), elementwise on tuples
                       :.^ => (a, b) -> a .^ b, :./ => (a, b) -> a ./ b, :.* => (a, b) -> a .* b)
const LIT_CONSTS = Dict(:Inf => Inf, :NaN => NaN, :pi => pi, :Inf32 => Inf32, :NaN32 => NaN32)
# The NamedTuple literal an owner expression denotes: a name bound to one, or a field chain `a.b.c` through
# NamedTuple literals (`input.ele` where `input = (ele = (...), ...)`).
function resolve_owner(ex, b, depth=0)
    depth > 8 && error("owner chain too deep")
    if ex isa Symbol
        haskey(b, ex) || error("unbound owner $(ex)")
        return resolve_owner(b[ex], b, depth + 1)
    elseif ex isa Expr && ex.head === :. && length(ex.args) == 2 && ex.args[2] isa QuoteNode
        return resolve_owner(field_expr(resolve_owner(ex.args[1], b, depth + 1), ex.args[2].value), b, depth + 1)
    elseif ex isa Expr && ex.head === :tuple
        return ex
    elseif ex isa Expr && ex.head === :call && (bare(ex.args[1]) === :LinearOptics ||
                                                (bare(ex.args[1]) isa Expr && bare(ex.args[1]).head === :curly && bare(ex.args[1]).args[1] === :LinearOptics))
        # an optics point built from literals: `o.twiss.beta` is the call's `beta` keyword (the moved sites'
        # `./ o.twiss.beta` reads it), so the point stands in as the NamedTuple literal `(; twiss = (; beta, alpha))`
        kws = kwargs_of(ex)
        haskey(kws, :beta) || error("optics point without a literal beta: $(ex)")
        inner = Expr(:tuple, Expr(:parameters, Expr(:kw, :beta, kws[:beta]), (haskey(kws, :alpha) ? (Expr(:kw, :alpha, kws[:alpha]),) : ())...))
        return Expr(:tuple, Expr(:parameters, Expr(:kw, :twiss, inner)))
    end
    error("owner is not a NamedTuple literal: $(ex)")
end
function field_expr(nt, field)
    for a in nt.args
        if a isa Expr && a.head === :parameters
            for p in a.args
                p isa Expr && p.head === :kw && p.args[1] === field && return p.args[2]
            end
        elseif a isa Expr && a.head === :(=) && a.args[1] === field
            return a.args[2]
        end
    end
    error("field $(field) not in the NamedTuple literal")
end
function evaluate(ex, b, depth=0)
    depth > 8 && error("binding chain too deep")
    ex isa Number && return ex
    ex isa Symbol && haskey(LIT_CONSTS, ex) && return LIT_CONSTS[ex]
    ex isa Symbol && (haskey(b, ex) ? (return evaluate(b[ex], b, depth + 1)) : error("unbound $(ex)"))
    ex isa Expr || error("not a literal: $(ex)")
    if ex.head === :tuple
        return Tuple(evaluate(a, b, depth) for a in ex.args if !(a isa Expr && a.head === :parameters))
    elseif ex.head === :call && haskey(LIT_FUNCS, ex.args[1])
        return LIT_FUNCS[ex.args[1]]((evaluate(a, b, depth) for a in ex.args[2:end])...)
    elseif ex.head === :call && ex.args[1] === :T && haskey(b, :T) && b[:T] isa Type
        return b[:T](evaluate(ex.args[2], b, depth))
    elseif ex.head === :. && length(ex.args) == 2 && ex.args[2] isa QuoteNode
        return evaluate(field_expr(resolve_owner(ex.args[1], b, depth + 1), ex.args[2].value), b, depth + 1)
    end
    error("cannot evaluate $(ex)")
end
const _FILE_LINES = Dict{String,Vector{String}}()
file_lines(path) = get!(() -> readlines(path), _FILE_LINES, path)
# The first line of the statement holding line `l`: walk back while the previous line leaves brackets open (a
# `@test_throws ArgumentError compile_runtime(` continued by the call on the next line); strings and `#`
# comments are skipped crudely, which is enough for the suite's probes.
function bracket_balance(line)
    depth = 0; instr = false; i = 1
    while i <= lastindex(line)
        c = line[i]
        if instr
            c == '\\' && (i = nextind(line, i)); c == '"' && (instr = false)
        elseif c == '"'
            instr = true
        elseif c == '#'
            break
        elseif c in ('(', '[', '{')
            depth += 1
        elseif c in (')', ']', '}')
            depth -= 1
        end
        i = nextind(line, i)
    end
    depth
end
function statement_start(lines, l)
    while l > 1 && bracket_balance(lines[l - 1]) > 0
        l -= 1
    end
    l
end
function enclosing_title(file_ex, want_line)
    lines = [a.line for a in file_ex.args if a isa LineNumberNode]
    exprs = [a for a in file_ex.args if !(a isa LineNumberNode)]
    for (k, e) in enumerate(exprs)
        first_line = k <= length(lines) ? lines[k] : 0
        last_line = k < length(lines) ? lines[k + 1] - 1 : typemax(Int)
        first_line <= want_line <= last_line || continue
        if e isa Expr && e.head === :macrocall && e.args[1] === Symbol("@testset") && length(e.args) >= 3 && e.args[3] isa String
            return e.args[3]
        elseif e isa Expr && e.head === :if && e.args[1] isa Expr && e.args[1].head === :call && e.args[1].args[1] === :_lane_gate
            return e.args[1].args[2]
        end
        return ""
    end
    ""
end
# The site's numeric type from the call itself: a curly head's type argument (`LumpedRadSpec{Float32}`), a
# Beam's positional type argument, a name bound to `Float32`/`Float64` in scope (`const T = Float64`); a type
# variable left unbound is `nothing` (the site is instantiated for both types).
function type_of_symbol(sym, b)
    sym === :Float32 && return Float32
    sym === :Float64 && return Float64
    sym isa Symbol && haskey(b, sym) && b[sym] isa Symbol && return type_of_symbol(b[sym], b)
    nothing
end
function site_type(e, head, b)
    c = bare(callee(e))
    if c isa Expr && c.head === :curly && c.args[1] === :LumpedRadSpec && length(c.args) == 2
        return type_of_symbol(c.args[2], b)
    end
    if target_kind(e) === :Beam
        for a in positionals(e)
            a isa Symbol && a in (:Float32, :Float64, :T, :RT, :FT) && return type_of_symbol(a, b)
        end
    end
    Float64
end
ulps(x::T, y::T) where {T} = x == y ? 0 : round(Int, abs(Float64(x) - Float64(y)) / Float64(eps(y)))
# The round trip of valued inputs: emit as the moved source evaluates it (the literals' own arithmetic), the
# constructor's conversions, the code's sqrt. Returns (status, T, beta, sigma, emit, bitwise, ulps, relative).
function roundtrip(Tt, beta, sig)
    all(x -> x isa Number, sig) && all(x -> x isa Number, beta) || error("non-numeric")
    length(beta) == length(sig) || error("beta and sigma lengths differ")
    emit = sig .^ 2 ./ beta
    rt = ntuple(i -> sqrt(Tt(beta[i]) * Tt(emit[i])), length(sig))
    tsig = ntuple(i -> Tt(sig[i]), length(sig))
    bw = ntuple(i -> rt[i] === tsig[i], length(sig))
    u = ntuple(i -> ulps(rt[i], tsig[i]), length(sig))
    rel = ntuple(i -> tsig[i] == 0 ? 0.0 : abs(Float64(rt[i]) - Float64(tsig[i])) / abs(Float64(tsig[i])), length(sig))
    status = any(x -> x < 0, sig) ? "negative sentinel" : all(bw) ? "bitwise" : "non-bitwise"
    (status, string(Tt), repr(beta), repr(sig), repr(emit), repr(bw), repr(u), repr(rel))
end
# Run-time merge: `--runtime <tsv>` values the sites the static part left unvalued from the prelude's log (the
# records TSV as written, keyed by block).
function runtime_rows(path)
    # The prelude's records: `site` is the extracted runner's pseudo-file `<file>[<title>]:<line>`, whose line is
    # the testset body's first statement for every call of the block (the block is evaluated as one top-level
    # thunk, so the frame carries the block, not the call), so a record is keyed by the block, (file, title),
    # and valued against the block's unvalued sites below (one block, one or several sites: see the merge).
    rows = Dict{Tuple{String,String},Vector{Any}}()
    for (i, l) in enumerate(eachline(path))
        i == 1 && continue
        f = split(l, '\t'); length(f) >= 4 || continue
        m = match(r"^([^\[]+)\[(.*)\]:\d+$", f[1]); m === nothing && continue
        startswith(m[2], "def ") && continue
        T = f[2] == "Float32" ? Float32 : Float64
        beta = eval(Meta.parse(String(f[3]))); sig = eval(Meta.parse(String(f[4])))
        v = get!(rows, (String(m[1]), String(m[2])), Any[])
        (T, beta, sig) in v || push!(v, (T, beta, sig))
    end
    rows
end
# The moved tree's check: every site the table moved now passes `emit`; its expression must evaluate to the
# table's `emit` value exactly (an `emit` typo would show). `--moved <table.tsv>` reads the table's bitwise rows
# and reports per site whether the moved source's `emit` evaluates to the recorded tuple.
function moved_check(table)
    # A row valued at run time (beta_source `run-time`) or kept for a splat has no statically evaluable `emit`
    # expression: for those the check is presence (an `emit` keyword, no `sigma`); an instantiated row binds `T`.
    ok = 0; presence = 0; kept = 0; bad = String[]; missing = String[]
    # the mover's decision is per site (every row of a census line): a bitwise row whose site also has a
    # non-bitwise or unvalued row (another instantiation) was kept, and is not expected to carry `emit`
    statuses = Dict{Tuple{String,Int},Set{String}}()
    for (i, l) in enumerate(eachline(table))
        i == 1 && continue
        f = split(l, '\t'); length(f) >= 14 || continue
        push!(get!(statuses, (String(f[1]), parse(Int, f[2])), Set{String}()), String(f[14]))
    end
    for (i, l) in enumerate(eachline(table))
        i == 1 && continue
        f = split(l, '\t'); length(f) >= 14 || continue
        f[14] == "bitwise" && !(f[5] in ("frozen", "pin", "src")) && f[4] != "BOTH" || continue
        if statuses[(String(f[1]), parse(Int, f[2]))] != Set(["bitwise"])
            kept += 1; continue
        end
        file, line = String(f[1]), parse(Int, f[2])
        ex = Meta.parseall(read(joinpath(ROOT, file), String); filename=file)
        found = Any[]; find_call!(found, ex, 0, line)
        b = scoped_bindings(ex, line)
        occursin("(instantiated)", f[6]) && (b[:T] = startswith(f[6], "Float32") ? Float32 : Float64)
        calls = [c for c in found if haskey(kwargs_of(c), :sigma) || haskey(kwargs_of(c), :emit)]
        e = isempty(calls) ? nothing : something(findfirst(c -> haskey(kwargs_of(c), :emit), calls), 1) |> i -> calls[i]
        if e === nothing || !haskey(kwargs_of(e), :emit)
            # a call that still passes `sigma` with a splat and no beta is a kept site, not a missing move
            if e !== nothing && haskey(kwargs_of(e), :sigma) && has_splat(e) && !haskey(kwargs_of(e), :beta) && !haskey(kwargs_of(e), :optics)
                presence += 1; continue
            end
            push!(missing, "$(file):$(line)"); continue
        end
        if f[7] == "run-time"
            haskey(kwargs_of(e), :sigma) ? push!(bad, "$(file):$(line) sigma still passed beside emit") : (presence += 1)
            continue
        end
        try
            v = evaluate(kwargs_of(e)[:emit], b)
            expected = eval(Meta.parse(String(f[10])))
            v == expected ? (ok += 1) : push!(bad, "$(file):$(line) emit=$(v) table=$(expected)")
        catch err
            push!(bad, "$(file):$(line) " * first(sprint(showerror, err), 100))
        end
    end
    println("SIGMA-MOVED-CHECK ok=$(ok) presence_only=$(presence) kept_by_site_decision=$(kept) mismatched=$(length(bad)) without_emit=$(length(missing))")
    foreach(x -> println("  MISMATCH ", x), bad); foreach(x -> println("  NO-EMIT ", x), missing)
    isempty(bad) && isempty(missing) || exit(1)
end
function main()
    if length(ARGS) >= 2 && ARGS[1] == "--moved"
        return moved_check(ARGS[2])
    end
    runtime = Dict{String,Vector{Any}}()
    titles = Set{String}()
    if length(ARGS) >= 5 && ARGS[4] == "--runtime"
        runtime = runtime_rows(ARGS[5])
    end
    rows = String[]
    push!(rows, join(("file", "line", "head", "class", "group", "T", "beta_source", "beta", "sigma", "emit",
                      "bitwise", "ulps", "relative", "status", "note", "testset"), '\t'))
    counts = Dict{String,Int}()
    pending = Any[]        # unvalued, non-probe sites awaiting the run-time records of their block
    for s in sites()
        group = s.file in FROZEN ? "frozen" : s.file in PINS ? "pin" : startswith(s.file, "src/") ? "src" : startswith(s.file, "test/") ? "test" : "script"   # src: the constructors' own forwarding and docstrings, no user site
        path = joinpath(ROOT, s.file)
        ex = Meta.parseall(read(path, String); filename=s.file)
        found = Any[]; find_call!(found, ex, 0, s.line)
        b = scoped_bindings(ex, s.line)
        title = enclosing_title(ex, s.line)
        # A refusal probe (`@test_throws ... Beam(...)`) throws before the size is read: its `sigma` is never a beam's,
        # so the site is not valued (statically or at run time) and stays, listed as a probe.
        probe = startswith(strip(file_lines(path)[statement_start(file_lines(path), s.line)]), "@test_throws")
        status, note, T, beta_src, betav, sigv, emitv, bits, ulpv, relv = "unvalued", "", "", "", "", "", "", "", "", ""
        Tt = nothing
        extra_rows = String[]
        if isempty(found)
            note = "no call parsed at this line"
        else
            e = something(findfirst(c -> haskey(kwargs_of(c), :sigma), found), 1) |> i -> found[i]; kws = kwargs_of(e)
            Tt = site_type(e, s.head, b)
            if probe
                note = "unvalued: refusal probe (@test_throws), the call throws before the size is read"
            elseif has_splat(e)
                note = "unvalued: splatted keywords (kw...) may carry beta or the size"
            elseif !haskey(kws, :sigma)
                note = "sigma not a keyword here (splat?)"
            else
                try
                    if Tt === nothing
                        # A type variable: the site is instantiated for both types the suite uses.
                        for Tc in (Float32, Float64)
                            bc = copy(b); bc[:T] = Tc
                            sigc = evaluate(kws[:sigma], bc)
                            haskey(kws, :optics) && error("optics with a type variable: run-time")
                            betac = haskey(kws, :beta) ? evaluate(kws[:beta], bc) : ntuple(_ -> 1, length(sigc))
                            r = roundtrip(Tc, betac, sigc)
                            push!(extra_rows, join((s.file, string(s.line), s.head, s.cls, group, r[2] * " (instantiated)",
                                                    haskey(kws, :beta) ? "literal" : "unit default", r[3], r[4], r[5], r[6], r[7], r[8], r[1], "", title), '\t'))
                            counts[group * "/" * r[1]] = get(counts, group * "/" * r[1], 0) + 1
                        end
                        status = "instantiated"
                    else
                    sig = evaluate(kws[:sigma], b)
                    if haskey(kws, :optics)
                        beta_src = "optics"
                        o = kws[:optics] isa Symbol && haskey(b, kws[:optics]) ? b[kws[:optics]] : kws[:optics]
                        c = callee(o)
                        if c !== nothing && (bare(c) === :LinearOptics || (bare(c) isa Expr && bare(c).head === :curly && bare(c).args[1] === :LinearOptics)) && haskey(kwargs_of(o), :beta)
                            beta = evaluate(kwargs_of(o)[:beta], b)
                            beta_src = "optics point (literal beta)"
                        else
                            error("optics point not a literal LinearOptics(; beta = ...): run-time")
                        end
                    else
                        beta = haskey(kws, :beta) ? evaluate(kws[:beta], b) : ntuple(_ -> 1, length(sig))
                        beta_src = haskey(kws, :beta) ? "literal" : "unit default"
                    end
                    r = roundtrip(Tt, beta, sig)
                    status, T, betav, sigv, emitv, bits, ulpv, relv = r
                    status == "negative sentinel" && (note = "the old off switch has no emit spelling")
                    end
                catch err
                    note = replace("unvalued: $(sprint(showerror, err))", r"\s+" => " ")[1:min(end, 120)]
                end
            end
        end
        # The run-time log values what the static part could not (the prelude's records at this site).
        if status == "unvalued" && !probe && !isempty(runtime)
            # deferred: valued from the run-time records of the site's block once every site of the block is known
            push!(pending, (s=s, Tt=Tt, title=title, group=group, note=note))
            startswith(s.file, "test/suite/") && !isempty(title) && push!(titles, title)
            append!(rows, extra_rows)
            continue
        end
        status == "unvalued" && startswith(s.file, "test/suite/") && !isempty(title) && push!(titles, title)
        status in ("instantiated", "run-time valued") || (counts[group * "/" * status] = get(counts, group * "/" * status, 0) + 1)
        status in ("instantiated", "run-time valued") ||
            push!(rows, join((s.file, string(s.line), s.head, s.cls, group, T, beta_src, betav, sigv, emitv, bits, ulpv, relv, status, note, title), '\t'))
        append!(rows, extra_rows)
    end
    # The run-time valuation, by block: a record belongs to the testset it was logged in; a block with one
    # unvalued site gives it every record of the site's type; a block with several unvalued sites gives them
    # its records only when those agree on one (beta, sigma) pair per type (any executing site saw that pair),
    # and otherwise leaves the sites unvalued, saying so (never a guess between sites).
    per_block = Dict{Tuple{String,String},Int}()
    for p in pending
        k = (basename(p.s.file), p.title); per_block[k] = get(per_block, k, 0) + 1
    end
    for p in pending
        s, group, title = p.s, p.group, p.title
        k = (basename(s.file), title)
        recs = [r for r in get(runtime, k, Any[]) if p.Tt === nothing || r[1] === p.Tt]
        pairs = Dict{Any,Set{Any}}()
        for r in recs
            push!(get!(pairs, r[1], Set{Any}()), (r[2], r[3]))
        end
        ambiguous = per_block[k] > 1 && any(length(v) > 1 for v in values(pairs))
        if isempty(recs) || ambiguous
            note = isempty(recs) ? p.note * "; no run-time record for this block" :
                   p.note * "; run-time records ambiguous across $(per_block[k]) unvalued sites of the testset"
            counts[group * "/unvalued"] = get(counts, group * "/unvalued", 0) + 1
            push!(rows, join((s.file, string(s.line), s.head, s.cls, group, "", "", "", "", "", "", "", "", "unvalued", note, title), '\t'))
        else
            for (Tc, betac, sigc) in recs
                r = roundtrip(Tc, betac, sigc)
                push!(rows, join((s.file, string(s.line), s.head, s.cls, group, r[2] * " (run-time)", "run-time", r[3], r[4], r[5], r[6], r[7], r[8], r[1], "", title), '\t'))
                counts[group * "/" * r[1]] = get(counts, group * "/" * r[1], 0) + 1
            end
        end
    end
    open(OUT * ".titles.txt", "w") do io; foreach(t -> println(io, t), sort!(collect(titles))); end
    # One line per row: a field never carries a tab or a newline (a multi-line expression's repr would).
    clean(r) = join((replace(f, r"[\t\r\n]+" => " ") for f in split(r, '\t')), '\t')
    open(OUT, "w") do io; foreach(r -> println(io, clean(r)), rows); end
    println("SIGMA-ROUNDTRIP sites=$(length(rows) - 1) out=$(OUT)")
    for k in sort!(collect(keys(counts))); println("COUNT ", rpad(k, 28), counts[k]); end
end
main()

# Census of the cross-backend rounding machinery on the tree the simplification note is written against (634d7d3):
# what the batch removes and what it keeps, counted from the code (no GPU, no measurement).
# Run (author N, 2026-12-11), from the repository root:
#   result/simplification_note_2026_12_11/bin/jl-N --project=. --threads=4 /tmp/claude-octopus-sn/N/probes/census_634d7d3.jl \
#       > /tmp/claude-octopus-sn/N/probes/census_634d7d3.out 2>&1
# Prints: registered kinds; regime rows per precision with edge, line_bound and :not_measured counts; the distinct
# classes (regime strings) the kinds' class points and the rows reach, with their bounds per precision; measured vs
# unmeasured; the bound distribution; the parsed `_rounding_class` / `_rounding_written_over` / `_rounding_through`
# call sites per src file; the `_ROUNDING_EDGE_*` constants per file; the regime literals.
using Octopus
const O = Octopus
using Printf

println("tree: ", readchomp(`git -C $(pkgdir(O)) rev-parse --short HEAD`), "  pathof: ", pathof(O))
kinds = sort!(collect(keys(O.ELEMENT_META_BY_KIND)))
println("registered kinds: ", length(kinds))

as_line_element(kind, spec) = let owner = O.ELEMENT_META_BY_KIND[kind].stored_kernel_of
    owner === nothing ? spec : owner === :gaussian_strong_beam ? GaussianStrongBeamSpec(; thin=spec, ns=1) : error("owner $(owner)")
end

for T in (Float64, Float32)
    rows = O._cross_backend_regime_instances(T)
    nedge = count(r -> r.edge !== nothing, rows)
    edges = unique([r.edge[1] for r in rows if r.edge !== nothing])
    nlb = count(r -> r.line_bound isa Tuple, rows)
    nnm = count(r -> r.line_bound === :not_measured, rows)
    nrt = count(r -> r.element isa O.AbstractTrackOp, rows)
    ntuple_rows = count(r -> r.element isa Tuple || r.element isa BeamLine, rows)
    println(@sprintf("%s: regime rows %d (edge-tagged %d over %d edges; line_bound %d; :not_measured %d; runtime-op rows %d; line rows %d)",
                     T, length(rows), nedge, length(edges), nlb, nnm, nrt, ntuple_rows))
    classes = Dict{String,Any}()
    unmeasured = String[]
    errors = String[]
    for kind in kinds
        el = try
            O._cross_backend_in_precision(as_line_element(kind, O._example_measurement_point(kind)), T)
        catch e
            push!(errors, "example $(kind): " * first(sprint(showerror, e), 100)); continue
        end
        c = O._tracked_rounding_class(el)
        classes[c.regime] = (c, "example: $(kind)")
        c.measured || push!(unmeasured, "example: $(kind)")
    end
    for r in rows
        c = try O._tracked_rounding_class(r.element) catch e; push!(errors, "row $(r.label): " * first(sprint(showerror, e), 100)); continue end
        haskey(classes, c.regime) || (classes[c.regime] = (c, r.label))
        c.measured || push!(unmeasured, r.label)
    end
    println("  distinct classes (regime strings) reached: ", length(classes), "; instances reading UNMEASURED: ", length(unmeasured))
    foreach(u -> println("    unmeasured: ", u), unmeasured)
    foreach(e -> println("    error: ", e), errors)
    hist = Dict{Int,Int}()
    for (_, (c, _)) in classes
        b = O._cross_backend_bound(c, T)
        b === nothing && (b = -1)
        hist[b] = get(hist, b, 0) + 1
    end
    println("  bound distribution over distinct measured+unmeasured classes (", T, "; -1 = none declared): ",
            join(("$(k)=>$(hist[k])" for k in sort!(collect(keys(hist)))), ", "))
end

# The source: every call of the class constructors, the edges, the regime literals.
calls = Dict{String,Dict{Symbol,Int}}()
edges = Dict{String,Vector{Symbol}}()
literals = Set{String}()
for f in sort!(readdir(joinpath(pkgdir(O), "src", "elements"); join=true))
    endswith(f, ".jl") || continue
    b = basename(f)
    function walk(ex)
        ex isa Expr || return
        if ex.head === :call && ex.args[1] in (:_rounding_class, :_rounding_written_over, :_rounding_through)
            d = get!(calls, b, Dict{Symbol,Int}())
            d[ex.args[1]] = get(d, ex.args[1], 0) + 1
            if ex.args[1] in (:_rounding_class, :_rounding_written_over)
                for a in ex.args[2:end]
                    kws = a isa Expr && a.head === :parameters ? a.args : (a isa Expr && a.head === :kw ? [a] : [])
                    for kw in kws
                        (kw isa Expr && kw.head === :kw && kw.args[1] === :regime) || continue
                        v = kw.args[2]
                        v isa String && push!(literals, v)
                        v isa Expr && v.head === :if && foreach(s -> s isa String && push!(literals, s), v.args[2:end])
                    end
                end
            end
        end
        if ex.head === :const && ex.args[1] isa Expr && ex.args[1].head === :(=) && ex.args[1].args[1] isa Symbol &&
           startswith(string(ex.args[1].args[1]), "_ROUNDING_EDGE_")
            push!(get!(edges, b, Symbol[]), ex.args[1].args[1])
        end
        foreach(walk, ex.args)
    end
    walk(Meta.parseall(read(f, String); filename=f))
end
println("\nconstructor calls per file in src/elements/ (_rounding_class / _rounding_written_over / _rounding_through):")
tot = Dict{Symbol,Int}()
for b in sort!(collect(keys(calls)))
    d = calls[b]
    println(@sprintf("  %-26s %2d / %2d / %2d", b, get(d, :_rounding_class, 0), get(d, :_rounding_written_over, 0), get(d, :_rounding_through, 0)))
    for (k, v) in d; tot[k] = get(tot, k, 0) + v; end
end
println("  total: ", tot)
println("\n_ROUNDING_EDGE_* constants per file in src/elements/: ", sum(length, values(edges)))
for b in sort!(collect(keys(edges)))
    println("  ", b, ": ", join(string.(edges[b]), ", "))
end
println("\nregime literals in src/elements/: ", length(literals), " (of which stating a range, \"up to\": ",
        count(l -> occursin("up to", l), literals), "; \"outside every measured regime\": ",
        count(l -> occursin("outside every measured regime", l), literals), ")")
# _cross_backend_rounding methods (one per runtime type or wrapper)
ms = collect(methods(O._cross_backend_rounding))
println("\n_cross_backend_rounding methods: ", length(ms))
for m in ms
    println("  ", m.file, ":", m.line, "  ", m.sig)
end

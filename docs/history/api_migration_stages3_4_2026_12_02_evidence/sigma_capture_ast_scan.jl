# Bare Julia (no project, no Octopus): every @testset at ANY depth (inside `if` blocks too) whose body reaches a
# deprecated `sigma` keyword on Beam/LumpedRadSpec, directly or through a file-level helper, AND holds a log capture.
const SUITE = "/cfs/ad/dxu/Library/Julia/Octopus/test/suite"
const FILES = ARGS
isdep(f) = f in (:Beam, :LumpedRadSpec) || (f isa Expr && f.head === :curly && f.args[1] in (:Beam, :LumpedRadSpec)) ||
           (f isa Expr && f.head === :. && f.args[end] isa QuoteNode && f.args[end].value in (:Beam, :LumpedRadSpec))
haskw(a) = (a isa Expr && a.head === :kw && a.args[1] === :sigma) ||
           (a isa Expr && a.head === :parameters && any(x -> x === :sigma || haskw(x), a.args))
function walk(f, ex)
    f(ex); ex isa Expr && foreach(a -> walk(f, a), ex.args)
end
depcall(ex) = (r = false; walk(e -> (e isa Expr && e.head === :call && isdep(e.args[1]) && any(haskw, e.args[2:end])) && (r = true), ex); r)
calls(ex) = (s = Set{Symbol}(); walk(e -> (e isa Expr && e.head === :call && e.args[1] isa Symbol) && push!(s, e.args[1]), ex); s)
capture(ex) = (r = false; walk(e -> ((e isa Expr && e.head === :macrocall && string(e.args[1]) in ("@test_logs", "@test_nowarn", "@test_warn", "@test_deprecated")) ||
    (e isa Expr && e.head === :call && (e.args[1] in (:collect_test_logs, :with_logger, :TestLogger) || (e.args[1] isa Expr && e.args[1].head === :. && e.args[1].args[end] isa QuoteNode && e.args[1].args[end].value in (:collect_test_logs, :with_logger, :TestLogger))))) && (r = true), ex); r)
defname(ex) = ex isa Expr && ex.head in (:function, :(=)) && ex.args[1] isa Expr && ex.args[1].head === :call && ex.args[1].args[1] isa Symbol ? ex.args[1].args[1] : nothing
for file in FILES
    path = joinpath(SUITE, file)
    top = Meta.parseall(read(path, String); filename=path)
    helpers = Set{Symbol}()
    for a in top.args            # file-level helpers reaching a deprecated sigma (one level of transitivity, iterated)
        n = defname(a); n === nothing || (depcall(a) && push!(helpers, n))
    end
    changed = true
    while changed
        changed = false
        for a in top.args
            n = defname(a); (n === nothing || n in helpers) && continue
            isempty(intersect(calls(a), helpers)) || (push!(helpers, n); changed = true)
        end
    end
    println("# $(file): file-level helpers reaching deprecated sigma: ", collect(helpers))
    line = 0
    function visit(ex, depth)
        if ex isa LineNumberNode; line = ex.line; return; end
        ex isa Expr || return
        if ex.head === :macrocall && ex.args[1] === Symbol("@testset") && any(a -> a isa String, ex.args)
            title = first(filter(a -> a isa String, ex.args))
            d = depcall(ex); ind = intersect(calls(ex), helpers)
            if (d || !isempty(ind)) && capture(ex)
                println(file, ":", line, " depth=", depth, " | ", d ? "direct" : "via $(collect(ind))", " | ", first(title, 120))
            end
            depth == 0 || return     # nested testsets are inside their parent's verdict; report top level and if-nested
        end
        for a in ex.args; visit(a, ex.head === :macrocall && ex.args[1] === Symbol("@testset") ? depth + 1 : depth); end
    end
    visit(top, 0)
end

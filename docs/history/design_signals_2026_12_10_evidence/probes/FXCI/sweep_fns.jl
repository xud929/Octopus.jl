    # CI run 522 (plan step 9b): the MPI seam's watchdog was `Timer(1800) do _;
    # process_running(proc) && kill(proc); end`, i.e. SIGTERM to `mpiexec`, which a
    # process may ignore and on which Julia starts a graceful exit that can stall
    # (docs/experiences.md, "Julia's first SIGTERM is a graceful exit that can
    # stall"); the pattern was hand-copied into five suite sites, the PIC
    # multi-process contract and a profiling driver. Every bounded wait now goes
    # through `Octopus._wait_or_kill` (the suite's `wait_or_kill`, common.jl). This
    # sweep reads every `.jl` file of the package's code, tests, validation,
    # profiling and examples through the parser and fails any `Timer` whose
    # callback (a `do` block or a `->` argument) sends a kill with no signal or
    # with SIGTERM: `kill(p)`, `kill(p, SIGTERM)`, `kill(p, 15)`, or
    # `ccall(:kill, ...)` with SIGTERM or 15. A callback passed by name is not
    # followed (a stated limit; the tree has none).
    is_name(f, name) = f === name || (f isa Expr && f.head === :. && f.args[end] == QuoteNode(name))
    is_sigterm(a) = a === :SIGTERM || a == 15 || is_name(a, :SIGTERM)
    function soft_kill(x)
        x isa Expr || return false
        if x.head === :call
            args = [a for a in x.args[2:end] if !(a isa Expr && a.head === :parameters)]
            is_name(x.args[1], :kill) && (length(args) == 1 || (length(args) >= 2 && is_sigterm(args[2]))) && return true
            x.args[1] === :ccall && !isempty(args) && args[1] == QuoteNode(:kill) && is_sigterm(args[end]) && return true
        end
        return any(soft_kill, x.args)
    end
    function timer_sites!(sites, x, file, line)
        x isa Expr || return sites
        # a `do` block's callback is the :do's second argument (its call holds no `->`); a `->` argument
        # is the other form
        lambdas = x.head === :call && is_name(x.args[1], :Timer) ? [a for a in x.args[2:end] if a isa Expr && a.head === :->] : []
        timer = x.head === :do && x.args[1] isa Expr && x.args[1].head === :call && is_name(x.args[1].args[1], :Timer) ? x.args[2] :
                isempty(lambdas) ? nothing : Expr(:block, lambdas...)
        timer === nothing || push!(sites, (file=file, line=line[], kills=soft_kill(timer)))
        for a in x.args
            a isa LineNumberNode ? (line[] = a.line) : timer_sites!(sites, a, file, line)
        end
        return sites
    end
    scan(text, file) = timer_sites!(NamedTuple[], Meta.parseall(text; filename=file), file, Ref(0))
root = ARGS[1]
files = [joinpath(d, f) for top in ("src", "ext", "test", "validation", "profiling", "examples")
         if isdir(joinpath(root, top)) for (d, _, fs) in walkdir(joinpath(root, top)) for f in fs if endswith(f, ".jl")]
sites = reduce(vcat, (scan(read(f, String), relpath(f, root)) for f in files); init=NamedTuple[])
println(length(files), " files, ", length(sites), " Timer sites; SIGTERM-killing:")
foreach(s -> s.kills && println("  ", s.file, ":", s.line), sites)

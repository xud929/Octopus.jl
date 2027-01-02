# The printed remedy on random lines. usage: julia ... remedy.jl TYPE ORDER LINES SEED
# Every energy behind the first cavity is the compiled exit, gamma0 = compile_runtime(spec).gamma1 or e0 = gamma0*mc2.
# Two counts: all drawn lines, and those whose own spelling is refused. None may be refused.
src = replace(read(joinpath(@__DIR__, "fuzz.jl"), String), "\nmain()\n" => "\n", "@__DIR__" => repr(@__DIR__)); include_string(Main, src)
function remedies()
    V = KIND == "Float32" ? Float32 : Float64
    all_ = bad = own = ownbad = overflow = 0
    for i in 1:LINES
        plan = draw(MersenneTwister(1_000_000SEED + i))
        m, ideal, sizes = exact(plan)
        all(x -> O._primal(plan.strength ? x : x/m) > 1.0005, ideal) || continue
        first_ok = true
        try
            l, _ = specs(plan, V, m, ideal, sizes); ws = walk(l); all(w -> w.ok, ws) || continue
            first_ok = all(w -> w.agree, ws)
        catch err; err isa ArgumentError || rethrow(); continue end
        copies = merge(plan, (; styles=map(s -> merge(s, (; style=:copy, rstyle=:copy)), plan.styles)))
        l, _ = specs(copies, V, m, ideal, sizes); ws = walk(l)
        all_ += 1; own += !first_ok
        if !all(w -> w.ok && w.agree, ws)
            any(w -> any(!isfinite, [comps(w.a); comps(w.b)]), ws) && (overflow += 1; continue)
            bad += 1; ownbad += !first_ok
            bad <= 2 && println("  refused remedy, line $i")
        end
    end
    println("$KIND order $ORD: $all_ lines with the remedy, refused $bad. $own of them are refused as first written, refused with the remedy $ownbad. A partial overflows in $overflow")
end
remedies()

# How many lines are refused as a user would first write them when no station gives energy back and no phase holds
# whole periods. Every energy is the user's own sum, e = e + V*cos(phase) or g = g + a*beta*gamma*cos(phase).
# usage: julia ... easy.jl LINES
using Random
empty!(ARGS); append!(ARGS, ["Float64", "1", "1", "1"])
src = replace(read(joinpath(@__DIR__, "fuzz.jl"), String), "\nmain()\n" => "\n", "@__DIR__" => repr(@__DIR__), r"const (KIND|ORD|LINES|SEED)[^\n]*\n" => "\n", r"\nnparts = [^\n]*" => "")
KIND, ORD, LINES, SEED, nparts = "Float64", 1, 1, 1, 3
include_string(Main, src)
function easy(n)
    for (k, o) in Iterators.product(("Float64", "Float32"), 1:3), strength in (true, false), crest in (false, true)
        global KIND = k; global ORD = o; global nparts = (3, 5, 3)[o]
        V = k == "Float32" ? Float32 : Float64; m_ = refused = massless = small = smalln = masslessn = 0
        for i in 1:n
            rng = MersenneTwister(77_000_000 + i); p = Base.invokelatest(draw, rng)
            p = merge(p, (; strength, family=:noisy, kind=[], styles=map(s -> merge(s, (; style=:user, rstyle=:user)), p.styles),
                stations=map(s -> merge(s, (; flip=:none, quarter=0, periods=0, size=abs(s.size), offset=crest ? 0.0 : f32(0.05 + rand(rng)))), filter(s -> s.flip === :none, p.stations))))
            m, ideal, sizes = Base.invokelatest(exact, p)
            all(x -> O._primal(strength ? x : x/m) > 1.0005, ideal) || continue
            ws = try Base.invokelatest(walk, first(Base.invokelatest(specs, p, V, m, ideal, sizes))) catch err; err isa ArgumentError || rethrow(); continue end
            all(w -> w.ok, ws) || continue
            bad = !all(w -> w.agree, ws); m_ += 1; refused += bad
            r = maximum(abs, p.mparts)/p.m0; r == 0 && (masslessn += 1; massless += bad); 0 < r < 1 && (smalln += 1; small += bad)
        end
        println("$k order $o by $(strength ? "strength" : "voltage"), $(crest ? "phase seeded around crest" : "phase off crest"): $m_ lines, refused $refused")
        strength || println("    with a plain mass $massless of $masslessn, with a mass seed below the mass itself $small of $smalln")
    end
end
easy(parse(Int, get(ENV, "N", "1000")))

# Which body each fingerprint case compiles to (BEND of every LatticeMagnet inside), so the compare's moved
# arrays can be checked against the rule "every BEND === false case bitwise" (plan step 9d unit SD).
let src = read("/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac45492dca930cfb9/validation/lattice_magnet_fingerprint.jl", String)
    include_string(Main, src[1:first(findfirst("mode = isempty(ARGS)", src)) - 1])
end
bodies(op) = begin
    found = Any[]
    walk(x) = x isa O.LatticeMagnet ? push!(found, typeof(x).parameters[9]) :
              (x isa Tuple || x isa AbstractVector) ? foreach(walk, x) :
              (isstructtype(typeof(x)) && !(x isa Number) && !(x isa Symbol) && !(x isa AbstractString)) ?
              foreach(f -> isdefined(x, f) && walk(getfield(x, f)), fieldnames(typeof(x))) : nothing
    walk(op); unique(found)
end
for (name, f) in cases(Float64)
    b = try bodies(compile_runtime(f())) catch e; ["ERROR"] end
    println("ROUTE\t", name, "\t", join(string.(b), ","))
end
for (k, v) in enumerate(KNOB_B0)
    println("ROUTE\tknob_b0_$(k)\t", v == 0 ? "false" : "true")
    println("ROUTE\tknob_b0_quad_$(k)\t", v == 0 ? "false" : "true")
end
println("ROUTE\twhole_line\t", join(LINE, ","))

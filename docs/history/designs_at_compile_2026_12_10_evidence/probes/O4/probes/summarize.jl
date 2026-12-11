# O4 phase 1: tallies of a scan output (scan.jl): categories per arm under the envX rule (first letter) and
# the envI rule (second), the worst distance per arm, and the instances the full-kick body leaves above 64.
f = ARGS[1]
rows = [l for l in eachline(f) if occursin("Float", l) && occursin(" cat old/fk/zd ", l)]
dead = count(l -> occursin("DEAD", l), eachline(f))
println(f, ": ", length(rows), " instance-precisions measured, ", dead, " DEAD")
cats = [split(match(r"cat old/fk/zd (\S+) (\S+) (\S+)", l).captures |> join, "") for l in rows]
w(l, a) = parse(Float64, match(Regex(" $a \\w+ ([0-9.e+]+)"), l).captures[1])
loc(l, a) = parse(Float64, match(Regex("local.* $a ([0-9.e+]+)"), l).captures[1])
for (i, a) in enumerate(("old", "fk", "zd"))
    c = [m.captures[i] for m in (match(r"cat old/fk/zd (\S+) (\S+) (\S+)", l) for l in rows)]
    ws = [w(l, a) for l in rows]; ls = [loc(l, a) for l in rows]
    println(rpad(a, 4), " envX rule A ", count(x -> x[1] == 'A', c), " B ", count(x -> x[1] == 'B', c),
            " | envI rule a ", count(x -> x[2] == 'a', c), " b ", count(x -> x[2] == 'b', c),
            " | worst ", maximum(ws), " (", strip(rows[argmax(ws)][1:58]), " ", occursin("Float32", rows[argmax(ws)]) ? "F32" : "F64", ")",
            " | local worst ", maximum(ls), " | over 64: ", count(>(64), ws), " | over 128: ", count(>(128), ws))
end
println("instances fk leaves above 64 (label | fk worst | local | envX envI | cats):")
for l in rows
    w(l, "fk") > 64 || continue
    m = match(r"envX (\S+) envI (\S+) cat old/fk/zd (.*?)  ", l)
    println("  ", strip(l[1:66]), " | old ", w(l, "old"), " fk ", w(l, "fk"), " zd ", w(l, "zd"), " | local fk ", loc(l, "fk"), " | envX ", m.captures[1], " envI ", m.captures[2], " | ", m.captures[3])
end

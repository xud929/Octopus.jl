# O4 phase 2: tallies of scan_impl.jl outputs: alive / dead, envX- and envI-rule categories, the worst and the
# instances above 64
for f in ARGS
    lines = collect(eachline(f))
    rows = [l for l in lines if occursin(" new ", l) && occursin(" cat ", l)]
    dead = [l for l in lines if occursin("DEAD", l)]
    w(l) = parse(Float64, match(r" new \w+ ([0-9.e+]+)", l).captures[1])
    c(l) = match(r" cat (\S+)", l).captures[1]
    println(basename(f), ": ", length(rows), " measured, ", length(dead), " DEAD; envX rule A ", count(l -> c(l)[1] == 'A', rows),
            " B ", count(l -> c(l)[1] == 'B', rows), "; envI rule a ", count(l -> c(l)[2] == 'a', rows), " b ", count(l -> c(l)[2] == 'b', rows),
            "; worst ", maximum(w, rows), " (", strip(rows[argmax(w.(rows))][1:66]), ")")
    for l in dead; println("   DEAD ", strip(l[1:70])); end
    for l in rows
        w(l) > 64 || continue
        m = match(r"envX (\S+) envI (\S+) cat (\S+)", l)
        println("   >64 ", strip(l[1:66]), " | ", w(l), " | envX ", m.captures[1], " envI ", m.captures[2], " ", m.captures[3])
    end
end

# jl-U1a --project=. --threads=4 u1a_caseL16.jl <n> <turns> <nst> (unit U1a, 2026-12-11): case L at 16 cells with order-4
# magnets, the CPU arm against its 256-bit reference in the turn-end scale (today's) and the element-boundary scale (the
# adopted metric), its cost: the element-boundary scale's red witness (review lead R-4).
using Octopus, Logging, Printf
const O = Octopus
n, turns, nst = parse(Int, ARGS[1]), parse(Int, ARGS[2]), parse(Int, ARGS[3])
for T in (Float64,)
    line = O._rounding_case_l(T, 16; order=4, nst=nst)
    for sc in (:turn_end, :element_boundary)
        t0 = time()
        r = with_logger(NullLogger()) do
            O._rounding_read("case L 16 cells order 4 nst $(nst)", line, T; turns=turns, arms=:cpu, n=n, scale=sc)
        end
        @printf("%s %s n %d turns %d: %.1f s, %d violations, verified %s\n", T, sc, n, turns, time() - t0, length(r.violations), r.verified)
        foreach(v -> println("   RED ", v), r.violations)
        for row in r.rows
            isnan(row.d_cpu) && continue
            row.d_cpu > 0.25 * row.C_A && @printf("   t %d %s d %.1f ulps (C_A(P) %.1f, envX %s)\n", row.t, row.c, row.d_cpu, row.C_A, row.envX)
        end
        flush(stdout)
    end
end

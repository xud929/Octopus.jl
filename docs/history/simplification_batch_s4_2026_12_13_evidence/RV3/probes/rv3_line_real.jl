# rv3_line_real.jl (reviewer RV3, 2026-12-13): unit D's line floor (8b0be643, `cpu_cuda_line_floor`: a line holding a
# pitched magnet stays judged by G, each coordinate the pitched frame names within max(32 max(envT, 1), its bound as it
# applies)) read on the REAL CUDA arm, no plant: the FODO cell of D's test (two quadrupoles of k1 +-0.36, L 0.5, nst 2,
# pitched p in x and offset 20 um, two 1 m drifts) and the same cell with each drift 4 m (a longer lever from px to x),
# at N particles, 3 turns, both arms (`_rounding_read(...; cuda=...)`). The planted probes (D's test, RV3's
# rv3_plant_line.jl) use the CPU arm's own series as the CUDA arm, so their unplanted run reads zero by construction;
# this reads what a correct device kernel gives. Per pitch: G judged or not, each G violation, the reader's notes on G.
# Usage: julia --project=<tree> --threads=4 rv3_line_real.jl <Float64|Float32> <N>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
P(s) = O._cross_backend_in_precision(s, T)
ok, why = O._contract_backends_available(CUDABackend)
ok || error("no CUDA arm: $(why)")
cuda = O._contract_policy(CUDABackend)
println("# pkgdir ", pkgdir(Octopus), "; ", T, " N ", N, ", CUDA active, threads ", Threads.nthreads())
q(k1, p) = QuadrupoleSpec(L=0.5, k1=k1, nst=2, x_pitch=p, x_offset=2.0e-5)
for (name, Ld) in (("FODO", 1.0), ("FODO, 4 m drifts", 4.0)), p in (0.0, 1.0e-5, 1.0e-4, 1.0e-3, 5.0e-3)
    line = map(P, (q(0.36, p), DriftSpec(L=Ld), q(-0.36, p), DriftSpec(L=Ld)))
    r = with_logger(NullLogger()) do
        O._rounding_read("$(name) pitched $(p)", line, T; turns=3, n=N, cuda=cuda)
    end
    gv = [v for v in r.violations if occursin("CPU against CUDA", v)]
    notj = [x for x in r.named if occursin("G NOT JUDGED", x)]
    cc = Dict{Symbol,Float64}()
    for row in r.rows
        isnan(row.cc) || (cc[row.c] = max(get(cc, row.c, 0.0), row.cc))
    end
    @printf("%-18s pitch %-7g: members %d, G %s, %d G violations, %d other violations; worst CPU-CUDA %s\n", name, p,
            length(r.members), isempty(notj) ? "judged" : "NOT JUDGED", length(gv), length(r.violations) - length(gv),
            join(("$(c) $(round(get(cc, c, NaN); sigdigits=3))" for c in O._COORDINATE_NAMES), ", "))
    foreach(v -> println("    RED ", first(v, 330)), r.violations)
    isempty(notj) || println("    ", first(first(notj), 200))
    foreach(n -> println("    note ", first(n, 260)), filter(n -> occursin("floor", n), r.notes))
    flush(stdout)
end

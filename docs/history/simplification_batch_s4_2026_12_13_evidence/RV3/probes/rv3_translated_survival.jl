# rv3_translated_survival.jl (reviewer RV3, 2026-12-13): unit F7's strong translated quadrupole (L 2.5, k1 2.5, nst 8,
# order 4, offset 0.45 mm in x and y; unit D's item 2) and its neighbours: does the reader's beam survive the turns its
# row is read at? The survival check (`_rounding_survival_turns`, `_lattice_survives`) reads the bare magnet with five
# probes at the point beam's amplitudes, so a misalignment's offset is not in it; here per offset: the derived turns,
# `_lattice_survives` of the bare magnet at 1 to 3 turns, the CPU arm's beam (the reader's `_contract_default_initial_rep`
# at N = 400 and 2000) tracked by the misaligned element through `TrackingTask`, its lost particles and its largest
# |x|, |y| per turn, and the reader's verdict reasons (`_rounding_verdict`, CPU arm, N = 400, the suite's N).
# Usage: julia --project=. --threads=4 rv3_translated_survival.jl <Float64|Float32>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
P(s) = O._cross_backend_in_precision(s, T)
println("# ", T, ", tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end))
for (L, k1, n) in ((2.5, 2.5, 8), (2.0, 2.5, 8), (3.0, 1.5, 8)), d in (1.0e-4, 2.5e-4, 3.5e-4, 4.5e-4, 6.0e-4)
    el = P(QuadrupoleSpec(L=L, k1=k1, nst=n, integrator_order=4, x_offset=d, y_offset=d))
    turns = O._rounding_survival_turns(el)
    mag = only(O._rounding_magnets(O._rounding_compiled_ops(el)))
    surv = [O._lattice_survives(mag, t) for t in 1:3]
    parts = String[]
    for N in (400, 2000)
        rep = O._contract_default_initial_rep(N, T)
        r = O._rounding_host(rep)
        task = TrackingTask((el,); policy=CPUThreadsExecutionPolicy(), loss_report=false)
        s = String[]
        for t in 1:3
            execute!(task, r; turns=1)
            alive = O._rounding_alive(r)
            mx = O._rounding_maxabs(r)
            push!(s, @sprintf("t%d alive %d max|x| %.3g max|y| %.3g", t, alive, mx[1], mx[3]))
        end
        push!(parts, "N $(N): " * join(s, "; "))
    end
    rd = with_logger(NullLogger()) do
        O._rounding_read("q", el, T; turns=max(turns, 1), arms=:cpu, n=400, witness=true)
    end
    v = O._rounding_verdict(rd; row_turns=turns)
    @printf("quadrupole L %g k1 %g nst %d offset %.2g mm: derived turns %d, bare-magnet survival %.3g / %.3g / %.3g (threshold %g)\n",
            L, k1, n, d * 1e3, turns, surv..., O._LATTICE_SURVIVAL_THRESHOLD)
    foreach(p -> println("    ", p), parts)
    println("    reader N 400 at its ", turns, " turns: ", v.green ? "green" : "RED", " ", join((first(x, 160) for x in v.reasons), " | "))
    flush(stdout)
end

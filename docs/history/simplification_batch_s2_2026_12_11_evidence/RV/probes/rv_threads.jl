# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=<1|4> rv_threads.jl (reviewer RV, 2026-12-12): the rounding
# reader's thread-count invariance (the matrix's concurrency row: the element-boundary scale's per-op reduction on the
# CPU route's worker tasks, the draw seam's scope, MPFR's caches under `_with_exact_reference`). The CPU arm alone
# (no GPU), 400 particles, the row's turns, on instances that draw (radiation, white noise), carry a turn table, run
# 256-bit w(z) (strong beams), hold particle tunes, a phase-space reset, a long line (case L at 8 cells), the composed
# line, and one declared witness read with its envX (`witness = true`). Per instance the hash of every number the reader
# returns (per turn and coordinate: the scale, P, C_A, the CPU arm's distance from exact, envX) and its verdict; the
# digests of a run at one thread and one at four are compared by `diff`.
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
want = ["class point: lumped_radiation", "radiation damping in maps", "radiation exciting in maps", "rf modulated",
        "crab modulated", "linear6d particle tunes", "class point: gaussian_strong_beam", "strong beam elliptic",
        "class point: phase_space_reset", "the backend-consistency script's composed line", "lattice cell TBA+sext",
        "backlog: case L, BBSCL ring at 8 cells (81 elements)", "drift-kick body under Forest-Ruth with a skew gradient k1s 1, 0.1 rad per step"]
for T in (Float64, Float32)
    inst = with_logger(() -> O._rounding_instances(T), NullLogger())
    for label in want
        r = only(x for x in inst if x.label == label)
        witness = startswith(label, "drift-kick body under Forest-Ruth")
        res = with_logger(NullLogger()) do
            O._rounding_read(r.label, r.element, T; turns=max(r.turns, 1), arms=:cpu, runtime_label=r.runtime_label, n=400,
                             witness=witness)
        end
        nums = [(row.t, row.c, row.scale, row.P, row.C_A, row.d_cpu, row.envX) for row in res.rows]
        @printf("%-8s %-80s verified %-5s violations %d named %d rows %d hash %016x%s\n", T, label, res.verified,
                length(res.violations), length(res.named), length(nums), hash(string(nums)),
                witness ? @sprintf(" witness %.6g", res.witness.ratio) : "")
        flush(stdout)
    end
end

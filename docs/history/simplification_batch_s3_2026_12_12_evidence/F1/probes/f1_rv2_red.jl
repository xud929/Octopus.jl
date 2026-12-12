# numactl --cpunodebind=0 --membind=0 jl-F1 --project=<tree> --threads=4 f1_rv2_red.jl (unit F1, 2026-12-12; lead RV-2): the
# red-witness testset's (8) as a probe, run on the base tree df4f7f0 (exported) and on F1's tree: the reader on a thin
# kick px -= k x^3 whose 256-bit run reads x through Float64 (a data path narrowed in code), and on its genuine twin,
# Float64, the CPU arm, 400 particles, one turn. On the base the narrowed kick verifies (the nudge of every input
# together cannot see it); on F1's tree it reads red by name. A test op is not a registered kind, so the reference takes
# the scalar plan and the reader also names the element-boundary scale not recorded op by op: that sentence is printed
# and is not the point.
using Octopus, Logging
const O = Octopus
const TREE = try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "exported tree at $(pkgdir(Octopus))" end
println("# tree $(TREE), threads $(Threads.nthreads())")
struct RoundingNudgeKick{K,N} <: Octopus.AbstractTrackOp
    k::K
end
RoundingNudgeKick{K}(k; narrowed::Bool=false) where {K} = RoundingNudgeKick{K,narrowed}(K(k))
@inline function (op::RoundingNudgeKick{K,N})(x, px, y, py, z, pz) where {K,N}
    xs = N ? oftype(x, Float64(x)) : x
    return (x, px - op.k * xs * xs * xs, y, py, z, pz)
end
for narrowed in (false, true)
    # the verification alone (the function both trees hold): the reference's checks on the kick's own 256-bit run
    v = O._with_exact_reference(Float64) do
        setprecision(BigFloat, 256) do
            O._verify_exact_reference(RoundingNudgeKick{BigFloat}(2.0e7; narrowed=narrowed), O._contract_default_initial_rep(400, Float64), 1,
                                      () -> RoundingNudgeKick{BigFloat}(2.0e7; narrowed=narrowed))
        end
    end
    println("narrowed = $(narrowed): _verify_exact_reference: ", v === nothing ? "verified" : v)
    r = with_logger(NullLogger()) do
        O._rounding_read("a thin kick, narrowed = $(narrowed)", RoundingNudgeKick{Float64}(2.0e7; narrowed=narrowed), Float64;
                         turns=1, arms=:cpu, exact_build=() -> RoundingNudgeKick{BigFloat}(2.0e7; narrowed=narrowed))
    end
    println("narrowed = $(narrowed): verified $(r.verified)")
    hasproperty(r, :reference_check) && println("  CHECK ", r.reference_check)
    foreach(v -> println("  RED ", v), r.violations)
end

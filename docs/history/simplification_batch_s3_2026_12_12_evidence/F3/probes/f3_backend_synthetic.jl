# Unit F3 (2026-12-12), lead RV-16: the backend-consistency script's per-instance arm handed a synthetic instance
# whose G comes back NOT JUDGED for a reason other than a declared member. The instance set is cut to its first two
# rows plus, in Float32, the synthetic one (an aperture of 1e-12 m half-widths, which kills every particle on both
# arms: G's "no particle is finite on both arms"), through more specific methods of `_rounding_instances` for Float64
# and Float32 that call the original (`invoke`); then the script runs whole. In Float32 because the script's Float64
# arm also reads the stated atol/rtol, which a beam lost whole fails by accident (out/f3_backend_synthetic_base_f64row.out:
# the base's script stops there on "beyond the stated tolerance"), while its Float32 arm reads G alone. On the base the script passes the synthetic row,
# printed and counted as NOT JUDGED; with the fix it fails naming it. CUDA must be visible (the per-instance G arm is
# the CPU/GPU one). Run from the repository root:
#   OCTOPUS_RUN_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=suite numactl --cpunodebind=1 --membind=1 jl-F3 --project=. --threads=4 <this file>
using Octopus
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`)) (+ the working tree), threads $(Threads.nthreads())")
const SYNTHETIC = "synthetic: an aperture of 1e-12 m that kills every particle (unit F3's red witness of RV-16)"
for T in (Float64, Float32)
    @eval function O._rounding_instances(::Type{$T}; labels=nothing)
        rows = invoke(O._rounding_instances, Tuple{Type{<:Union{Float32,Float64}}}, $T)
        kill = O._cross_backend_in_precision(ApertureSpec(shape=:rectangle, x_limit=1.0e-12, y_limit=1.0e-12), $T)
        $T === Float64 && return rows[1:2]
        return vcat(rows[1:2], [(label=SYNTHETIC, element=kill, turns=1, arms=:both, runtime_label=nothing, aperture=true)])
    end
end
println("# the set cut to: ", join((r.label for r in O._rounding_instances(Float64)), " | "))
# F3_SCRIPT names another copy of the script (the base's, for the red run)
script = get(ENV, "F3_SCRIPT", joinpath(pkgdir(Octopus), "validation", "tracking_backend_consistency.jl"))
println("# the script: ", script)
include(script)

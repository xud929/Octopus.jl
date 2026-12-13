# rv4_girder_decl.jl (reviewer RV4, 2026-12-13): why a misaligned curved girder's rounding verdict differs between two
# trees. For the curved girder of `rv4_read.jl` (`girder`: SBend 1 m 0.05 rad, drift 0.5 m, SBend 1.5 m 0.1 rad, pitched
# in x and y) at a few pitches, both precisions: the compiled op's type, its pitch sine, `_survival_magnet`, the survival
# check `_lattice_survives_declared` at 3 turns, `_declared_class(op)` (each cause, its coordinates and bounds) and the
# reader's member walk `_rounding_declared_members` (what `rv4_read.jl`'s "declared: members n" counts).
# Usage: jl --project=<tree> rv4_girder_decl.jl
using Octopus, Printf
const O = Octopus
tree = try readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) catch; "?" end
println("# rv4_girder_decl.jl on $(pkgdir(Octopus)) at $(tree)")
girder(kw) = BeamLine("G", SBendSpec(L=1.0, angle=0.05, nst=4), DriftSpec(L=0.5), SBendSpec(L=1.5, angle=0.1, nst=4); kw...)
for T in (Float64, Float32), p in (1.0e-8, 1.0e-6, 2.9e-5, 4.0e-5), conv in (:bmad, :madx)
    el = O._cross_backend_in_precision(girder((x_pitch=p, y_pitch=p, misalign_convention=conv)), T)
    ops = O._rounding_compiled_ops(el)
    op = only(ops)
    sm = O._survival_magnet(op)
    surv = try O._lattice_survives_declared(op, 3) catch err; "threw $(typeof(err))" end
    d = O._declared_class(op)
    causes = d === nothing ? "none" : join(("$(c.regime) $(c.coordinates) exact $(c.exact_bound)" for c in O._declared_causes(d)), " || ")
    mem = O._rounding_declared_members(ops, T; turns=3)
    @printf("%-8s pitch %-7.3g %-5s op %s; sine %.4g; survival magnet %s; survives(3) %s; members %d; declared: %s\n", T, p, conv,
            nameof(typeof(op)), Float64(O._frame_pitch_sine(op)), sm === nothing ? "nothing" : nameof(typeof(sm)), surv, length(mem), causes)
end

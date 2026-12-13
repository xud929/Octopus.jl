# numactl --cpunodebind=1 --membind=1 jl-F --project=<tree> --threads=4 f_frames.jl
# (unit F, the faces' offset and Horner loop session, 2026-12-13): the compiled misalignment frames' offsets
# (`MisalignedElement`'s oin and oout) against the 256-bit frames of the same instance (`_cross_backend_in_precision(el,
# BigFloat)`: every parameter rounded through T and widened), on straight magnets pitched about their centre (both
# conventions, a roll, MAD-X's ref_tilt route, a z offset), curved bodies and misaligned beam lines. Printed per
# instance, for each offset component: the error in ulps of the exact component's own magnitude (`ulp_own`), and, for z,
# in ulps of L p^2 (`ulp_Lp2`, the brief's criterion: a few). The last column is the on-axis particle's z after one
# pass (all coordinates 0, the T op against the BigFloat op), in ulps of the default beam's z scale (unit P's probe).
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
misaligned(el) = (op = only(O._rounding_compiled_ops(el));
                  op isa MisalignedElement ? op : hasproperty(op, :inner) && op.inner isa MisalignedElement ? op.inner : nothing)
function onaxis_z(op, ::Type{R}) where {R}
    r = Phase6DRep(R[0], R[0], R[0], R[0], R[0], R[0])
    O.track!(r, (op,), 1)
    return r.z[1]
end
ulps(e, ref, ::Type{T}) where {T} = iszero(ref) ? (iszero(e) ? 0.0 : Inf) : Float64(abs(e) / eps(T(abs(ref))))
function report(lab, el, ::Type{T}, L, p, zs) where {T}
    op = misaligned(el); opb = misaligned(O._cross_backend_in_precision(el, BigFloat))
    op === nothing && return println(lab, " ", T, " p ", p, ": compiles to no misaligned frame")
    cols = String[]
    worst_z_own = 0.0; worst_z_lp2 = 0.0
    for (nm, a, b) in (("in", op.oin, opb.oin), ("out", op.oout, opb.oout))
        for k in 1:3
            e = BigFloat(a[k]) - b[k]
            u = ulps(e, b[k], T)
            push!(cols, @sprintf("%s%d %8.3g", nm, k, u))
            if k == 3
                worst_z_own = max(worst_z_own, u)
                lp2 = Float64(abs(e) / eps(T(L * p^2)))
                worst_z_lp2 = max(worst_z_lp2, lp2)
            end
        end
    end
    zt = onaxis_z(op, T); zb = onaxis_z(opb, BigFloat)
    @printf("%-58s %-7s p %-9.3g | z ulp_own %9.3g ulp_Lp2 %9.3g | %s | on-axis z %8.1f ulps of z's scale | z_in %-11.4g z_out %-11.4g\n",
            lab, T, p, worst_z_own, worst_z_lp2, join(cols, " "), Float64(BigFloat(zt) - zb) / eps(T(zs)),
            Float64(op.oin[3]), Float64(op.oout[3]))
end
pitches = (1.0e-8, 1.0e-7, 1.0e-6, 1.0e-5, 2.0e-5, 3.0e-5, 4.0e-5, 6.0e-5, 1.0e-4, 3.0e-4, 1.0e-3, 1.0e-2 * (1 - 1.0e-4))
for T in (Float64, Float32)
    zs = O._rounding_maxabs(O._contract_default_initial_rep(400, T))[5]
    println("# ", T, ": the default beam's z scale ", zs)
    P(s) = O._cross_backend_in_precision(s, T)
    for L in (0.2, 1.0, 3.0, 10.0, 20.0, 30.0), conv in (:bmad, :madx), p in pitches
        report("quad L $L $conv pitch x", P(QuadrupoleSpec(L=L, k1=0.05, nst=4, x_pitch=p, misalign_convention=conv)), T, L, p, zs)
        report("quad L $L $conv pitch y", P(QuadrupoleSpec(L=L, k1=0.05, nst=4, y_pitch=p, misalign_convention=conv)), T, L, p, zs)
        report("quad L $L $conv pitch x and y", P(QuadrupoleSpec(L=L, k1=0.05, nst=4, x_pitch=p, y_pitch=p, misalign_convention=conv)), T, L, p, zs)
        report("quad L $L $conv pitch x and y, tilt 0.02", P(QuadrupoleSpec(L=L, k1=0.05, nst=4, x_pitch=p, y_pitch=-p, tilt=0.02,
                                                                          misalign_convention=conv)), T, L, p, zs)
    end
    for L in (1.0, 3.0, 10.0), p in pitches
        report("quad L $L madx ref_tilt 0.3 pitch x and y", P(QuadrupoleSpec(L=L, k1=0.05, nst=4, x_pitch=p, y_pitch=p, ref_tilt=0.3,
                                                                           misalign_convention=:madx)), T, L, p, zs)
        report("quad L $L bmad z_offset 1e-4 pitch x", P(QuadrupoleSpec(L=L, k1=0.05, nst=4, x_pitch=p, z_offset=1.0e-4)), T, L, p, zs)
    end
    # curved bodies and misaligned beam lines: the same columns (ulp_Lp2 has no meaning at p = 0)
    for L in (1.0, 3.0), p in (0.0, 1.0e-7, 1.0e-5, 1.0e-3), conv in (:bmad, :madx)
        report("sbend L $L 0.3 rad $conv pitch y", P(SBendSpec(L=L, angle=0.3, nst=4, y_pitch=p, misalign_convention=conv)), T, L, max(p, 1e-8), zs)
        report("sbend L $L 0.3 rad $conv offset 1e-7 pitch y", P(SBendSpec(L=L, angle=0.3, nst=4, x_offset=1.0e-7, y_pitch=p,
                                                                           misalign_convention=conv)), T, L, max(p, 1e-8), zs)
    end
    for p in (1.0e-7, 1.0e-5, 1.0e-3), conv in (:bmad, :madx)
        report("line drift 0.5 + quad 0.4, $conv pitch x and y", P(BeamLine("G", DriftSpec(L=0.5), QuadrupoleSpec(L=0.4, k1=1.7, nst=2);
                                                                            x_pitch=p, y_pitch=p, misalign_convention=conv)), T, 0.9, p, zs)
        report("line drift 0.5 + sbend 1 m 0.1 rad, $conv pitch y", P(BeamLine("G", DriftSpec(L=0.5), SBendSpec(L=1.0, angle=0.1, nst=4);
                                                                               y_pitch=p, misalign_convention=conv)), T, 1.5, p, zs)
    end
end

# numactl --cpunodebind=0 --membind=0 jl-P --project=<tree> --threads=4 p_zoffset.jl
# (unit P, the rounding simplification batch's fourth session, 2026-12-13): the pitched frame's z B below a pitch sine of
# 2^-14 (Float64 z beyond X at every pitch on long magnets, units F7 and RV3) is the frame's longitudinal face offset
# rounded at compile. For a straight magnet pitched about its centre, o_in[3] = L/2 - (L/2) cos p (and o_out[3] alike) is
# formed as the difference of two numbers near L/2, so it carries up to an ulp of L/2 whatever the pitch, while its value
# is L p^2 / 4; the frame change moves z by about that offset (`_frame_change`: z - ds (1 + pz) / qz), the same for every
# particle, each pass. Printed per magnet and pitch: the face offsets in T and their 256-bit values (the reference's
# frames, the T parameters widened), their error in m, and the z an on-axis particle (all coordinates 0) carries after one
# pass in T against 256 bits, in ulps of the default beam's z scale (`_rounding_maxabs`, the reader's turn-end scale).
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
for T in (Float64, Float32)
    base = O._contract_default_initial_rep(400, T)
    zs = O._rounding_maxabs(base)[5]
    @printf("# %s: the default beam's z scale %.4g, one ulp of it %.4g m\n", T, zs, eps(T(zs)))
    for (lab, f) in (("quadrupole L 3 k1 0.5, x and y", p -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=p, y_pitch=p)),
                     ("quadrupole L 0.4 k1 0.8, y", p -> QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=p)),
                     ("sextupole L 2 k2 6, x", p -> SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=p))),
        p in (1.0e-8, 1.0e-7, 1.0e-6, 5.0e-6, 1.0e-5, 5.0e-5, 7.0e-5, 1.0e-4, 1.0e-3, 1.0e-2 * (1 - 1.0e-4))
        el = O._cross_backend_in_precision(f(p), T)
        op = only(O._rounding_compiled_ops(el))
        opb = only(O._rounding_compiled_ops(O._cross_backend_in_precision(el, BigFloat)))
        ein = Float64(BigFloat(op.oin[3]) - opb.oin[3]); eout = Float64(BigFloat(op.oout[3]) - opb.oout[3])
        one_pass(o, R) = (r = Phase6DRep(R[0], R[0], R[0], R[0], R[0], R[0]); Octopus.track!(r, (o,), 1); r.z[1])
        zt = one_pass(op, T); zb = one_pass(opb, BigFloat)
        @printf("%-34s p %-9.3g o_in[3] %-11.4g (256-bit %-11.4g, err %9.3g m)  o_out[3] err %9.3g m  on-axis z after a pass: %9.3g m, %8.1f ulps of z's scale\n",
                lab * " " * string(T), p, Float64(op.oin[3]), Float64(opb.oin[3]), ein, eout, Float64(zt - zb), Float64(zt - zb) / eps(T(zs)))
    end
end

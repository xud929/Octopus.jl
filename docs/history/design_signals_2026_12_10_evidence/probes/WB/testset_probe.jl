using Octopus, Test
# probe twin of the testset
let _t = "A weak bend's z is near its 256-bit result: the path-length excess from the in-plane chord (plan step 9b unit WB)"
    # The rounding triage of 2026-12-08 (category B, `docs/todo.md` row "The weak bend's z"): `_lattice_bend`
    # formed its path-length excess as E_d - dphi/b0 + pz Δ, dividing the departure angle's O(eps px) rounding
    # by b0, so a weak bend's z lost digits as 1/b0, CPU and CUDA alike (no backend comparison could see it):
    # SBendSpec(L = 0.5, angle = a), 2000 particles, 3 turns, z from its 256-bit result in ulps of z's scale,
    # 282 / 149 (Float64 / Float32) at 1e-5, 45817 / 14595 at 1e-7, 2.69e6 / 8.06e5 at 1e-9; the curved-drift
    # branch (|b0| <= |h|/2) kept `(1 + pz) Δ - L` and its eps(L), 166 ulps at h = 2e-5, b0 = 0.9e-5 (one body
    # step, unit WB's kernel probe). Plan step 9b (unit WB) forms the excess from the in-plane chord, the arc
    # being its chord times (theta/2)/sin(theta/2) with theta = b0 Δ, so b0 enters only through theta.
    # Here: each magnet's Float64 and Float32 result on the point's beam (its first 400 particles, inputs
    # rounded to the precision first), one pass, against its own 256-bit evaluation (the precision's magnet
    # widened exactly to BigFloat), in ulps of each coordinate's scale, on the CPU and (where a device is
    # present) on CUDA. Measured on the tree of the change (unit WB's report, CPU and CUDA alike): z at most 3.8
    # ulps (the departure form at h = 0.3, b0 = 0.16, Float32) and every coordinate at most 6.8 (px of the order-4
    # combined-function bend, Float32) on every case but the strong frame-arc one (h = 0.3, b0 = 0.14, L = 2:
    # z 10.4, x's own rounding carried into the chord); on the base tree z read 178.6 (1e-5 rad), 14971 (1e-7),
    # and beyond in Float64. Bounds four times the measurement, rounded up to a power of two: (16, 32), (64, 64).
    O = Octopus
    near = (16, 32)                     # z, every coordinate
    cases = (("sector bend 1e-3 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-3)),
             ("sector bend 1e-5 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-5)),
             ("sector bend 1e-7 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-7)),
             ("sector bend 1e-9 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-9)),
             ("sector bend 1e-12 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-12)),
             ("sector bend 0.1 rad, L 0.5", SBendSpec(L=0.5, angle=0.1)),
             ("sector bend 1e-5 rad, L 2", SBendSpec(L=2.0, angle=1.0e-5)),
             ("sector bend 1e-9 rad, L 2", SBendSpec(L=2.0, angle=1.0e-9)),
             ("sector bend 0.1 rad, L 2", SBendSpec(L=2.0, angle=0.1)),
             ("sector bend 1e-7 rad, L 2, nst 4", SBendSpec(L=2.0, angle=1.0e-7, nst=4)),
             ("sector bend 1e-7 rad, pole faces 0.1", SBendSpec(L=0.5, angle=1.0e-7, e1=0.1, e2=0.1)),
             ("straight-frame bend, b0 2e-9", SBendSpec(L=0.5, h=0.0, b0=2.0e-9)),
             ("straight-frame bend, b0 0.1, L 2", SBendSpec(L=2.0, h=0.0, b0=0.1)),
             ("curved frame h 2e-5, b0 1.1e-5 (the departure form)", SBendSpec(L=0.5, h=2.0e-5, b0=1.1e-5)),
             ("curved frame h 2e-5, b0 0.9e-5 (the frame-arc form)", SBendSpec(L=0.5, h=2.0e-5, b0=0.9e-5)),
             ("curved frame h 2e-5, b0 4e-5 (b0 = 2h)", SBendSpec(L=0.5, h=2.0e-5, b0=4.0e-5)),
             ("curved frame h 0.3, b0 0.16 (the departure form)", SBendSpec(L=2.0, h=0.3, b0=0.16)),
             ("curved frame h 0.3, b0 0.14 (the frame-arc form)", SBendSpec(L=2.0, h=0.3, b0=0.14), (64, 64)),
             # an order-4 body runs some of its steps backwards (L < 0): the chords are signed with the step
             ("combined-function bend 1e-7 rad, order 4", SBendSpec(L=1.0, angle=1.0e-7, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4)),
             ("combined-function bend 0.1 rad, order 4", SBendSpec(L=1.0, angle=0.1, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4)),
             ("quadrupole with b0 2e-9, order 4", QuadrupoleSpec(L=0.4, k1=1.7, b0=2.0e-9, nst=2, integrator_order=4)))
    setprecision(BigFloat, 256) do
        npart = 400
        base = O._contract_default_initial_rep(npart, Float64)
        names = (:x, :px, :y, :py, :z, :pz)
        inputs(T) = [Tuple(T(getfield(base, k)[i]) for k in names) for i in 1:npart]
        # the distance of `out[i][k]` from the 256-bit `ref[i][k]`, ulps of coordinate k's scale in T
        function far(out, ref, ::Type{T}) where {T}
            d = zeros(6)
            for k in 1:6
                scale = maximum(i -> abs(Float64(ref[i][k])), 1:npart)
                e = maximum(i -> abs(BigFloat(out[i][k]) - ref[i][k]), 1:npart)
                d[k] = scale == 0 ? Float64(e) : Float64(e / BigFloat(eps(T(scale))))
            end
            return d
        end
        device = O._HAS_CUDA && O.CUDA.functional()
        for case in cases
            label, spec = case[1], case[2]
            zb, ab = length(case) == 3 ? case[3] : near
            for T in (Float64, Float32)
                specT = O._cross_backend_in_precision(spec, T)
                opT = compile_runtime(specT)
                # the 256-bit magnet of the SAME instance: the T spec widened exactly (the triage's reference)
                opB = O._lattice_magnet(O._cross_backend_in_precision(specT, BigFloat), Symplectic6DMap(), BigFloat)
                vin = inputs(T)
                ref = [opB(BigFloat.(v)...) for v in vin]
                cpu = far([opT(v...) for v in vin], ref, T)
                println(rpad(label, 56), " ", T, " CPU  z ", round(cpu[5]; sigdigits=3), "  all ", round(maximum(cpu); sigdigits=3), " ", names[argmax(cpu)])
                if device
                    rep = O._contract_rep_for_backend(Phase6DRep((T[v[k] for v in vin] for k in 1:6)...), CUDABackend)
                    track!(rep, (opT,), 1; policy=CUDAExecutionPolicy())
                    host = [Array(a) for a in coordinate_arrays(rep)]
                    dev = far([Tuple(host[k][i] for k in 1:6) for i in 1:npart], ref, T)
                    println(rpad(label, 56), " ", T, " CUDA z ", round(dev[5]; sigdigits=3), "  all ", round(maximum(dev); sigdigits=3), " ", names[argmax(dev)])
                end
            end
        end
        # The b0 -> 0 seam: `_body_step` sends b0 = 0 to the drift, so a bend of b0 = 1e-12 and the drift of the
        # same frame must agree up to the exact O(b0) difference. z's jump minus the exact jump, in ulps of z's
        # scale (unit WB's probe, 2000 particles): base 3.3e9 (h = 0), 171 (h = 2e-5), 267 (h = 0.18, L = 1.1)
        # in Float64; on the tree of the change 0.93 / 0.85 / 7.4 (Float32 0 / 0 / 7.0): bounds 4 and 32.
        for T in (Float64, Float32), (h, L, bound) in ((0.0, 0.5, 4), (2.0e-5, 0.5, 4), (0.18, 1.1, 32))
            h, L, b0 = T(h), T(L), T(1.0e-12)
            drift(hh, LL, v) = iszero(hh) ? O._lattice_drift(Val(false), hh, LL, v...) : O._lattice_drift(Val(true), hh, LL, v...)
            worst = 0.0; scale = 0.0
            for v in inputs(T)
                vb = BigFloat.(v)
                rb = O._lattice_bend(big(h), big(b0), big(L), vb...)
                exact = rb[5] - drift(big(h), big(L), vb)[5]
                got = BigFloat(O._lattice_bend(h, b0, L, v...)[5]) - BigFloat(drift(h, L, v)[5])
                worst = max(worst, Float64(abs(got - exact))); scale = max(scale, Float64(abs(rb[5])))
            end
            println("seam h $(h) L $(L) $(T): ", worst / eps(T(scale)))
        end
    end
end

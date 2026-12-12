# U5 copy of s1 evidence U2/probes/u2_pins.jl (2026-12-11), unchanged below this line: the three 256-bit pins re-read on the base and on the tree of U5.
# U2: the three 256-bit pins that widen a Float32 instance (test/suite/elements_tracking.jl, "The drift-kick body is
# near its 256-bit result ...", "The drift-kick body under the Forest-Ruth integrator is near its 256-bit result ...",
# the weak-bend testset "... z ... near exact"), their numbers re-read: each case, precision and arm, ulps of scale
# from the 256-bit reference `_cross_backend_in_precision(specT, BigFloat)` (the literal problem on the base, the
# T problem on U2's tree), computed exactly as the testsets compute them. Usage: jl-U2 --project=<tree> u2_pins.jl
using Octopus
const O = Octopus
gpu = O._HAS_CUDA && O.CUDA.functional()
println("tree ", pathof(Octopus), " gpu ", gpu)
dk = (("the triage's instance: angle 0.1, nst 4, faces 0.05, fint",
       SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
      ("nst 1, no fringe", SBendSpec(L=1.0, angle=0.1, nst=1, bend_model=:drift_kick, bend_fringe=false)),
      ("integrator order 4, nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
      ("angle 1.0 in one step", SBendSpec(L=1.0, angle=1.0, nst=1, bend_model=:drift_kick, bend_fringe=false)),
      ("combined function, k1 0.3 (the curved potential)", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick)),
      ("a curved multipole's K0 at the route's edge h/2", MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4)))
dk4 = (("k1 0.3, nst 3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick)),
       ("k1 1.0, nst 3", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
       ("k1 1.0, nst 2", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=2, integrator_order=4, bend_model=:drift_kick)),
       ("a pure dipole, 0.6 rad per step", SBendSpec(L=1.0, angle=1.2, nst=2, integrator_order=4, bend_model=:drift_kick)),
       ("k1 3, nst 6, 1.2 rad per pass", SBendSpec(L=1.0, angle=1.2, k1=3.0, nst=6, integrator_order=4, bend_model=:drift_kick)),
       ("a curved multipole kn (0.1, 1, 5)", MultipoleSpec(L=1.0, h=0.1, kn=(0.1, 1.0, 5.0), nst=3, integrator_order=4)))
function measure_dk(tag, cases)
    setprecision(BigFloat, 256) do
        npart = 400
        for (label, spec) in cases, T in (Float64, Float32)
            specT = O._cross_backend_in_precision(spec, T)
            op = compile_runtime(specT)
            opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
            base = O._contract_default_initial_rep(npart, T)
            arrays = coordinate_arrays(base)
            ref = [opB((BigFloat(a[i]) for a in arrays)...) for i in 1:npart]
            arms = Pair{String,Any}["CPU" => [op((a[i] for a in arrays)...) for i in 1:npart]]
            if gpu
                dev = O._contract_rep_for_backend(base, CUDABackend)
                track!(dev, (op,), 1; policy=CUDAExecutionPolicy())
                host = [Array(a) for a in coordinate_arrays(dev)]
                push!(arms, "CUDA" => [Tuple(host[k][i] for k in 1:6) for i in 1:npart])
            end
            for (arm, v) in arms
                ulps = maximum(1:6) do k
                    scale = maximum(i -> abs(Float64(ref[i][k])), 1:npart)
                    d = maximum(i -> abs(BigFloat(v[i][k]) - ref[i][k]), 1:npart)
                    scale == 0 ? Float64(d) : Float64(d / BigFloat(eps(T(scale))))
                end
                println("PIN | ", tag, " | ", label, " | ", T, " | ", arm, " | ", round(ulps; sigdigits=3))
            end
        end
    end
end
measure_dk("dk", dk)
measure_dk("dk4", dk4)
wb = (("sector bend 1e-3 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-3)),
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
      ("curved frame h 0.3, b0 0.14 (the frame-arc form)", SBendSpec(L=2.0, h=0.3, b0=0.14)),
      ("combined-function bend 1e-7 rad, order 4", SBendSpec(L=1.0, angle=1.0e-7, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4)),
      ("combined-function bend 0.1 rad, order 4", SBendSpec(L=1.0, angle=0.1, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4)),
      ("quadrupole with b0 2e-9, order 4", QuadrupoleSpec(L=0.4, k1=1.7, b0=2.0e-9, nst=2, integrator_order=4)),
      ("quadrupole with b0 0.01, order 4 (R1-3)", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)),
      ("sextupole with b0 -0.02, order 4 (R1-3)", SextupoleSpec(L=0.3, k2=5.0, b0=-0.02, nst=3, integrator_order=4)))
setprecision(BigFloat, 256) do
    npart = 400
    base = O._contract_default_initial_rep(npart, Float64)
    names = (:x, :px, :y, :py, :z, :pz)
    inputs(T) = [Tuple(T(getfield(base, k)[i]) for k in names) for i in 1:npart]
    function far(out, ref, ::Type{T}) where {T}
        d = zeros(6)
        for k in 1:6
            scale = maximum(i -> abs(Float64(ref[i][k])), 1:npart)
            e = maximum(i -> abs(BigFloat(out[i][k]) - ref[i][k]), 1:npart)
            d[k] = scale == 0 ? Float64(e) : Float64(e / BigFloat(eps(T(scale))))
        end
        return d
    end
    for (label, spec) in wb, T in (Float64, Float32)
        specT = O._cross_backend_in_precision(spec, T)
        opT = compile_runtime(specT)
        opB = O._lattice_magnet(O._cross_backend_in_precision(specT, BigFloat), Symplectic6DMap(), BigFloat)
        vin = inputs(T)
        ref = [opB(BigFloat.(v)...) for v in vin]
        cpu = far([opT(v...) for v in vin], ref, T)
        println("PIN | wb | ", label, " | ", T, " | CPU | z ", round(cpu[5]; sigdigits=3), " worst ", round(maximum(cpu); sigdigits=3))
        if gpu
            rep = O._contract_rep_for_backend(Phase6DRep((T[v[k] for v in vin] for k in 1:6)...), CUDABackend)
            track!(rep, (opT,), 1; policy=CUDAExecutionPolicy())
            host = [Array(a) for a in coordinate_arrays(rep)]
            dev = far([Tuple(host[k][i] for k in 1:6) for i in 1:npart], ref, T)
            println("PIN | wb | ", label, " | ", T, " | CUDA | z ", round(dev[5]; sigdigits=3), " worst ", round(maximum(dev); sigdigits=3))
        end
    end
end
println("DONE")

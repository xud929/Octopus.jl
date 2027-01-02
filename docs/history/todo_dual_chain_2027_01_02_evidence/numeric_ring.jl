# Bitwise record of the programmed ring, the live station exit and the collision energy behind a station.
using Octopus
const O = Octopus
const cpu = CPUThreadsExecutionPolicy(threads=4)
hex(x) = string(reinterpret(x isa Float32 ? UInt32 : UInt64, x), base=16)
bits(beams...) = join((hex(x) for b in beams for a in coordinate_arrays(b.rep) for x in Array(a)), " ") * " E0 " * join((hex(b.reference.E0) for b in beams), " ")
function record(f, label)
    out = try f() catch err; string(typeof(err), ": ", sprint(showerror, err)) end
    println(label, " => ", replace(out, "\n" => " ")); flush(stdout)
end
mkbeam(T, ref, n, id) = Beam(n, cpu, T; reference=ref, npart=1e10, emit=(1e-8, 1e-8, 1e-4), rng_id=id)
e = @knob dcnum.energy = TurnProgram([2.5e9, 2.6e9, 2.7e9, 2.8e9])
ref = ReferenceParticle(:proton; E0=e)
entry = ReferenceParticle(:proton; E0=2.5e9)
ge = entry.gamma0
for T in (Float64, Float32)
    g = GaussianStrongBeamSpec{T}(; charge=-1, npart=1e9, beta=(1., 1.), sigma=(1e-3, 1e-3), ns=1, sigz=.01)
    h = ThinRFCavitySpec{T}(; harmon=7, voltage=1e4)
    a = ThinAcceleratingCavitySpec{T}(1e9; voltage=6e7 + 1e7*TURN, L=.5)
    b = ThinAcceleratingCavitySpec{T}(1e9; voltage=4e7 - 1e7*TURN)
    rf = RFCavitySpec{T}(; L=.5, frequency=4e8, voltage=1e5, nst=2)
    crab = CrabCavitySpec{T}(; L=.5, frequency=4e8, voltageX=2e4, nst=2)
    line = (g, h, rf, BeamLine("station", a, h, crab; x_offset=1e-6), g, b, rf)
    record("programmed ring $T") do
        x = mkbeam(T, ref, 31, 61141)
        execute!(TrackingTask(line; policy=cpu, reference_program=ref, loss_report=false), x; turns=3)
        bits(x)
    end
    record("programmed ring does not close $T") do
        x = mkbeam(T, ref, 31, 61141)
        execute!(TrackingTask((a,); policy=cpu, reference_program=ref, loss_report=false), x; turns=3)
        bits(x)
    end
    record("programmed ring, declared gamma0 breaks $T") do
        x = mkbeam(T, ref, 31, 61141)
        d = ThinRFCavitySpec{T}(1e9; strength=.01, gamma0=TurnValue([ge, 1.1ge, ge]; name="g", nominal=ge))
        execute!(TrackingTask((d, a, b); policy=cpu, reference_program=ref, loss_report=false), x; turns=3)
        bits(x)
    end
    record("flat program $T") do
        x = mkbeam(T, ref, 31, 61141)
        execute!(TrackingTask((h, rf, g); policy=cpu, reference_program=ref, loss_report=false), x; turns=3)
        bits(x)
    end
    gain = TurnValue([0.75]; nominal=0.25, name="gain")
    first_ = ThinAcceleratingCavitySpec{T}(1.3e9; voltage=1e8*gain, phase=gain/4)
    second = ThinAcceleratingCavitySpec{T}(8.2e8; voltage=2e7)
    moving = (DriftSpec{T}(L=2.), h, BeamLine("C", first_, h; x_offset=2e-5), second, g, h)
    record("live single pass $T") do
        x = mkbeam(T, entry, 17, 61120)
        execute!(TrackingTask(moving; policy=cpu, loss_report=false), x)
        bits(x)
    end
    record("strong-strong behind stations $T") do
        x = mkbeam(T, entry, 17, 61120)
        y = mkbeam(T, ReferenceParticle(:electron; E0=10e9), 23, 61121)
        ip = StrongStrongCollision(:moving; poisson_solver=GaussianPoissonSolver{T}(; slicing=LongitudinalSlicing(nslices=1)))
        execute!(StrongStrongTask((moving[1:4]..., ip, h), (ip,); policy=cpu), x, y)
        bits(x, y)
    end
    station = ThinAcceleratingCavitySpec{T}(1.3e9; voltage=1e8)
    record("strong-strong behind a static station $T") do
        x = mkbeam(T, entry, 17, 61120)
        y = mkbeam(T, ReferenceParticle(:electron; E0=10e9), 23, 61121)
        ip = StrongStrongCollision(:still; poisson_solver=GaussianPoissonSolver{T}(; slicing=LongitudinalSlicing(nslices=1)))
        execute!(StrongStrongTask((station, ip), (ip,); policy=cpu), x, y)
        bits(x, y)
    end
end

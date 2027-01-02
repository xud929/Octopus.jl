# Replay of the reviewers' leads, `review.jl leads` or `review.jl neighbours`. Run it on the base and on the repaired tree.
using Octopus, ForwardDiff
const O, FD = Octopus, ForwardDiff
const Q = (1.0e-4, 2.0e-5, -3.0e-5, -1.0e-5, 0.004, 1.0e-4)
const REF = ReferenceParticle(; charge=1.0, mc2=1.0e9, E0=3.0e9)
const d = FD.Dual(0.01, 1.0)
const T = typeof(d)
rep(::Type{V}; n=1) where {V} = Phase6DRep((V[V(q * (1 + 0.1i)) for i in 0:n-1] for q in Q)...)
station(s; kw...) = ThinAcceleratingCavitySpec(394e6; strength=s, gamma0=3.0, phase=0.31, kw...)
function say(label, f, r=nothing)
    before = r === nothing ? nothing : map(copy, coordinate_arrays(r))
    out = try string(f()) catch e; first(split(sprint(showerror, e), '\n')) end
    moved = before === nothing ? "" : string("  moved=", any(map((a, b) -> any(a .!= b), before, coordinate_arrays(r))))
    println(rpad(label, 44), first(out, 260), moved); flush(stdout)
end
carrier(r, kw) = kw === nothing ? r : Beam(r, CPUThreadsBackend; kw...)
go(line, kw; n=1, turns=1, V=promote_type(map(numeric_type, filter(x -> x isa ElementSpec, line))...), task...) =
    (r = rep(V; n); say_ = () -> (execute!(TrackingTask(line; task...), carrier(r, kw); turns); "accepted, px = $(r.px[1])"); (say_, r))

function leads()
    physics(V) = GaussianStrongBeamSpec{V}(; charge=-1.0, npart=1.7e12, beta=(0.55, 0.056), sigma=(95e-6, 8.5e-6), ns=3, sigz=0.007)
    fixed(V, kbb) = GaussianStrongBeamSpec{V}(; kbb, klum=1.0, beta=(0.55, 0.056), sigma=(95e-6, 8.5e-6), ns=3, sigz=0.007)
    k(g) = -1.7e12 * REF.r0 / g
    g = compile_runtime(station(d)).gamma1
    beam = (; reference=REF, npart=0.7e11)
    h = 2.0^-18
    numeric(s) = (r = rep(Float64); execute!(TrackingTask((station(s), physics(Float64))), carrier(r, beam)); r.px[1])
    println("U3-1, U4-1  central difference through the referenced beam, d(px) = ", (numeric(0.01 + h) - numeric(0.01 - h)) / 2h)
    say("  referenced beam", go((station(d), physics(T)), beam)...)
    say("  representation", go((station(d), physics(T)), nothing)...)
    say("  beam with no reference", go((station(d), physics(T)), (;))...)
    say("  plain kbb at the exit", go((station(d), fixed(T, k(FD.value(g)))), nothing)...)
    say("  kbb formed with gamma1", go((station(d), fixed(T, k(g))), nothing)...)
    println("U4-2")
    say("  voltage beside gamma0", () -> ThinAcceleratingCavitySpec(394e6; voltage=1e7, gamma0=3.0, phase=0.31))
    say("  flat keywords", go((station(d),), (; charge=1.0, mc2=1.0e9, E0=3.0e9))...)
    println("U4-3")
    say("  strength zero, phase seeded", go((station(0.0; phase=FD.Dual(0.31, 1.0)),), (; reference=REF))...)
    println("U3-3")
    empty = FD.Dual(0.01)
    say("  no partial slots, one ring, referenced", go((ThinRFCavitySpec(394e6; strength=empty, gamma0=3.0),), (; reference=REF))...)
    say("  no partial slots, two rings, bare", go((ThinRFCavitySpec(394e6; strength=empty, gamma0=3.0), ThinRFCavitySpec(394e6; strength=empty, gamma0=3.0)), nothing)...)
end

function neighbours()
    quad = QuadrupoleSpec{T}(; L=0.5, k1=FD.Dual(0.1, 1.0))
    mktempdir() do dir
        k = Ref(0); art() = RunArtifact(joinpath(dir, "a$(k[] += 1).h5"))
        strong = GaussianStrongBeamSpec{T}(; kbb=1e-9, klum=1.0, beta=(0.55, 0.056), sigma=(95e-6, 8.5e-6), ns=3, sigz=0.007)
        for (label, line, kw) in (("plain quadrupole", (quad,), (;)), ("artifact, strong beam", (quad, strong), (; artifact=art())),
                                  ("BPM", (quad, BPMObserver("b")), (;)),
                                  ("moment observer", (quad, MomentObserver(; name="m")), (; artifact=art())),
                                  ("snapshot observer", (quad, CoordinateSnapshotObserver(; name="s")), (; artifact=art())),
                                  ("aperture loss, no artifact", (quad, ApertureSpec{T}(; shape=:rectellipse, x_limit=1.05e-4, y_limit=1.0)), (;)),
                                  ("aperture loss, artifact", (quad, ApertureSpec{T}(; shape=:rectellipse, x_limit=1.05e-4, y_limit=1.0)), (; artifact=art())))
            say(label, go(line, nothing; n=4, turns=2, V=T, kw...)...)
        end
        # A failed write leaves its header. The next good record is then read four bytes off.
        path, good, dual = joinpath(dir, "c.bin"), rep(Float64; n=4), rep(T; n=4)
        write_beam_coordinates(path, good); size0 = filesize(path)
        say("write_beam_coordinates, dual", () -> write_beam_coordinates(path, dual), dual)
        write_beam_coordinates(path, good)
        println("  file ", size0, " -> ", filesize(path) - size0, " B after one failed and one good write. Written x ", good.x)
        say("  read record 1", () -> read_beam_coordinates(path; record=1).x)
    end
    for (label, solver) in (("equal area (default)", GaussianPoissonSolver(; slicing=LongitudinalSlicing(3))),
                            ("equal count", GaussianPoissonSolver(; slicing=LongitudinalSlicing(3; method=:equal_count))),
                            ("PIC", PICPoissonSolver(; grid=(16, 16), slicing=LongitudinalSlicing(3; method=:equal_count))),
                            ("spectral", SpectralPoissonSolver(; grid=(16, 16), slicing=LongitudinalSlicing(3; method=:equal_count))),
                            ("untyped kbb1", nothing))
        a, b = rep(T; n=32), rep(T; n=32)
        say("strong-strong, " * label, () -> begin
            s = solver === nothing ? GaussianPoissonSolver(; kbb1=d, kbb2=1e-9, luminosity_scale=1.0) : solver
            ip = StrongStrongCollision(:ip; poisson_solver=s)
            execute!(StrongStrongTask((quad, ip), (quad, ip)), Beam(a, CPUThreadsBackend; reference=REF, npart=1e10),
                     Beam(b, CPUThreadsBackend; reference=REF, npart=1e10); turns=1)
            "accepted, px = $(a.px[1])"
        end, a)
    end
    for kw in ((; npart=FD.Dual(1e10, 0.0)), (; charge=FD.Dual(1.0, 0.0), mc2=1e9, E0=3e9), (; charge=1.0, mc2=1e9, E0=FD.Dual(3e9, 0.0)))
        say("Beam(; $(first(k for (k, v) in pairs(kw) if v isa FD.Dual)) dual, zero partial)", () -> typeof(Beam(rep(T), CPUThreadsBackend; kw...)))
    end
end
only(ARGS) == "leads" ? leads() : neighbours()

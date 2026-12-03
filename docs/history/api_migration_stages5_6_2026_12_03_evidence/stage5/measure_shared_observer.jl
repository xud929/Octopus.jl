# D5-8 measurement (ruling 33): what one observer object placed in a lattice used for BOTH lines of a
# strong-strong task records today. Run: julia --project=. --threads=4 measure_shared_observer.jl
using Octopus
ref_e = ReferenceParticle(; charge=-1.0, mc2=EMASS_EV, E0=10.0e9)
ref_p = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
coords(n, s) = ntuple(k -> [s * 1.0e-4 * k * sin(0.37 * i + k) for i in 1:n], 6)
beam(n, s, ref) = Beam(Phase6DRep(coords(n, s)...), CPUThreadsBackend; reference=ref, npart=1.0e10)
l6 = Linear6DSpec{Float64}(; beta1=(0.55, 0.056, 12.7), beta2=(0.55, 0.056, 12.7), alpha1=(0.0, 0.0, 0.0),
                           alpha2=(0.0, 0.0, 0.0), dmu=2pi .* (0.08, 0.14, -0.069))
for (label, make) in (("BPMObserver memory mode", () -> BPMObserver("shared_bpm"; artifact=false)),
                      ("MomentObserver (artifact view)", () -> MomentObserver(; name="shared_moments", orders=1:2)),
                      ("CoordinateSnapshotObserver (artifact view)", () -> CoordinateSnapshotObserver(; name="shared_snap")))
    obs = make()
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    lat = Lattice(BeamLine("D58_RING", ip, l6, ScheduledObserver(obs)))
    b1, b2 = beam(40, 1.0, ref_e), beam(56, 0.8, ref_p)
    mktempdir() do dir
        art = obs isa BPMObserver ? nothing : RunArtifact(joinpath(dir, "d58.h5"))
        task = StrongStrongTask(lat, lat; artifact=art)
        outcome = try
            execute!(task, b1, b2; turns=2)
            "ACCEPTED"
        catch err
            "REFUSED: " * first(sprint(showerror, err), 300)
        end
        println("D58 ", label, " | ", outcome)
        if obs isa BPMObserver
            t, x, y = readings(obs)
            println("D58   one BPM object, readings: turns=", t, " count=", length(t),
                    " (two beams x two turns would be 4 if both beams land in it)")
        elseif outcome == "ACCEPTED"
            out = TaskOutput(joinpath(dir, "d58.h5"))
            println("D58   artifact groups: ", out)
        end
    end
end
println("D58 MEASUREMENT DONE")

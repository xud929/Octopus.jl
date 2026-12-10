# R2 probe p6 (CPU, one process): a /losses group torn the way a crash inside `_ra_write_losses!` leaves it (the
# writer deletes the group, recreates it and writes aperture_names first): only aperture_names left. FX1's loss
# check judges the per-loss columns only when `data` is present; the writer reads `aperture_counts` when it is not.
# Expect (the R1-1 class): the continuation runs its whole window and fails at the window's end, after the ledger row.
using Octopus
const HDF5 = Octopus.HDF5
pol = CPUThreadsExecutionPolicy(threads=2)
mkb(id) = Beam(256, pol; rng_id=id, emit=(1.0e-8, 1.0e-8, 1.0e-6), reference=ReferenceParticle(:proton; E0=275.0e9), npart=1.0e11)
trk() = (DriftSpec(L=1.0), ApertureSpec(shape=:rectangle, x_limit=1.5e-4, y_limit=1.5e-4, name="COLL"), DriftSpec(L=0.5))
sl = LongitudinalSlicing(; method=:normal_quantile, nslices=3, center_position=:centroid)
ss() = (DriftSpec(L=1.0), ApertureSpec(shape=:rectangle, x_limit=2.5e-4, y_limit=2.5e-4, name="COLL"),
        StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver(; slicing=sl)))
dir = mktempdir()
calls = Ref(0)
for kind in (:trk, :ss)
    run!(art, s, ids, turns) = kind === :trk ?
        execute!(TrackingTask(trk(); policy=pol, artifact=art), mkb(ids[1]); turns=turns, start_turn=s) :
        allow_lost_particles() do; execute!(StrongStrongTask(ss(), ss(); policy=pol, artifact=art), mkb(ids[1]), mkb(ids[2]); turns=turns, start_turn=s); end
    p = joinpath(dir, "$(kind).h5")
    run!(RunArtifact(p), 0, (1, 2), 2)
    grp = kind === :trk ? "losses" : "losses/beam_1"
    HDF5.h5open(p, "r+") do f
        g = f[grp]
        for k in ("data", "column_names", "aperture_counts", "aperture_s")
            haskey(g, k) && HDF5.delete_object(g, k)
        end
        println("P6 $(kind): torn $(grp) holds ", sort(collect(keys(g))))
    end
    before_rows = HDF5.h5open(f -> length(f["execution"]["start_turn"]), p, "r")
    t0 = time()
    err = try; run!(RunArtifact(p; append=true), 2, (3, 4), 3); nothing; catch e; e; end
    after_rows = HDF5.h5open(f -> length(f["execution"]["start_turn"]), p, "r")
    println("P6 $(kind): continuation ", err === nothing ? "RAN" : "FAILED " * first(sprint(showerror, err), 300))
    println("    after $(round(time() - t0; digits=2)) s; ledger rows before $(before_rows), after $(after_rows); lock left ",
            isfile(p * ".lock"))
    rd = try; read(TaskOutput(p), :losses); "ok"; catch e; first(sprint(showerror, e), 200); end
    println("    read(out, :losses): ", rd)
end

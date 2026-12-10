# R2 probe p7 (CPU, one process; run on a07158e and on 362b5f2): a continued strong-strong file whose luminosity
# channel /luminosity/ip is torn (its row cursor rows_valid deleted; or its "values" dataset deleted). The prepare's
# table has no entry for the channels; `commit_run_artifact!` (rank 0 only, after the ledger row) truncates each
# channel through `_ra_row_cursor`, which refuses a torn cursor by name. Expect: refused AFTER the ledger row.
using Octopus
const HDF5 = Octopus.HDF5
pol = CPUThreadsExecutionPolicy(threads=2)
mkb(id) = Beam(128, pol; rng_id=id, emit=(1.0e-8, 1.0e-8, 1.0e-6), reference=ReferenceParticle(:proton; E0=275.0e9), npart=1.0e11)
sl = LongitudinalSlicing(; method=:normal_quantile, nslices=3, center_position=:centroid)
ss() = (StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver(; slicing=sl)), DriftSpec(L=1.0))
dir = mktempdir()
for tear in (:cursor, :values)
    p = joinpath(dir, "ss_$(tear).h5")
    execute!(StrongStrongTask(ss(), ss(); policy=pol, artifact=RunArtifact(p)), mkb(1), mkb(2); turns=3)
    HDF5.h5open(p, "r+") do f
        g = f["luminosity/ip"]
        tear === :cursor ? HDF5.delete_attribute(g, "rows_valid") : HDF5.delete_object(g, "values")
        println("P7 $(tear): /luminosity/ip holds ", sort(collect(keys(g))), " attrs ", sort(collect(keys(HDF5.attributes(g)))))
    end
    before = read(p)
    rows0 = HDF5.h5open(f -> length(f["execution"]["start_turn"]), p, "r")
    art = RunArtifact(p; append=true)
    err = try
        execute!(StrongStrongTask(ss(), ss(); policy=pol, artifact=art), mkb(3), mkb(4); turns=2, start_turn=3); nothing
    catch e
        e
    end
    rows1 = HDF5.h5open(f -> length(f["execution"]["start_turn"]), p, "r")
    println("P7 $(tear): continuation ", err === nothing ? "RAN" : "REFUSED " * first(sprint(showerror, err), 260))
    println("    ledger rows $(rows0) -> $(rows1); bytes unchanged $(read(p) == before); lock left $(isfile(p * ".lock")); art.file open $(art.file !== nothing)")
end

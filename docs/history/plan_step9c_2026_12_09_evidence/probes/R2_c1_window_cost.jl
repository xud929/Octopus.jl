# R2 probe c1 (CPU): the per-window cost of an execute! with a file artifact, continued window after window (the
# batch adds the /beam_recipes row and text, FX1's two prepare checks, AP's arc walk at compile): one-turn windows,
# TrackingTask (a Beam) and StrongStrongTask (Gaussian), median and quartiles of 60 windows after 10 warm-up ones.
# Run on each tree, interleaved by the caller. usage: c1_window_cost.jl <tag>
using Octopus, Statistics
pol = CPUThreadsExecutionPolicy(threads=2)
mkb(id) = Beam(64, pol; rng_id=id, emit=(1.0e-8, 1.0e-8, 1.0e-6), reference=ReferenceParticle(:proton; E0=275.0e9), npart=1.0e11)
sl = LongitudinalSlicing(; method=:normal_quantile, nslices=3, center_position=:centroid)
ss() = (StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver(; slicing=sl)), DriftSpec(L=1.0))
dir = mktempdir()
for kind in (:trk, :ss)
    p = joinpath(dir, "$(kind).h5")
    b1, b2 = mkb(1), mkb(2)
    task = kind === :trk ? TrackingTask((DriftSpec(L=1.0), DriftSpec(L=0.5)); policy=pol, artifact=RunArtifact(p; append=true)) :
                           StrongStrongTask(ss(), ss(); policy=pol, artifact=RunArtifact(p; append=true))
    run1(t) = kind === :trk ? execute!(task, b1; turns=1, start_turn=t) : execute!(task, b1, b2; turns=1, start_turn=t)
    for t in 0:9; run1(t); end
    times = Float64[]
    allocs = Int[]
    for t in 10:69
        GC.gc(false)
        s = @timed run1(t)
        push!(times, s.time * 1e3); push!(allocs, s.bytes)
    end
    q = quantile(times, [0.25, 0.5, 0.75])
    println("C1 $(ARGS[1]) $(kind): window ms q25=$(round(q[1]; digits=2)) median=$(round(q[2]; digits=2)) q75=$(round(q[3]; digits=2)); ",
            "median bytes=$(round(Int, median(allocs)))")
end

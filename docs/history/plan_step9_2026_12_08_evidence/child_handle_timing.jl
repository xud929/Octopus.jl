# Does a live child process of the Julia process (a libuv process handle) slow a threaded turn, and does
# uv_unref on its handle remove the effect? Plan step 9 session, the heartbeat watcher's pinned-core cost.
# Arms (ABBA-interleaved with the base): base (no child), child (run(`sleep 100000`; wait=false) alive during
# the arm), unref (the same child with its libuv handle unref'd). A memory artifact (no file, no lock, no watcher).
using Octopus, Statistics
pairs = parse(Int, get(ARGS, 1, "4")); turns = parse(Int, get(ARGS, 2, "6000"))
line6 = (Linear6DSpec{Float64}(; beta1=(0.6, 0.05, 10.0), beta2=(0.6, 0.05, 10.0),
                                alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0), dmu=2pi .* (0.228, 0.21, -0.01)),
         ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), strengthY=(5.0e-4,), phase=(0.1,)))
function arm(mode)
    set_global_rng!(seed=0x5eed, method=:philox)
    b = Beam(4096, CPUThreadsExecutionPolicy(), Float64; rng_id=7, beta=(0.6, 0.05, 10.0),
             emit=(1.0e-8, 1.0e-9, 1.0e-5), cutoff=5.0)
    task = TrackingTask((line6..., ScheduledObserver(MomentObserver(; name="m", orders=1:2))); artifact=RunArtifact(; storage=:memory, capacity=16))
    p = mode === :base ? nothing : run(pipeline(`sleep 100000`; stdin=devnull, stdout=devnull, stderr=devnull); wait=false)
    mode === :unref && ccall(:uv_unref, Cvoid, (Ptr{Cvoid},), p.handle)
    try
        return @elapsed(execute!(task, b; turns=turns)) / turns * 1e6
    finally
        p === nothing || (kill(p); mode === :unref && ccall(:uv_ref, Cvoid, (Ptr{Cvoid},), p.handle); wait(p))
    end
end
arm(:base); arm(:child); arm(:unref)
r = Dict(:base => Float64[], :child => Float64[], :unref => Float64[])
for k in 1:pairs
    for m in (isodd(k) ? (:base, :child, :unref) : (:unref, :child, :base)); push!(r[m], arm(m)); end
end
for m in (:base, :child, :unref)
    println(rpad(m, 6), " us/turn ", round.(r[m]; digits=1), "  median ", round(median(r[m]); digits=1))
end
println("child/base ", round(median(r[:child]) / median(r[:base]); digits=4), "  unref/base ", round(median(r[:unref]) / median(r[:base]); digits=4))

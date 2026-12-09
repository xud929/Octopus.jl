# Unit LK of plan step 9: the per-turn time of a file-artifact run with the lock's heartbeat
# watcher refreshing every second (`Octopus._RA_HEARTBEAT_PERIOD[] = 1`) and with none (0), arms
# interleaved ABBA (docs/experiences.md, "Interleave the arms of an A/B"), and the bits of both.
# usage: julia --project=. --threads=4 LK_lock_timing.jl [pairs] [turns] [period of the watcher arm, s]
using Octopus, Statistics
pairs = length(ARGS) >= 1 ? parse(Int, ARGS[1]) : 7
period_on = length(ARGS) >= 3 ? parse(Int, ARGS[3]) : 1
turns = length(ARGS) >= 2 ? parse(Int, ARGS[2]) : 3000
dir = mktempdir()
line6 = (Linear6DSpec{Float64}(; beta1=(0.6, 0.05, 10.0), beta2=(0.6, 0.05, 10.0),
                                alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0), dmu=2pi .* (0.228, 0.21, -0.01)),
         ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), strengthY=(5.0e-4,), phase=(0.1,)))
function arm(period, k)
    Octopus._RA_HEARTBEAT_PERIOD[] = period
    try
        set_global_rng!(seed=0x5eed, method=:philox)
        b = Beam(4096, CPUThreadsExecutionPolicy(), Float64; rng_id=7, beta=(0.6, 0.05, 10.0),
                 emit=(1.0e-8, 1.0e-9, 1.0e-5), cutoff=5.0)
        path = joinpath(dir, "arm_$(period)_$(k).h5")
        task = TrackingTask((line6..., ScheduledObserver(MomentObserver(; name="m", orders=1:2)));
                            artifact=RunArtifact(path; capacity=16))
        t = @elapsed execute!(task, b; turns=turns)
        return (per_turn=t / turns, moments=read(TaskOutput(path), :moments; name="m"),
                coords=Array.(coordinate_arrays(b.rep)))
    finally
        Octopus._RA_HEARTBEAT_PERIOD[] = 60
    end
end
arm(period_on, 0); arm(0, 0)
on, off = [], []
for k in 1:pairs                      # ABBA: the order within a pair alternates
    if isodd(k)
        push!(on, arm(period_on, k)); push!(off, arm(0, k))
    else
        push!(off, arm(0, k)); push!(on, arm(period_on, k))
    end
end
bitwise = all(a -> a.moments == off[1].moments && a.coords == off[1].coords, vcat(on, off))
us(v) = round.(1.0e6 .* [a.per_turn for a in v]; digits=1)
println("threads=", Threads.nthreads(), " particles=4096 turns=", turns, " pairs=", pairs, " host=", gethostname())
println("with the watcher (period $(period_on) s), us/turn: ", us(on), "  median ", median(us(on)))
println("without (period 0),            us/turn: ", us(off), "  median ", median(us(off)))
println("ratio of medians: ", round(median(us(on)) / median(us(off)); digits=4),
        "; paired ratios: ", round.(us(on) ./ us(off); digits=3))
println("bitwise identical across all arms: ", bitwise)

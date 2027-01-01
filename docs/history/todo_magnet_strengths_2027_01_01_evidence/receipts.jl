# Compare within a backend on a live placement. Inspect the actual turn
# columns and check that a refusal leaves the same cached task usable.
using Octopus
import CUDA
@assert CUDA.functional()
println("Julia ", VERSION, ", threads ", Threads.nthreads(), ", ", CUDA.name(CUDA.device()))

function probe(T, device, key, field, live)
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    rep() = Phase6DRep(map(v -> device ? CUDA.CuArray(T[v]) : T[v],
                            (0.001,0.,-0.002,0.,0.,0.))...)
    function run(task)
        p = rep()
        audit = with_execution_audit(() -> execute!(task,p; turns=2,start_turn=0))
        r = only(r for r in execution_receipts(audit) if r.consumer === :turn_values)
        @assert r.backend === (device ? CUDABackend : CPUThreadsBackend)
        @assert r.values.first_turn == 0 && r.values.fills == r.values.turns == 2
        columns = sort([c.field for c in r.values.placements])
        @assert length(columns) == r.values.sources
        coords = map(a -> only(Array(a)),coordinate_arrays(p))
        @assert all(isfinite,coords)
        (;coords,columns)
    end
    dx = TurnValue([1e-4,-1e-4]; nominal=0.,name="dx")
    g = live ? TurnValue([-0.5,0.25];nominal=0.31,name="gradient") : -0.5
    q = QuadrupoleSpec{T}(;L=0.4,x_offset=dx)
    task = TrackingTask((q,);policy)
    bare = run(task)
    @assert bare.columns == ["x_offset"]
    set_param!(q,field,(0.,g))
    actual = run(task)
    @assert actual.columns == (live ? ["$(field)[2]","x_offset"] : ["x_offset"])
    @assert actual.coords != bare.coords
    control = QuadrupoleSpec{T}(;L=0.4,x_offset=dx,key=>g)
    @assert actual == run(TrackingTask((control,);policy))
    cache = task.runtime_entries_cache[]
    try
        set_param!(q,key,0.75)
        error("alias accepted")
    catch e
        @assert e isa ArgumentError && occursin("$(field)[2]",e.msg)
    end
    @assert run(task) == actual && task.runtime_entries_cache[] === cache
    println((;T,device,key,live,actual.columns,px=actual.coords[2],py=actual.coords[4]))
end

for T in (Float32,Float64), device in (false,true), (key,slot) in ((:k1,:kn),(:k1s,:ks)), live in (false,true)
    probe(T,device,key,slot,live)
end

using Octopus, Random, Statistics, SHA
const O = Octopus
const X = O._contract_default_initial_rep(16384,Float64)
digest(rep) = bytes2hex(sha256(reinterpret(UInt8, vcat(coordinate_arrays(rep)...))))
function baseline()
    spec = GaussianStrongBeamSpec(;ns=1,thin=O._thin_strong_beam_spec(;kbb=1e-8,beta=(1.,1.),sigma=(0.00201,0.002)))
    task = TrackingTask((spec, DriftSpec(L=0.1));loss_report=false)
    rng = copy(Random.default_rng())
    start = digest(X)
    variants = ["single"=>CPUThreadsExecutionPolicy(threads=1), "four"=>CPUThreadsExecutionPolicy(threads=4)]
    for n in (8,4,6)
        r = measure_execution(task,X;variants,turns=n,repeats=7)
        println(repr("text/plain",r))
        for h in (1, 100000)
            println(repr("text/plain",best(r;planned_turns=h)))
        end
        for v in r.variants
            @show v.call_seconds
            hasproperty(v,:fit) && @show v.fit
        end
        @assert start == digest(X) && task.next_turn[] == 0
        @show rng == copy(Random.default_rng())
    end
    @show start
    execute!(task,X; turns=8)
    @show digest(X)
end
baseline()

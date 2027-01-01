# Run with Julia at 7a01c9d1. Evaluate the two original groups with the
# production constructors but omit artifact IO and the intervening collision.
using Octopus
const O = Octopus
using Octopus: _unheld_rng_id, _GLOBAL_RNG_ID_COUNTER
const lines = readlines(joinpath(pkgdir(O), "src/contracts/Contracts.jl"))
function slice(a,b)
    at(key) = only(findall(l -> startswith(l, key), lines))
    join(lines[at(a):at(b)-1], "\n")
end
Base.include_string(Main, """
function artifacts()
    cpu = CPUThreadsExecutionPolicy(threads=1)
    $(slice("        jitter = WhiteNoise", "        task = TrackingTask((line..., modulated"))
    $(slice("        ss_beam1 = Beam(16, cpu", "        ss_ip() = StrongStrongCollision(:output;"))
    $(slice("        mem_jitter = WhiteNoise", "        mem_task = TrackingTask((line..., mem_modulated"))
    return (jitter.source.rng_id,last(hooks).observer.rng_id,mem_jitter.source.rng_id,last(mem_hooks).observer.rng_id)
end
""")
function probe(f, start, occupied)
    reset_rng_id_counter!(start)
    foreach(id -> claim_rng_id!(id;consumer=:beam), occupied)
    result = try
        r = f()
        if r isa ContractResult
            (status=r.status, checks=get(r.metrics,:receipts_checked,0),
             ids=get(r.metrics,:streams,()), message=r.passed ? "" : r.message)
        else
            r
        end
    catch err
        err
    end
    claims = sort!([(string(id),join(c.classes,",")) for (id,c) in O._RNG_ID_REGISTRY.explicit])
    println("start=",start," occupied=",string.(occupied)," stop=",O._GLOBAL_RNG_ID_COUNTER[],
        " explicit=",claims," result=",result)
end
M = typemax(UInt64)
boundary = M - 1_000_000
set_global_rng!(seed=0,method=:philox)
println((VERSION,Threads.nthreads(),global_rng_seed(),global_rng_method()))
for (name, f) in (("trials", () -> O._particle_tune_effectiveness(CPUThreadsBackend)),
                  ("artifacts", artifacts), ("beam", () -> O._beam_initialization_effectiveness(CPUThreadsBackend)))
    println(name)
    for (counter, occupied) in ((65535,(1065535,1065537,1065540)), (boundary-5,(M-4,M-2)), (boundary-3,()),
            (boundary-3,(M-2,)),(boundary-2,(M-1,)), (boundary-1,()), (boundary-1,(M,)),
            (boundary,()), (boundary,(M,)), (boundary+1,()), (boundary+2,()),(boundary+105,()),(boundary+106,()),(boundary+107,()),(M,()))
        probe(f, counter, occupied)
    end
end

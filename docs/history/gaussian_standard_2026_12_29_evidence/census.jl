# Re-read all strong-beam instances of the rounding census in the
# ordinary rule, retaining the per-coordinate screen at 400 particles.
using Octopus
const O=Octopus
const gpu=only(ARGS)=="both"
gpu && !O.CUDA.functional() && error("CUDA required")
cuda=gpu ? O._contract_policy(CUDABackend) : nothing
for T in (Float64,Float32)
    count=0
    for inst in O._rounding_instances(T)
        el=inst.element
        el isa ElementSpec{:gaussian_strong_beam} || continue
        r=O._rounding_read(inst.label,el,T; turns=inst.turns,arms=inst.arms,cuda,
             runtime_label=inst.runtime_label)
        verdict=O._rounding_verdict(r)
        worst(key)=maximum((a[key] for a in r.rows if isfinite(a[key]));init=0.)
        println(join((T,inst.label,inst.turns,r.verified,verdict.green,worst(:d_cpu),
            gpu ? worst(:d_cuda) : "no CUDA",gpu ? worst(:cc) : "no CUDA",r.violations),'\t'))
        flush(stdout)
        @assert r.verified && verdict.green
        count+=1
    end
    @assert count>0
    println("census ",T," ",count)
end

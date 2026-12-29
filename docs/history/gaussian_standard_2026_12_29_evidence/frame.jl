using Octopus
const O=Octopus
function move(snaps)
    mapcopy=deepcopy(snaps)
    for r in values(mapcopy)
        r.py .+= 16384eps(O._rounding_maxabs(r)[4])
    end
    mapcopy
end
for (s,e,pitch) in ((1e-4,0.,.01),(1e-4,.005,.01),(1e-4,.005,0.),(.002,.005,0.))
    el=GaussianStrongBeamSpec(;ns=1,beta=(1.,1.),kbb=1.e-10,sigma=(s*sqrt((1+e)/(1-e)),s),
       x_pitch=pitch,y_pitch=pitch)
    for bad in (false,true)
        r=O._rounding_read("frame",el,Float64;turns=3,arms=:cpu,cuda_series=bad ? move : nothing)
        println((;s,e,pitch,bad,verified=r.verified,largest=maximum(v.d_cpu for v in r.rows),violations=r.violations))
        flush(stdout)
    end
end

# Exact two-turn inputs and lengths used by float32-check.jl.
p=only(ARGS)
include_string(Main,first(split(read(p,String),"function main()")),p)
function spread(options,longitudinal,strength)
    names=(:standard,:quadrature)
    group=Dict(m=>Any[] for m in names)
    for j=1:10, m in (isodd(j) ? names : reverse(names))
        s=sample(GaussianPICPoissonSolver,CUDAExecutionPolicy(),options,m,longitudinal,strength)
        println((;options,longitudinal,strength,j,m,s.lum,s.hash))
        push!(group[m],s)
    end
    distance(x,y)=maximum(maximum(abs,u.-v)/maximum(abs,u)
                           for (a,b) in zip(x.coords,y.coords) for (u,v) in zip(a,b))
    for a in names,b in names
        d=maximum(distance(x,y) for x in group[a],y in group[b])
        z=maximum(maximum(abs,x.lum./y.lum .- 1) for x in group[a],y in group[b])
        println("spread ",(;options,longitudinal,strength,a,b,d,z))
    end
    flush(stdout)
end
spread((;batch_mode=:sequential),false,1.0e-10)
spread((;),true,1.0e-10)
spread((;),false,1.0e-12)

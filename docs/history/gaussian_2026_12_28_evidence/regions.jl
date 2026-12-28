# Attribute the one-turn cost to homogeneous argument classes. Repeat the
# sampled particles in the rarer classes to keep launch size fixed.
let src=read(joinpath(@__DIR__,"horner.jl"),String)
    include_string(Main,first(split(src,"function main()")))
end
function homogeneous(e)
    a=1.e-4*sqrt((1+e)/(1-e)); b=1.e-4
    d=sqrt(2*(a*a-b*b))
    r=beam(N,b,b)
    fill!(r.z,0.)
    groups=[region(x/d,y/d)+3region(b/a*x/d,a/b*y/d) for (x,y) in zip(r.x,r.y)]
    inputs=Dict()
    for kind in (0,4,8)
        sel=findall(==(kind),groups)
        println("# eta=",e," bin=",kind," unique=",length(sel))
        idx=[sel[mod1(i,length(sel))] for i=1:N]
        rep=Phase6DRep(map(z->CU.CuArray(z[idx]),coordinate_arrays(r))...)
        inputs[(e,kind)]=(rep,map(copy,coordinate_arrays(rep)),compile_runtime(nearround(e)),1:N)
    end
    inputs
end
function main()
    inputs=merge(homogeneous(.001),homogeneous(.01))
    digests=Dict()
    for round=1:3, method in circshift(["tree","q","tu","uq"],1-round)
        install_variant(method)
        for e in (.001,.01), group in (0,4,8)
            m=Base.invokelatest(measure,inputs[(e,group)])
            @assert get!(digests,(e,group),m.sig)==m.sig
            println(join((round,method,e,group,m.regs,m.occupancy,median(m.times),join(m.times,","),m.sig),'\t'))
            flush(stdout)
        end
    end
end
main()

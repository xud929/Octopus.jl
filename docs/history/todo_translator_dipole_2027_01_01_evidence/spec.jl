using Octopus
@show VERSION Threads.nthreads()
mktempdir() do dir
    for f in ("sbend","rbend"), a in (0.25,-0.25)
        h = f == "sbend" ? a/2 : Float64(sin(big(a)/2))
        runs = [h*(1+s*d) for s in (-1,1) for d in (0.00099,0.001,0.00101)]
        path = joinpath(dir,"$f$a.madx")
        open(path,"w") do io
            println(io,"beam,energy=3; dip=0;")
            for (i,suffix) in enumerate(vcat([",k0=$x" for x in runs],["",",k0=0",",k0:=dip"]))
                println(io,"b$i:$f,l=2,angle=$a,k1=.5$suffix;")
            end
            println(io,"ring:line=(",join(("b$i" for i in 1:9),","),");")
        end
        t = translate_madx(path)
        @assert length(t.elements)==9 && length(line_entries(t.lattice.line))==9
        function check(i,x)
            b=resolve_knobs(t.elements["b$i"])
            g=getparam(b,:h)
            v=getparam(b,:b0)
            @assert abs(g-h)<=2eps(h) && getparam(b,:kn)==(0.,.5)
            @assert getparam(b,:bend_model)==:drift_kick
            @assert iszero(x) ? v==g : v==x && v!=g
            (g,v)
        end
        obs=[check(i,x) for (i,x) in enumerate(vcat(runs,0.,0.))]
        for x in (0.,runs...,-0.)
            set_knob!(t.variables["dip"],x)
            @assert check(9,x) in obs
        end
        @show f a h obs
        for p in values(t.variables)
            Octopus._forget_knob!(p)
        end
    end
end

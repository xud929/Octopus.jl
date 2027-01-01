using Octopus

function track(s)
    p = Phase6DRep([0.001],[0.],[0.0004],[0.],[0.],[0.])
    execute!(TrackingTask((s,); policy=CPUThreadsExecutionPolicy(threads=1)),p;turns=2)
    out = map(only,coordinate_arrays(p))
    @assert all(isfinite,out)
    out
end

function fingerprint()
    println("Julia ",VERSION,", threads ",Threads.nthreads())
    for (alias,key) in ((:k1,:kn),(:k1s,:ks)), moving in (false,true), live in (false,true)
        dx = moving ? TurnValue([0.,0.0002]; name="dx") : 0.
        v = live ? TurnValue([0.25,-0.125]; nominal=0.0625,name="g") : 0.25
        build() = QuadrupoleSpec(L=0.4,x_offset=dx)
        zeroed = track(build())
        s = build()
        set_param!(s,key,(0.,v))
        good = track(s)
        @assert good != zeroed
        @assert good == track(QuadrupoleSpec(; L=0.4,x_offset=dx,alias=>v))
        println((;alias,moving,live,zeroed,good))
        q = build()
        try
            set_param!(q,alias,v)
            result = track(q)
            println("named ", result == good ? "effective" : result == zeroed ? "ignored" : result)
        catch err
            println("named ",sprint(showerror,err))
        end
    end
    for (name,v) in ((:angle,0.1),(:chord,0.5))
        s = SBendSpec(L=0.4)
        before = track(s)
        try
            set_param!(s,name,v)
            println(name, " ", haskey(s.params,name), " unchanged ", track(s)==before)
        catch err
            println(name," ",sprint(showerror,err))
        end
    end
    for s in (SolenoidSpec(L=0.4,ks=0.15),ThinQuadrupoleSpec())
        before = track(s)
        key = kind(s) == :solenoid ? :k1s : :k1l
        try
            set_param!(s,key,0.25)
            println(kind(s)," ",key," ",track(s), " unchanged ",track(s)==before)
        catch err
            println(kind(s)," ",sprint(showerror,err))
        end
    end
end

fingerprint()

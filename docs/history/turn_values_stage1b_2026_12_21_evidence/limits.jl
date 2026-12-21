using Octopus
const O=Octopus
println("Julia ",VERSION," package ",pathof(O)," threads ",Threads.nthreads()," check bounds ",Base.JLOptions().check_bounds)
println("HEAD ",readchomp(`git rev-parse HEAD`))
function allocation(n)
    T=typeof(n)
    a=(n,n,n)
    r=(n,n,n,n)
    s=(-n,-n,-n)
    e=(n,Float64(n),3)
    O._validate_lumped_rad_parameters(a,a,a,s,r,r,r)
    O._check_lumped_rad_size("lumped_radiation",e,nothing,T)
    check=minemit=typemax(Int)
    for i in 1:8
        check=min(check,@allocated O._validate_lumped_rad_parameters(a,a,a,s,r,r,r))
        minemit=min(minemit,@allocated O._check_lumped_rad_size("lumped_radiation",e,nothing,T))
    end
    println(T," bytes minima validation=",check," mixed_emit=",minemit)
end
function trial(f)
    try
        println(f())
    catch err
        println(sprint(showerror,err))
    end
end
function profile(T,n)
    allocation(one(T))
    p=ntuple(i->T(i/1e4),6)
    k=compile_runtime(ChromaticityKickSpec{T}(;xi=(1,2),beta=(0,1)))
    println("k.gamx=",k.gamx," p=",p)
    trial(()->k(p...))
    c=compile_runtime(XYCouplingSpec{T}(;r2=n,r3=n))
    println("det=",1+c.r1*c.r4-c.r2*c.r3)
    trial(()->c(p...))
    w=compile_runtime(LumpedRadSpec{T}(;damping_turns=(1,2,3),beta=(n,1,1),emit=(n,1,1),rng_id=61903))
    println("excitation[1]=",w.excitation[1])
    trial(()->w(TrackingContext(;seed=20261220),1,p...))
    trial(()->LumpedRadSpec{T}(;damping_turns=(1,2,3),emit=(1,1,-1e-100),rng_id=61903))
    trial(()->compile_runtime(LumpedRadSpec{T}(;damping_turns=(1,2,Inf),emit=(0,1,0),rng_id=61903)).damping)
end
profile(Float32,1e30)
profile(Float64,1e200)

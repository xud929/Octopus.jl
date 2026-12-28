using Octopus
const O=Octopus
function probe(f,name)
    res=try f() catch e; e; end
    println(name, " => ", res isa Exception ? (res isa ArgumentError ? res.msg : typeof(res)) : res)
end
for x in (AbstractFloat[.1], AbstractFloat[big"0.1"], BigFloat[], Union{Float64,BigFloat}[big"0.1"])
    probe(string(typeof(x), " ", x)) do
        ThinCrabCavitySpec{2,Float32}(1e8; strengthX=isempty(x) ? x : repeat(x,2)).strengthX
    end
end
v=BigFloat("0.1000000000000000000000000001",precision=256)
setprecision(BigFloat,32) do
    probe("256-bit value, 32-bit default") do
        ThinCrabCavitySpec{1,Float32}(1e8; strengthX=(v,)).strengthX
    end
end
a=(ns=1,kbb=1.,sigz=.1,sigma=(.2,.3))
o=LinearOptics{BigFloat}(beta=(1,1,1),eta=(big"0.1",0,0,0))
c=XYCouplingSpec(r1=big"0.1")
for (key, extra) in (("optics",(;optics=o,sigma_delta=.1)),("coupling",(;beta=(1,1),coupling=c)),("compiled",(;beta=(1,1),coupling=compile_runtime(c))))
    probe(key) do
        s=GaussianStrongBeamSpec{Float32}(;a...,extra...)
        eltype(s.thin.covariance)
    end
end
k=O._thin_strong_beam_spec(BigFloat;kbb=big"0.1",beta=(1,1),sigma=(.2,.3))
probe("nested kernel") do
    typeof(compile_runtime(GaussianStrongBeamSpec{Float32}(;thin=k,ns=1,sigz=.1)).thin.kbb)
end
probe("untyped kernel") do
    typeof(compile_runtime(GaussianStrongBeamSpec(;a...,beta=(1,1),kbb=big"0.1")).thin.kbb)
end
probe("untyped crab") do
    ThinCrabCavitySpec{1}(1e8;strengthX=(big"0.1",)).strengthX
end
mis=compile_runtime(DriftSpec(L=1,x_offset=0.001))
n=Ref(0)
f(args...)=(n[]+=1;args[end-5:end])
for op in (O.RefTilted(nothing,1.,0.), O.TurnModulated(nothing,nothing,nothing), O._with_alignment_inner(mis,nothing), identity)
    for (label, call) in (("track", ops->track!(Phase6DRep(ntuple(_->zeros(1),6)...),ops,1;policy=CPUThreadsExecutionPolicy(threads=1))),("analysis",one_turn_matrix),("composite",O.CompositeLine))
        n[]=0
        probe("$label $(nameof(typeof(op)))") do
            call((f,op))
            :accepted
        end
        println("prior calls ",n[])
    end
end
for T in (Float32,Float64)
    e = QuadrupoleSpec{T}(L=2.5,k1=2.5,nst=8,integrator_order=4)
    q=compile_runtime(e)
    println(T," survival ",map(i->O._lattice_survives(q,i),1:3)," turns ",O._rounding_survival_turns((e,)))
end
println("ledger reader ",length(O._todo_open_rows()))
u2val = @knob u2.v::Real = 0.1
u2spec = ThinCrabCavitySpec{1,Float32}(1e8; strengthX=(u2val,))
@knob u2.v::BigFloat
probe("wide knob") do
    (typeof(knob_value(u2val)),typeof(compile_runtime(u2spec).strengthX[1]))
end
rep(s)=Phase6DRep(ntuple(_->fill(s,1),6)...)
r=rep(0.)
probe("early action") do
    t=TrackingTask((BeamSwapAction(()->rep(1.)),3);policy=CPUThreadsExecutionPolicy(threads=1))
    execute!(t,r)
end
println("destination ",r.x)
probe("direct self swap") do
    O.apply_action!(BeamSwapAction(()->r), TrackingContext(),r)
end
for (T,n) in ((Float32,1f30),(Float64,1e200))
    probe("point $T") do
        o=LinearOptics{T}(beta=(1,1,1),R=(n,0,0,n))
        Linear6DSpec{T}(o,o;dmu=(.1,.2,.3)).R1
    end
    probe("block $T") do
        compile_runtime(Linear6DSpec{T}(beta1=(1,1,1),dmu=(.1,.2,.3),R1=(n,0,0,n)))
    end
end
for C in (ThinRFCavitySpec,ThinAcceleratingCavitySpec)
    probe("retained mc2 $C") do
        C{Float32}(1e8;strength=.001,gamma0=2.,mc2=big"1.1",charge=1).mc2
    end
end
for f in (identity, (x::Float32,a,b,c,d,e)->x, (args...)->args, nothing, missing, 3)
    println(typeof(f)," 6 ",length(methods(f,NTuple{6,Any}))," 8 ",length(methods(f,Tuple{TrackingContext,Int,Vararg{Any,6}})))
end

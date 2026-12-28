# julia -t4 --project=. allocation_pair.jl from checkout. Keep the opening
# commit available. Same implementation of the field on both sides.
using Octopus, Statistics, SHA
const O=Octopus
src=read(`git show 375cab072a1eeb2d243bbeb88f1994526bd6d0bc:src/tasks/Tasks.jl`,String)
let ast=Meta.parseall(src)
    f=only(x for x in ast.args if x isa Expr && x.head===:macrocall &&
           x.args[end] isa Expr && x.args[end].head===:function &&
           x.args[end].args[1].args[1]===:_track_fused_luminous!)
    body=deepcopy(f.args[end])
    body.args[1].args[1]=:_opening_fused_luminous!
    Core.eval(O,body)
end
function trial(f,ops,rep,policy)
    beams=O._strong_beams_of(ops)
    ctx=TrackingContext()
    m=O._with_execution_policy(policy) do
        @timed f(rep,ops,beams,policy,ctx)
    end
    digest=bytes2hex(sha256(reinterpret(UInt8,vcat(coordinate_arrays(rep)...))))
    (m.time,m.bytes,m.compile_time,digest,only(beams).last_luminosity)
end
function run(n)
    optics=LinearOptics(;beta=(.8,.072,.06/6.6e-4))
    g=GaussianStrongBeamSpec(;kbb=-9e-10,klum=1.,beta=(.55,.056),sigma=(95e-6,8.5e-6),ns=7,sigz=.007,slice_method=:equal_area)
    ops=map(compile_runtime,(LorentzBoostSpec(.0125),g,RevLorentzBoostSpec(.0125),
                    Linear6DSpec(optics,optics;dmu=2pi.*(.228,.21,-.01))))
    base=O._contract_default_initial_rep(n,Float64)
    policy=O._resolve_execution_policy(CPUThreadsExecutionPolicy(),base)
    arms=(O._opening_fused_luminous!,O._track_fused_luminous!)
    controls=trial.(arms,Ref(ops),[deepcopy(base),deepcopy(base)],Ref(policy))
    @assert only(unique(r[4:5] for r in controls))[2]>0
    for round=1:11, i in (isodd(round) ? (1,2) : (2,1))
        v=trial(arms[i],ops,deepcopy(base),policy)
        @assert v[4:5]==controls[1][4:5]
        println(join((n,round,i,v...),','))
    end
end
println("particles,round,arm,seconds,bytes,jit,sha256,luminosity")
foreach(run,(512,4096,16384))

# Run at the repository root with --check-bounds=yes. Preserve the exact
# CUDA comparison separately from G, and check which native maps were sent.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
function control(T,fixed)
    println("type=",T," fixed_shape=",fixed)
    n=257
    x = ntuple(i -> T[sin(j*0.017+i)*1e-6 for j in 1:n],6)
    initial = Phase6DRep(map(copy,x)...)
    build(dynamic) = fixture(T,8,7,dynamic;fixed_shape=fixed)
    ops = map(compile_runtime,build(false))
    a,b = ntuple(i->Phase6DRep(map(CUDA.CuArray,x)...),2)
    plain,live = map(flag->TrackingTask(build(flag);policy=CUDAExecutionPolicy(),loss_report=false),(false,true))
    for step in 1:3
        execute!(plain,a;turns=2)
        execute!(live,b;turns=2)
        u,v = map(r->map(Array,coordinate_arrays(r)),(a,b))
        @assert all(c->all(isfinite,c),u) && all(c->all(isfinite,c),v)
        d = map((aa,bb)->maximum(abs.(aa.-bb)),u,v)
        q = d ./ map((aa,bb)->eps(T)*max(maximum(abs,aa),maximum(abs,bb)),x,u)
        println("turns=",2step," changed=",map((aa,bb)->count(aa .!= bb),u,v)," abs=",d," scale=",q)
        fixed && @assert isequal(u,v)
    end
    p = O._turn_plan(live)
    println("variants=",count(b->b.base isa O._TurnMagnet,p.bindings))
    @assert all(b->O._turn_numeric(b.base) === O._turn_numeric(b.refresh(b.base,nothing)),p.bindings)
    member(rep) = (track!(rep,ops,6;policy=CPUThreadsExecutionPolicy(threads=4));rep)
    cpu=member(deepcopy(initial))
    for (tag,arm) in ((:plain,a),(:program,b))
        r = O._rounding_g(ops,initial,cpu,arm,member;turns=6,label="nested magnets")
        println(tag," ",r.summary," judged=",r.judged," violations=",r.violations)
        @assert r.judged && isempty(r.violations)
    end
    flush(stdout)
end
for T in (Float32,Float64), fixed in (false,true)
    control(T,fixed)
end

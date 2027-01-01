using Octopus, ForwardDiff
const F = ForwardDiff
const D = typeof(F.Dual(.01,1.))
const ref = ReferenceParticle(; charge=1.,mc2=1.e9,E0=3.e9)
const u = (.003, .002, -.0001, -.0003, .035, .002)
rep(T) = Phase6DRep(map(v -> [T(v)],u)...)
function run(spec,beam; more=false)
    T = numeric_type(spec)
    r = rep(T)
    obj = beam ? Beam(r,CPUThreadsExecutionPolicy();reference=ref) : r
    task = TrackingTask(more ? (spec,spec) : (spec,))
    execute!(task,obj;turns=1)
    return (r[1],task.next_turn[],beam ? obj.reference.E0 : nothing)
end
function report(f)
    try
        println(f())
    catch err
        fs = filter(fr -> occursin("src/",string(fr.file)) && !occursin("julia",string(fr.file)),stacktrace(catch_backtrace()))
        println(typeof(err), " ",err isa MethodError ? err.f : sprint(showerror,err)[1:min(240,end)]," ",join(["$(fr.func):$(fr.line)" for fr in first(fs,5)],", "))
    end
    flush(stdout)
end
@show Threads.nthreads() VERSION pkgversion(ForwardDiff) Base.get_extension(Octopus,:OctopusForwardDiffExt)
for c in (ThinRFCavitySpec,ThinAcceleratingCavitySpec), l in (0.,.625), live in (false,true)
    phase = live ? TurnValue([.31]; nominal=.19, name="phase") : .31
    make(s) = c(394.e6; strength=s, gamma0=3., phase, L=l)
    spec=make(F.Dual(.01,1.))
    println(c," ",l," live=",live," L=",spec.L)
    print("ordinary "); report(()->run(make(.01),false))
    print("dual "); report(()->run(spec,false))
    print("bare "); report(()->(op=compile_runtime(spec); a=live ? op.base : op; (a.L,a.strength,a.phase,a(Tuple(D.(u))...)[6])))
    print("raw L "); set_param!(spec,:L,l); report(()->run(spec,false))
    print("beam "); report(()->run(spec,true))
    if c == ThinRFCavitySpec
        print("two "); report(()->run(spec,false;more=true))
    end
end

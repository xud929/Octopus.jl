# Run with julia --project=. --threads=4. Modes: cpu, cuda, pair.
using Octopus
import CUDA
const O = Octopus
function bunch(T, device, scale; n=16, energy=100e9, species=:proton)
    coords = ntuple(k -> [T(1e-5*k*scale*sin(0.37*i+k)) for i in 1:n],6)
    rep = Phase6DRep((device ? map(CUDA.CuArray,coords) : coords)...)
    Beam(rep, device ? CUDABackend : CPUThreadsBackend;
         reference=ReferenceParticle(species; E0=energy), npart=1e10)
end
host(b) = map(Array,coordinate_arrays(b.rep))
function run_single(dir, T, device, mode; energy=100e9)
    a, b = bunch(T,device,1), bunch(T,device,2; energy)
    initial = host(b)
    calls = Int[]
    swap = ScheduledAction(BeamSwapAction(ctx -> (push!(calls,ctx.turn); b)), AtTurns([2]))
    k, d = HKickerSpec{T}(hkick=0.001), DriftSpec{T}(L=.4)
    line = mode === :inline ? (k,swap,d) : (k,d)
    obs = MomentObserver(;name="m", orders=1)
    hooks = mode === :action ? (swap,obs) : (obs,)
    path = joinpath(dir,"$mode-$T-$energy.h5")
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    task = TrackingTask(line; hooks, policy, artifact=RunArtifact(path;append=true))
    if mode === :windows
        execute!(task,a;turns=2)
        old = host(a)
        execute!(task,b;turns=2)
        @assert isequal(old,host(a))
        tracked = b
    else
        execute!(task,a;turns=4)
        @assert isequal(initial,host(b))
        tracked = a
    end
    out = TaskOutput(path)
    moments = read(out,:moments; name="m",orders=1)
    exec = read(out,:execution)
    recipes = read(out,:beam_recipes)
    refs = read(out,:beam_references)
    @assert moments.turn == collect(0:3) && task.next_turn[]==4
    @assert calls == (mode === :windows ? Int[] : [2])
    @assert exec.start_turn == (mode === :windows ? [0,2] : [0])
    @assert recipes.source == ["window", mode === :windows ? "window" : "swap"]
    @assert recipes.turn == [0,2]
    @assert tracked.reference.E0 == (mode === :windows ? energy : 100e9)
    println((;T,device,mode,energy, calls=calls, starts=exec.start_turn, counts=exec.turns,
             moments=moments.turn, recipes=recipes.source, at=recipes.turn, energy_rows=refs.current_value))
    flush(stdout)
    return host(tracked), moments
end
function single(dir,device)
    for T in (Float32,Float64)
        action = run_single(dir,T,device,:action)
        windows = run_single(dir,T,device,:windows)
        inline = run_single(dir,T,device,:inline)
        @assert isequal(action,windows)
        @assert inline[2].turn == windows[2].turn
        delta = Float64.(windows[1][2]) .- Float64.(inline[1][2])
        # The in-line replacement misses the kick at the start of turn 2.
        @assert all(x->isapprox(x,0.001; atol=4eps(T)*0.001, rtol=0),delta)
        println("same boundary coordinates and six moments exact, inline delta px ",extrema(delta))
    end
    for mode in (:action,:windows)
        run_single(dir,Float64,device,mode;energy=110e9)
    end
end
function run_pair(dir, split)
    p = CPUThreadsExecutionPolicy(threads=4)
    a = bunch(Float64,false,1;species=:electron,energy=10e9,n=64)
    b = bunch(Float64,false,2;species=:electron,energy=10e9,n=64)
    c = bunch(Float64,false,0.8;n=80)
    ip = StrongStrongCollision(:ip;poisson_solver=GaussianPoissonSolver())
    action = ScheduledAction(BeamSwapAction(()->b),AtTurns([1]))
    path = joinpath(dir,"pair-$split.h5")
    task = StrongStrongTask(split ? (ip,) : (action,ip), (ip,);
                            policy=p,artifact=RunArtifact(path;append=true))
    if split
        execute!(task,a,c)
        execute!(task,b,c)
    else
        execute!(task,a,c;turns=2)
    end
    out = TaskOutput(path)
    exec = read(out,:execution)
    recipes = read(out,:beam_recipes)
    println((;split, starts=exec.start_turn, counts=exec.turns, recipes=recipes.source,
             slots=recipes.beam, turns=recipes.turn))
    @assert exec.start_turn == (split ? [0,1] : [0])
    @assert recipes.source == (split ? fill("window",4) : ["window","window","swap"])
    @assert recipes.beam == (split ? [1,2,1,2] : [1,2,1])
    return host(split ? b : a),host(c)
end
println("Julia ",VERSION," threads ",Threads.nthreads()," mode ",only(ARGS))
mktempdir() do dir
    if only(ARGS)=="pair"
        @assert isequal(run_pair(dir,false),run_pair(dir,true))
        println("both CPU beams exact after two collisions")
    else
        @assert only(ARGS) in ("cpu","cuda")
        device=only(ARGS)=="cuda"
        device && println(CUDA.name(CUDA.device()))
        single(dir,device)
    end
end

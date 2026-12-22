# Two-rank CPU measurement, 10000 global slots. Keep ranks on separate
# physical cores. Compare two buffer settings for the same live program.
# Each file reports this rank's own clocks and end hashes. Do not sum.
using Octopus, MPI, SHA
MPI.Initialized() || MPI.Init(threadlevel=:funneled)
@assert Base.get_extension(Octopus,:OctopusMPIExt) !== nothing
rank = MPI.Comm_rank(MPI.COMM_WORLD)
@assert MPI.Comm_size(MPI.COMM_WORLD)==2
out = open(joinpath(only(ARGS),"mpi$rank.tsv"),"w")
println(out,join(split("rank ranks threads type profile K slots turns fills row_votes wall_ns bytes endpoint"),'\t'))
function timepoint(io,rank,T,ring)
    set_global_rng!(seed=4161,method=:philox)
    steps = 36
    p = Octopus._knob_define!(gensym(:energy),TurnProgram([2.5e9+1e5*i for i in 0:400]))
    ref = ReferenceParticle(:proton;E0=p)
    function build(k)
        policy = MultiProcessExecutionPolicy(ranks=2,threads=2,turn_value_buffer=k)
        b = Beam(10000,policy,T;reference=ref,npart=1e10,emit=(1e-10,1e-10,1e-8),rng_id=101)
        steer = TurnValue(n->1e-9*sin(n);nominal=0.,name="steer") +
                RandomWalk(1e-10;rng_id=102) + WhiteNoise(1e-9;rng_id=103)
        d = DriftSpec{T}(L=.01)
        c = CorrectorSpec{T}(hkick=steer)
        station = ThinAcceleratingCavitySpec{T}(4e8;voltage=5e4)
        line = ring ? (station,c,d,station) : (c,d)
        t = TrackingTask(line;policy,reference_program=ref,loss_report=false)
        a = with_execution_audit(()->execute!(t,b;turns=steps))
        rs = execution_receipts(a)
        comm = only(x.values for x in rs if x.consumer === :multi_process_communicator)
        values = only(x.values for x in rs if x.consumer === :turn_values)
        votes = count(x->x.consumer===:multi_process_collective && x.values.kind===:allmin &&
                        x.values.count==5,rs)
        @assert comm.nranks==2 && comm.rank==rank && comm.threads==2 && comm.resolved_by===:mpi_communicator
        @assert values.fills == votes == cld(steps,max(k,1)) && values.turn_value_buffer==k
        @assert values.reference_program.profile === (ring ? :per_cavity : :boundary)
        @assert b.n_global==10000 && length(b.rep)==5000 && eltype(b.rep.x)===T
        return (t,b,(comm.rank,comm.nranks,comm.threads,T,values.reference_program.profile,
                     values.turn_value_buffer,length(b.rep),steps,values.fills,votes))
    end
    a,b = build(0),build(7)
    costs = [Tuple{Int,Int}[] for _ in 1:2]
    for i in 1:9
        for j in (isodd(i) ? (1,2) : (2,1))
            task,beam = (a,b)[j]
            MPI.Barrier(MPI.COMM_WORLD)
            dt = @timed execute!(task,beam;turns=steps)
            @assert beam.reference.E0 == 2.5e9+1e5*steps*(1+i)
            i>1 && push!(costs[j],(round(Int,1e9*dt.time),dt.bytes))
        end
        @assert isequal(coordinate_arrays(a[2]),coordinate_arrays(b[2]))
    end
    for (j,trial) in enumerate((a,b))
        data = vcat(coordinate_arrays(trial[2])...)
        @assert all(isfinite,data)
        digest = bytes2hex(sha256(reinterpret(UInt8,data)))
        println(io,join((trial[3]...,join(first.(costs[j]),","),join(last.(costs[j]),","),digest),'\t'))
        flush(io)
    end
end
for T in (Float32,Float64), ring in (false,true)
    timepoint(out,rank,T,ring)
end
close(out)

# Execute the exact ring setup and the public MPI example.
let text = read("docs/public_api.md",String)
    snippets = [m[1] for m in eachmatch(r"```julia\n(.*?)\n```"s,text)]
    setup = only(filter(s->occursin("@knob cycle.energy",s),snippets))
    mpi = only(filter(s->occursin("MultiProcessExecutionPolicy(ranks=2, turn_value_buffer=7)",s),snippets))
    code = first(split(setup,"task = TrackingTask("))*mpi*"\nbeam.reference.E0\n"
    result = include_string(Main,code,"docs/public_api.md")
    @assert result == 2.5002e9
    write(joinpath(only(ARGS),"example$rank.txt"),"rank=$rank exit=$result eV\n")
end

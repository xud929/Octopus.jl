# Price private, mutable MPFR temporaries within just the three sine recurrences.
# No shared state, method changes only in a separate experimental process.
using Octopus, SHA, Statistics
const O=Octopus
function measure(T,model,save)
    build(q)=SBendSpec{T}(; L=.21,h=.10,b0=q,nst=3,integrator_order=4,bend_model=model)
    values=collect(range(.100001,.100033,length=33))
    task=TrackingTask((build(TurnValue(values;name="dipole",nominal=.1)),);loss_report=false,
                      policy=CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=0))
    O._runtime_entries(task)
    p=O._turn_plan(task)
    O._turn_window!(p,0,length(values))
    cost(i)=@timed O._refresh_plan!(p,nothing,i)
    cost(0); cost(0)
    @assert p.buffer.width==0
    rep=Phase6DRep(ntuple(j->T[sin(i+j)*1.e-6 for i in 1:16],6)...)
    rec=IOBuffer()
    for n=1:32
        prev=O._design_memo_stats()
        c=cost(n)
        op=O._turn_numeric(only(p.bindings).cell.value)
        held=[cost(n) for _=1:7]
        @assert O._design_memo_stats().misses>prev.misses
        @assert op===compile_runtime(build(values[n+1]))
        write(rec,repr(op),"\n")
        track!(rep,(op,),1;policy=CPUThreadsExecutionPolicy(threads=1))
        println(join((T,model,n,c.bytes,c.time,c.compile_time,c.gctime,minimum(x.bytes for x in held),median(x.time for x in held)),'\t'))
    end
    bytes=take!(rec)
    println("digest ",(T,model)," ",bytes2hex(sha256(bytes))," ",bytes2hex(sha256(reinterpret(UInt8,vcat(coordinate_arrays(rep)...)))))
    file=joinpath(ARGS[1],string(T,model))
    save ? write(file,bytes) : @assert(read(file)==bytes)
    O._restore_plan!(p)
    audit=with_execution_audit(()->execute!(task,rep;turns=length(values),start_turn=0))
    row=only(r for r in execution_receipts(audit) if r.consumer===:turn_values).values
    @assert row.sources==1 && row.lookahead==0 && row.fills==length(values)
    println("actual ",row.fields," ",row.source_metadata," ",row.fills," ",row.lookahead)
end
function run(save)
    println(pathof(O)," Julia=",VERSION," threads=",Threads.nthreads()," bits=",O._DESIGN_PRECISION)
    for T in (Float32,Float64), model in (:exact,:drift_kick)
        measure(T,model,save)
        flush(stdout)
    end
end
if length(ARGS)==2
    include("scratch.jl")
    Base.invokelatest(run,false)
else
    run(true)
end

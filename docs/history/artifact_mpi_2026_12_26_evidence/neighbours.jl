using Octopus, MPI
const O = Octopus
const seen=Ref(0)
Octopus._mp_finalized(::Symbol)=(seen[]+=1; false)
t=TrackingTask((DriftSpec(L=1.0),))
O._record_window!(t,O.ResolvedCPUExecutionPolicy(1,O.MultiProcessContext(:fake,2,0,2,:mpi_communicator)),0,1)
try
    Base.ScopedValues.with(()->max_turn_timings(t),O._ON_SPAWNED_WORKER=>true)
catch e
    @assert e isa ArgumentError && occursin("funneled",e.msg)
end
@show seen[]
a = RunArtifact(;storage=:memory)
a.remote_image=true
reader = try
    read(TaskOutput(a), :execution)
    "unexpected read"
catch err
    sprint(showerror,err)
end
@show reader
MPI.Init(threadlevel=:funneled)
E=Base.get_extension(Octopus,:OctopusMPIExt)
for i=1:1000
    O._mp_allmax_impl!(ones(i),MPI.COMM_SELF)
end
bytes = sum((sum(sizeof,v) for v in values(E._MP_ALLSUM_BUFFERS)); init=0)
@show length(E._MP_ALLSUM_BUFFERS) bytes
f()=O._mp_open_communicator(O.MPIBackendTag())
c=f()
MPI.Finalize()
returned = try
   f() === c
catch err
    @assert occursin("finalized",sprint(showerror,err))
    false
end
@show returned
@assert seen[] == bytes == 0 && !returned && occursin("rank 0",reader)

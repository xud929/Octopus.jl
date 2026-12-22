using Octopus,MPI
@assert Base.get_extension(Octopus,:OctopusMPIExt)!==nothing
@show pathof(Octopus)
p = MultiProcessExecutionPolicy(ranks=1)
r = ReferenceParticle(:proton;E0=@knob(admit.control=TurnProgram([2.5e9,2.6e9])))
pair = ntuple(i -> Beam(10,p,Float64;reference=r,npart=1.e9,rng_id=96180+i),2)
task = StrongStrongTask((),();policy=p,reference_programs=(r,r))
held = Octopus._admit_storage!((pair[2].rep,))
a = ExecutionAudit()
try
    with_execution_audit(()->execute!(task,pair...),a)
    error("accepted conflict")
catch err
    occursin("coordinate storage",sprint(showerror,err)) || rethrow()
    println(sprint(showerror,err))
finally
    Octopus._release_storage!(held)
end
@assert task.next_turn[] == 0
@show count(r -> r.consumer === :multi_process_communicator,execution_receipts(a))

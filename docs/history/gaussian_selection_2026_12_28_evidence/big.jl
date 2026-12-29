using Octopus
const O = Octopus
# Wide reference must not inherit the hardware nodes.
spec = GaussianStrongBeamSpec{BigFloat}(; ns=1, beta=(1.,1.), sigma=(.00201,.002), kbb=1.e-4,
    field_evaluator=:quadrature)
rep = Phase6DRep((BigFloat[v] for v in (1e-4,0.,1e-4,0.,0.,0.))...)
el=compile_runtime(spec)
@assert el.requested_field_evaluator===:quadrature && el.field_evaluator===Val(:standard)
art = RunArtifact(; storage=:memory, append=true)
task=TrackingTask((spec,);policy=CPUThreadsExecutionPolicy(),artifact=art)
record=only(configuration_report(task,rep).gaussian_fields)
println("report ",record)
@assert record.requested===:quadrature && record.resolved===:standard
for i in 1:2
    a=with_execution_audit(()->execute!(task,rep;turns=1))
    f=only(r.values for r in execution_receipts(a) if r.consumer===:gaussian_field)
    @assert f.requested===:quadrature && f.field_evaluator===:standard
    println("receipt ",f)
end
fields=read(TaskOutput(art),:gaussian_fields)
println("artifact ",fields)
@assert fields.slot==[1,2] && fields.requested==fill("quadrature",2) && fields.actual==fill("standard",2)

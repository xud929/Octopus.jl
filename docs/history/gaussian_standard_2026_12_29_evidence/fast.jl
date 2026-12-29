using Octopus
O=Octopus
for method in (:standard,:quadrature,nothing)
    g=method===nothing ? DriftSpec(;L=1.) :
        GaussianStrongBeamSpec(;ns=1,kbb=1.e-9,beta=(1.,1.),sigma=(.001,.001),field_evaluator=method)
    task=TrackingTask((g,);policy=CPUThreadsExecutionPolicy(),loss_report=false)
    rep=Phase6DRep((fill(x,32) for x in (.0001,0.,.0001,0.,.002,0.))...)
    audit=with_execution_audit(()->execute!(task,rep;turns=1))
    fast=only(r.values.fast_path for r in execution_receipts(audit) if r.consumer===:tracking_turn_timing)
    log=[r.values.field_evaluator for r in execution_receipts(audit) if r.consumer===:gaussian_field]
    println((;method,fast,log))
end

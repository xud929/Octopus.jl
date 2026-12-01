using Octopus,Test,LinearAlgebra,Profile
expressions=Meta.parseall(read("test/suite/large_lattice_execution.jl",String)).args
for expression in expressions
    expression isa Expr && expression.head==:macrocall && expression.args[1]==Symbol("@testset") && break
    Core.eval(Main,expression)
end
for expression in expressions
    if expression isa Expr && expression.head==:macrocall && length(expression.args)>=3 &&
            expression.args[3]=="Large physical wrappers with opaque fields retain the compiler bound"
        try
            Core.eval(Main,expression)
        catch error
            error isa Test.TestSetException || rethrow()
            println("OPAQUE WRAPPER RED CONTROL FAILED AS EXPECTED")
        end
    end
end
function large_allocation_metric(label,n,f)
    f();f();GC.gc()
    run=@timed f()
    println("ALLOC-SCALE n=",n," operation=",label," bytes=",run.bytes," seconds=",run.time)
    flush(stdout)
end
function large_allocation_probe(n)
    spec=BeamLine("allocation_probe",ntuple(_ -> DriftSpec(L=.001),n)...)
    task=TrackingTask(spec;policy=CPUThreadsExecutionPolicy(threads=1),loss_report=false)
    rep=Phase6DRep(ntuple(_ -> zeros(1),6)...)
    ops=compile_runtime(spec).ops
    entries=Octopus._runtime_entries(task,rep)
    ctx=TrackingContext()
    policy=Octopus.ResolvedCPUExecutionPolicy(1)
    for (label,f) in (("update_line",()->Octopus.update_line(ops,ctx)),
            ("host_plan",()->Octopus._host_line_plan(ops)),
            ("runtime_entries",()->Octopus._runtime_entries(task,rep)),
            ("physics_line",()->Octopus._physics_line(entries)),
            ("check_window",()->Octopus._check_turn_window(ops,0,1)),
            ("provenance",()->Octopus._turn_modulation_entries(ops,1)),
            ("linearizable_runtime",()->Octopus._linearizable(ops)),
            ("linearizable_spec",()->Octopus._linearizable(spec)),
            ("describe_spec",()->Octopus._describe_map(spec)),
            ("admitted",()->Octopus._track_admitted!(rep,ops,1,policy,ctx)),
            ("execute",()->execute!(task,rep;turns=1)),
            ("matrix_runtime",()->one_turn_matrix(ops)),
            ("matrix_spec",()->one_turn_matrix(spec)))
        large_allocation_metric(label,n,f)
    end
    return (;spec,task,rep,ops,entries,ctx,policy)
end
const LARGE_ALLOCATION_PROBES=Dict(n=>large_allocation_probe(n) for n in (128,256,512,1024))
println("ALLOCATION LOCALIZATION READY; interactive process remains available")
flush(stdout)

function large_heterogeneous_allocation_probe(n)
    cell=(DriftSpec(L=.001),QuadrupoleSpec(L=.001,k1=.01),
        SextupoleSpec(L=.001,k2=.1),HKickerSpec(hkick=1e-8),
        CorrectorSpec(L=.001,hkick=1e-8),RFCavitySpec(frequency=1e8,strength=0.),
        CrabCavitySpec(frequency=1e8,strengthX=0.),MarkerSpec())
    spec=BeamLine("heterogeneous_allocation_probe",ntuple(i->cell[mod1(i,length(cell))],n)...)
    task=TrackingTask(spec;policy=CPUThreadsExecutionPolicy(threads=1),loss_report=false)
    rep=Phase6DRep(ntuple(_ -> zeros(1),6)...)
    runtime=compile_runtime(spec)
    ops=runtime.ops
    entries=Octopus._runtime_entries(task,rep)
    ctx=TrackingContext()
    policy=Octopus.ResolvedCPUExecutionPolicy(1)
    for (label,f) in (("hetero_update_line",()->Octopus.update_line(ops,ctx)),
            ("hetero_host_plan",()->Octopus._host_line_plan(ops)),
            ("hetero_runtime_entries",()->Octopus._runtime_entries(task,rep)),
            ("hetero_physics_line",()->Octopus._physics_line(entries)),
            ("hetero_line_hooks",()->Octopus._has_line_hooks(entries)),
            ("hetero_line_actions",()->Octopus._has_line_actions(entries)),
            ("hetero_requires_task",()->Octopus._requires_tracking_task(ops)),
            ("hetero_required_type",()->Octopus._required_beam_eltype(runtime)),
            ("hetero_constructor",()->Octopus.CompositeLine(ops)),
            ("hetero_compile",()->compile_runtime(spec)),
            ("hetero_knobs",()->Octopus._has_knob_parameters(spec)),
            ("hetero_check_window",()->Octopus._check_turn_window(ops,0,1)),
            ("hetero_provenance",()->Octopus._turn_modulation_entries(ops,1)),
            ("hetero_linearizable_runtime",()->Octopus._linearizable(ops)),
            ("hetero_linearizable_spec",()->Octopus._linearizable(spec)),
            ("hetero_describe_spec",()->Octopus._describe_map(spec)),
            ("hetero_admitted",()->Octopus._track_admitted!(rep,ops,1,policy,ctx)),
            ("hetero_execute",()->execute!(task,rep;turns=1)),
            ("hetero_matrix_runtime",()->one_turn_matrix(ops)),
            ("hetero_matrix_spec",()->one_turn_matrix(spec)))
        large_allocation_metric(label,n,f)
    end
    return (;spec,task,rep,ops,entries,ctx,policy,runtime)
end
const LARGE_HETEROGENEOUS_PROBES=Dict(n=>large_heterogeneous_allocation_probe(n) for n in (128,256,512,1024))
println("HETEROGENEOUS ALLOCATION LOCALIZATION READY")
flush(stdout)

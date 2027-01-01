using Octopus
O = Octopus
check(f) = try f(); :accepted catch e; e isa ArgumentError ? e.msg : typeof(e) end
function probe(method)
    reset_rng_id_counter!(70)
    s = LumpedRadSpec(name="R",damping_turns=(1,2,3),rng_id=170)
    l = Lattice(BeamLine("L",s))
    result = check(() -> with_overrides(l,"L/R" => (;rng_id=180,tracking_method=method)))
    println((method,result,O._rng_id_held_by(180,:lumped_radiation)))
    for write in (setproperty!,set_param!)
        println((method,write,check(() -> write(s,:tracking_method,method)),check(() -> compile_runtime(s))))
    end
end
foreach(probe,(0,Symplectic6DMap(),Damping6DMap()))
for method in (0,Damping6DMap(),Symplectic6DMap()), id in (0,190)
    reset_rng_id_counter!(70)
    spec = Linear6DSpec(beta1=(1.,1.,1.), dmu=(1.,1.,1.), particle_tunes=(nux=TuneDistribution(1:2),),tracking_method=method,rng_id=id)
    println((method,id,spec.rng_id,O._rng_id_held_by(spec.rng_id,:particle_tunes),check(() -> compile_runtime(spec))))
end

using Octopus
const O = Octopus
for T in (Float32,Float64)
    P(s)=O._cross_backend_in_precision(s,T)
    label = "added: girder of two bends, 3 m, x_offset 1e-4 (RV4-4)"
    g = only(O._rounding_instances(T;labels=[label])).element
    for tilt in (0.0,0.01), h in (0.05,2.5)
        line=P(BeamLine("members", DriftSpec(L=0.1),SBendSpec(L=1.0,h=h,b0=h);x_pitch=1e-7,ref_tilt=tilt))
        ops=O._rounding_compiled_ops(line)
        dec=O._rounding_declared_of(ops,T,O._rounding_spec_count(line);turns=1)
        println(T," ref_tilt=",tilt," h=",h," members=",length(dec.members)," wrapper=",dec.declared!==nothing)
    end
    clean=O._rounding_read(label,g,T;turns=3,cuda_series=deepcopy)
    println(T," girder ",clean.reference," verified=",clean.verified," alive=",clean.alive," violations=",clean.violations," suppressed=",length(clean.named))
    for x in clean.rows
        println(join((T,x.t,x.c,x.P,x.scale,x.d_cpu,x.d_cuda,x.cc),'\t'))
    end
    flush(stdout)
end

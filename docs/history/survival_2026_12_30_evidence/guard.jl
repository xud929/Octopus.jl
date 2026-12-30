using Octopus, Test
const O=Octopus
@testset "Retain member survival" begin
    for T in (Float32,Float64)
        P(s)=O._cross_backend_in_precision(s,T)
        firstq = QuadrupoleSpec(L=2.98, k1=2.5, nst=12, integrator_order=4)
        lastq = QuadrupoleSpec(L=2.98, k1=-2.5, nst=12, integrator_order=4)
        pair = P(BeamLine("compensated", firstq, lastq; x_offset=1e-7))
        @test O._lattice_survives(only(O._rounding_compiled_ops(pair)), 3) < O._LATTICE_SURVIVAL_THRESHOLD
        @test O._rounding_survival_turns(pair) == O._rounding_survival_turns(P(firstq)) == 1
        for (k1,k2) in ((0.375,-0.375),(0.1875,0.1875))
            a = MultipoleSpec(L=1.0, kn=(k1,), x_offset=0.0005)
            b = MultipoleSpec(L=1.0, kn=(k2,))
            line = P(BeamLine("cancel", a, b; y_offset=0.0005))
            op = only(O._rounding_compiled_ops(line))
            @show T k1 k2 O._rounding_survival_turns(P(a)) O._rounding_survival_turns(line)
            @show O._lattice_survives(first(op.inner.ops), 1) O._lattice_survives(op, 1)
            @show length(O._rounding_declared_members([op], T; turns=1))
            @test O._rounding_survival_turns(line)==0
        end
        for n in (4,8)
            q = QuadrupoleSpec(L=0.01, k1=0.1)
            line = P(BeamLine("chain", ntuple(_ -> q, n)...; x_offset=0.0005))
            op = only(O._rounding_compiled_ops(line))
            calls=Ref(0)
            probe(m,t)=(m===op && (calls[]+=1);O._lattice_survives(m,t))
            Base.ScopedValues.with(O._ROUNDING_SURVIVAL => probe) do
                O._rounding_declared_members([op], T; turns=1)
            end
            @show T n calls[]
            @test calls[] == 1
        end
    end
end

using Octopus, Test, Logging
const O = Octopus
function report(f, label)
    try
        x=f()
        println(label, " accepted ", typeof(x))
    catch e
        println(label, " ", sprint(showerror,e))
    end
end
report("missing id") do
    WhiteNoise(0.01)
end
report("zero id") do
    PinkNoise(0.01; rng_id=0)
end
report("complex refresh") do
    spec = ThinCrabCavitySpec{1,ComplexF64}(394e6; phase_noise=(WhiteNoise(0.01;rng_id=9121001),))
    op = compile_runtime(spec)
    println("complex compile ",typeof(op))
    O._update(op,TrackingContext())
end
report("distinct cells") do
    TrackingTask((ThinCrabCavitySpec{1}(394e6; phase_noise=(WhiteNoise(0.01;rng_id=9121002),)),
                  ThinCrabCavitySpec{1}(394e6; phase_noise=(SpectralNoise(0.01,(1/256,0.25),:flat;turns=256,rng_id=9121002),))))
end
report("33 harmonics") do
    compile_runtime(ThinCrabCavitySpec{33}(394e6; phase_noise=(PinkNoise(0.01;rng_id=9121003), ntuple(_ -> nothing,32)...)))
end
report("recording") do
    RunArtifact("unused";record_turn_values=true)
end

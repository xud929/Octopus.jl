# Julia 1.12.4, Octopus 0ca058ed. Generate pre-selector snapshots for a later tree.
using Octopus
for T in (Float32, Float64)
    width = TurnValue(Float32[0.001, 0.002]; name="sx", nominal=0.001)
    g = GaussianStrongBeamSpec{T}(; name="G", kbb=1.0e-6, ns=3, sigz=0.1,
                                      beta=(1.,1.),sigma=(width,Float32(0.002)))
    line = Lattice(BeamLine("PROGRAM", g); eltype=T)
    path = joinpath(@__DIR__, "old_$T.toml")
    if isempty(ARGS)
        write_machine(path, Machine(line))
    end
    back = read_machine(path)[:PROGRAM]
    spec = only(line_entries(back)).spec
    inputs=getparam(spec, :_turn_inputs)
    @assert turn_value(inputs.sigma[1], 1) === Float64(0.002f0)
    @assert !hasparam(spec,:field_evaluator)
    println(T," ",keys(inputs)," sx(1)=",turn_value(inputs.sigma[1],1))
end

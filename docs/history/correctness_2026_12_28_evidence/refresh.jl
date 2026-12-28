# Run in script mode, in a separate process for each tree.
include(joinpath(pwd(),"src","Octopus.jl"))
using .Octopus
const O = Octopus
function measured(f)
    f()
    return minimum((@allocated f()) for i in 1:10)
end
function probe(T, scale)
    q = TurnValue([0.017,-0.021];nominal=0.014,name="map drive")
    specs = (ElementSpec{:crab_dispersion}(; numeric_type=T,zeta2=q),
             MomentumDispersionSpec{T}(eta1=-q,eta3=scale),
             XYCouplingSpec{T}(r1=.2,r2=q,r3=-.02,mode=XY_MODEB),
             ElementSpec{:chromaticity_kick}(;numeric_type=T,xi=(scale,q),beta=(1.5,2+q,9),
                 alpha=(q,.3),zeta=(0,q,0,0),eta=(0,0,0,-q),R=(.1,0,q,.2),form=2),
             LorentzBoostSpec{T}(q),
             PatchSpec{T}(dx=2e-5,angle_s=.002,t_offset=.001q,convention=:madx),
             RevLorentzBoostSpec{T}(angle=q))
    for spec in specs
        w = compile_runtime(spec)
        row = O._TurnRow()
        f = O._turn_realiser(row,spec,w.base,nothing,nothing)
        O._fill_turn_row!(row,1)
        measuremap(T,O.kind(spec),f,w.base)
    end
end
function measuremap(T,kind,f,b)
    bytes=measured(()->(f(b,nothing);nothing))
    println(T," ",kind," refresh bytes ",bytes)
    if b isa ChromaticityKick
        println("  zeta check alone ",measured(()->(O._check_turn_coefficients(b.zeta,O._CRAB_DISPERSION_OBJECT_KEYS);nothing)))
        println("  eta check alone ",measured(()->(O._check_turn_coefficients(b.eta,O._MOMENTUM_DISPERSION_OBJECT_KEYS);nothing)))
    end
end
scale = @knob ec_turn.scale = 0.9
for T in (Float32,Float64)
    probe(T, scale)
end

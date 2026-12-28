using Octopus
const O = Octopus
for s in ((DriftSpec(L=2), DriftSpec(L=1)), (SBendSpec(L=2,angle=.5), DriftSpec(L=1)))
    println(survey(s))
end
for T in (Float32, Float64)
    p = ntuple(i -> T(i/1e4),6)
    chrom = ChromaticityKickSpec{T}(xi=(1,2),beta=(1,2,0),alpha=(.2,.3,3))
    xy = XYCouplingSpec{T}(r2=.03,r3=.02)
    rad = LumpedRadSpec{T}(damping_turns=(1,2,Inf),emit=(0,1,0),rng_id=61903)
    crab = ThinCrabCavitySpec{1,T}(1e8;strengthX=(.1,))
    line = (compile_runtime(chrom),compile_runtime(xy),compile_runtime(crab))
    for op in (line...,compile_runtime(rad))
        println(op(TrackingContext(;seed=20261220),1,p...))
    end
    r = Phase6DRep(map(x->[x],p)...)
    track!(r,line,2)
    println(r[1], O.CompositeLine(line)(p...))
    dest = Phase6DRep(ntuple(_->zeros(T,1),6)...)
    O.apply_action!(BeamSwapAction(()->r),TrackingContext(),dest)
    println(dest[1])
end
m = one_turn_matrix((compile_runtime(DriftSpec(L=2)),compile_runtime(DriftSpec(L=1))))
println(m.matrix)

# Run from the project root after the regular grid, with the same affinity.
# Compare the ordinary static route to a constant program moving physical
# placements. Track 36 timed turns in alternating six-turn calls, then six
# single-turn calls. Keep all samples and both digests. Report any device
# differences separately. A host map or CPU trajectory mismatch stops the run.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
function placed(T,shape,live)
    v = live ? TurnProgram([0.002];name="alignment") : .002
    drift = DriftSpec{T}(L=.01)
    if shape === :nested
        member = SBendSpec{T}(L=.1,h=.05,b0=.05,ref_tilt=v)
        girder = BeamLine("girder",member,drift; x_offset=v*.01,y_pitch=v*.005,
                          misalign_convention=:madx)
        return (drift, BeamLine("P",girder,drift;x_offset=.0001), drift)
    end
    lens = ThinQuadrupoleSpec{T}(k1l=.0001,x_offset=v*.01,tilt=v,ref_tilt=-v)
    return ntuple(i -> i <= 20 && isodd(i) ? lens : drift,40)
end

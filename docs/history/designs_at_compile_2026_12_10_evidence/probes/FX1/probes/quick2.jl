include("lib.jl")
function onaxis(op, turns)
    rep = Phase6DRep([0.0],[0.0],[0.0],[0.0],[0.0],[0.0])
    xs = Float64[]
    for t in 1:turns
        track!(rep, (op,), 1; policy=CPUThreadsExecutionPolicy())
        push!(xs, coordinate_arrays(rep)[1][1]); push!(xs, coordinate_arrays(rep)[2][1])
    end
    xs
end
for (a, nst, k1, kf) in ((0.6, 3, -3.0, 1.0), (0.3, 1, -2.0, 1.0), (1.4, 1, -2.0, 1.0), (0.1, 3, -3.0, 1.0), (0.1, 3, 1.0, 1.0), (0.3,6,1.0,1.0), (0.3,2,-2.0,0.6))
    op = compile(dkspec(angle=a, nst=nst, k1=k1, kfac=kf), Float64)
    ex = compile(exactspec(angle=a, nst=nst, k1=k1, kfac=kf), Float64)
    println("a $a nst $nst k1 $k1 kf $kf dk (x,px per turn) ", round.(onaxis(op, 5); sigdigits=3), "\n      exact ", round.(onaxis(ex, 5); sigdigits=3))
end

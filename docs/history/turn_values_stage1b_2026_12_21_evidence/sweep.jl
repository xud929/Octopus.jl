using Octopus, Test,Random
const O=Octopus
println((pathof(O),VERSION, Base.JLOptions().check_bounds, Threads.nthreads(), DEPOT_PATH[1]))
function sweep(T, cfg, vals)
    table = TurnValue(vals; name="q")
    make(q) = SBendSpec{T}(;L=0.19, h=0.1, cfg..., b0=q[1], kn=(q[2],q[3]), ks=(q[4],),
            e1=q[5], e2=q[5], hface1=q[5], fint1=q[6],hgap1=q[7],fint2=q[7],hgap2=q[8],
            wedge_coeff=(q[8],q[9]),va=q[2],vs=q[3])
    spec=make(ntuple(i->table[i],size(vals,2)))
    w=compile_runtime(spec)
    row=O._TurnRow()
    f=O._turn_realiser(row,spec,w.base,nothing,nothing)
    @test isbits(w.base)
    @test O._turn_numeric(w.base) === compile_runtime(make(ntuple(i->0.,size(vals,2))))
    seen=Set{DataType}()
    for n in axes(vals,1)
        O._fill_turn_row!(row,n-1)
        op=f(w.base,nothing)
        numeric=O._turn_numeric(op)
        target=compile_runtime(make(vals[n,:]))
        @test numeric === target
        push!(seen,typeof(numeric))
    end
    println((T,cfg,rows=size(vals,1),types=length(seen),variants=length(typeof(w.base).parameters[1]),bytes=sizeof(w.base)))
    flush(stdout)
end
rng=MersenneTwister(20122026)
values=rand(rng,(-0.,0.,0.1,-0.1,0.09,0.05,-0.01,0.03),64,9)
for i in 1:4, j in 0:8
    values[8i+j,1:j].=0.0
end
for T in (Float32,Float64), cfg in ((;bend_model=:exact,fringe=:all,bend_fringe=true,bend_fringe_model=:sad,nst=2,curved_order=4),
                                     (;bend_model=:drift_kick,fringe=:all,bend_fringe=false,nst=3,curved_order=3))
    sweep(T,cfg,values)
end

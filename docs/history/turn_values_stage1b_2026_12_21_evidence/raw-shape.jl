using Octopus
const O=Octopus
println((pathof(O),VERSION,Threads.nthreads(),Base.JLOptions().check_bounds))
for k in (:xi,:beta,:alpha)
    extra(q) = k === :xi ? (1.,2.,q) : (1.,2.,3.,q)
    function build(x)
        kw=NamedTuple{(k,)}((extra(x),))
        return ElementSpec{:chromaticity_kick}(;xi=(1.,2.), beta=(1.,2.),kw...)
    end
    println("static ",k," stale = ",compile_runtime(build(0.))===compile_runtime(build(1.)))
    try
        spec=build(TURN)
        w=compile_runtime(spec)
        row=O._TurnRow()
        f=O._turn_realiser(row,spec,w.base,nothing,nothing)
        O._check_turn_readers(spec,row.readers,"probe")
        O._fill_turn_row!(row,1)
        println("moving ",k," stale = ",w.base===f(w.base,nothing))
    catch e
        println("moving ",k," refused ",sprint(showerror,e))
    end
end

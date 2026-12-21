using Octopus
include("newcases.jl")
function probe(T)
    x=TurnValue([0.013];nominal=0.01,name="input")
    function check(make,more=())
        a,b = make(0.01), make(0.013)
        y,z = compile_runtime(a),compile_runtime(b)
        @assert y !== z
        try
            d = make(x)
            w = compile_runtime(d)
            println(T," ",kind(d)," supported ",typeof(w))
        catch err
            println(T," ",kind(a)," ",sprint(showerror,err))
        end
    end
    _tv_more_cases(check,T)
end
foreach(probe,(Float32,Float64))

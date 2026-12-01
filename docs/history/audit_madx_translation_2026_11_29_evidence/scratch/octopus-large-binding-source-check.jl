using Octopus,Test,LinearAlgebra
expressions=Meta.parseall(read("test/suite/large_lattice_execution.jl",String)).args
for expression in expressions
    expression isa Expr && expression.head==:macrocall && expression.args[1]==Symbol("@testset") && break
    Core.eval(Main,expression)
end
target=only(filter(expression -> expression isa Expr && expression.head==:macrocall &&
    length(expression.args)>=3 && expression.args[3]==
    "Large flat and owned binding preserves callback order and linear allocation",expressions))
probe=_large_line_binding_fixture(256,false)
long_method=which(Octopus._map_tuple_bounded,Tuple{typeof(identity),typeof(probe.entries)})
Base.delete_method(long_method)
red_failed=false
try
    Core.eval(Main,target)
catch error
    error isa Test.TestSetException || rethrow()
    global red_failed=true
end
function source_declaration_name(expression)
    expression isa Expr || return nothing
    expression.head==:macrocall && return source_declaration_name(last(expression.args))
    expression.head in (:function,:(=)) || return nothing
    signature=expression.args[1]
    while signature isa Expr && signature.head in (:where,:(::))
        signature=signature.args[1]
    end
    return signature isa Expr && signature.head==:call ? signature.args[1] : nothing
end
for expression in Meta.parseall(read("src/track/Track.jl",String)).args
    source_declaration_name(expression)===:_map_tuple_bounded && Core.eval(Octopus,expression)
end
red_failed || error("the former Base.map strategy did not expose its binding allocation regression")
println("FORMER BASE.MAP BINDING CONTROL FAILED AS EXPECTED")
Base.invokelatest(Core.eval,Main,target)
for owned in (false,true),n in (256,512)
    p=_large_line_binding_fixture(n,owned)
    println("BIND-AFTER n=",n," owned=",owned," bytes=",_large_line_bind_bytes(p))
end
for expression in Meta.parseall(read("test/suite/core.jl",String)).args
    if expression isa Expr && expression.head==:macrocall && length(expression.args)>=3 &&
            expression.args[3]=="No method grows a Core.Box outside the argued allowlist"
        Core.eval(Main,expression)
    end
end
println("BIND SOURCE CHECK PASS")

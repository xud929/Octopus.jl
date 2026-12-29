# Additional callable methods invisible to methods(binding) on the Octopus module.
using Octopus
const O=Octopus
hasbox(ex) = ex isa GlobalRef ? (ex.mod===Core && ex.name===:Box) :
                   ex isa Expr ? any(hasbox,ex.args) : false
function census()
    named=Set{Method}()
    additional=Set{Method}()
    for name in names(O;all=true,imported=true)
        isdefined(O,name) || continue
        f=try getfield(O,name) catch; continue end
        f isa Union{Function,Type} || continue
        f isa Core.Builtin && continue
        for m in try methods(f) catch; () end
            m.module===O && push!(named,m)
        end
        f isa Type && f <: Function && parentmodule(f)===O || continue
        for mm in Base._methods_by_ftype(Tuple{f,Vararg{Any}},-1,Base.get_world_counter())
            m=mm.method
            m.module===O && push!(additional,m)
        end
    end
    println("named ",length(named)," callable ",length(additional)," new ",length(setdiff(additional,named)))
    for m in sort!(collect(setdiff(additional,named));by=x->(x.file,x.line))
        boxed=any(hasbox,Base.uncompressed_ir(m).code)
        if boxed || occursin("luminous",string(m.name))
            println("box=",boxed," ",m.name," ",basename(string(m.file)),":",m.line)
        end
    end
end
census()

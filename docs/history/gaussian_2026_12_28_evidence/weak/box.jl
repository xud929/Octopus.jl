# Reach the luminous worker closure by its call signature, compare to
# methods(binding) in the suite's module scan.
using Octopus
const O=Octopus
hasbox(ex) = ex isa GlobalRef ? (ex.mod===Core && ex.name===:Box) :
                   ex isa Expr ? any(hasbox,ex.args) : false
function main()
    for name in names(O;all=true,imported=true)
        occursin("_track_fused_luminous!",string(name)) || continue
        isdefined(O,name) || continue
        f=getfield(O,name)
        f isa Type && f <: Function || continue
        ms=Base._methods_by_ftype(Tuple{f,Vararg{Any}},-1,Base.get_world_counter())
        for mm in ms
            m=mm.method
            m.module===O || continue
            code=Base.uncompressed_ir(m)
            println(name," ",m.line," box=",any(hasbox,code.code),
                    " scanned_as_binding=",m in methods(f))
        end
    end
end
main()
function census()
    named=Set{Method}()
    callable=Set{Method}()
    for name in names(O;all=true,imported=true)
        isdefined(O,name) || continue
        f=try getfield(O,name) catch; continue end
        f isa Union{Function,Type} || continue
        f isa Core.Builtin && continue
        for m in try methods(f) catch; () end
            m.module===O && push!(named,m)
        end
        f isa Type && f <: Function && occursin("_track_fused_luminous!",string(name)) || continue
        for mm in Base._methods_by_ftype(Tuple{f,Vararg{Any}},-1,Base.get_world_counter())
            m=mm.method
            m.module===O && push!(callable,m)
        end
    end
    for m in sort!(collect(callable);by=x->x.line)
        println("luminous member ",m.name," line=",m.line," box=",any(hasbox,Base.uncompressed_ir(m).code),
                " present_in_module_scan=",m in named)
    end
end
census()

using Octopus
const O = Octopus
callees(op, ::Type{T}) where {T} = begin
    names = Set{Symbol}()
    todo = Any[Tuple{typeof(O.track_particle),Symplectic6DMap,typeof(op),ntuple(_ -> T, 6)...}]
    seen = Set{Any}()
    while !isempty(todo)
        sig = pop!(todo)
        sig in seen && continue
        push!(seen, sig)
        for (ci, _) in Base.code_typed_by_type(sig; optimize=true, debuginfo=:source)
            stack = Any[ci.debuginfo]
            while !isempty(stack)
                di = pop!(stack)
                di.def isa Core.MethodInstance && di.def.def isa Method && push!(names, di.def.def.name)
                println(typeof(di.def), " ", di.def isa Symbol ? di.def : "")
                append!(stack, di.edges)
            end
        end
    end
    return names
end
println(callees(compile_runtime(DriftSpec(L=0.6)), Float64))
println(callees(compile_runtime(SBendSpec(L=0.6, angle=0.03)), Float64))

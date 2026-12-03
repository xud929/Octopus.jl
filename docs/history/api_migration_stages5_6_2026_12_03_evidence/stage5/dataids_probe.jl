# Bare-Julia probe: what Base.dataids reports for the shapes a Phase6DRep may hold.
x = collect(1.0:8.0); y = copy(x)
v1 = view(x, 1:4); v2 = view(x, 5:8); vi = view(x, [1, 3])
r = reshape(x, 2, 4); w = unsafe_wrap(Array, pointer(x), 8)
ri = reinterpret(Float32, x)
println("VERSION ", VERSION)
for (name, a) in (("x", x), ("copy y", y), ("view 1:4", v1), ("view 5:8", v2), ("view [1,3]", vi),
                  ("reshape", r), ("unsafe_wrap", w), ("reinterpret", ri))
    println(rpad(name, 12), " dataids=", Base.dataids(a), " mightalias(x,.)=", Base.mightalias(x, a))
end
println("equal numbers alias? ", Base.mightalias(x, y), " (x == y: ", x == y, ")")
println("disjoint views of one parent alias? ", Base.mightalias(v1, v2))
println("methods(Base.dataids) count ", length(methods(Base.dataids)))

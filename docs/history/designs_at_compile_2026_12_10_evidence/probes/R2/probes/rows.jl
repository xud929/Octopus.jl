# R2 probe: the regime table's rows: route and class (measured, bound) per row, both precisions; diff the trees.
using Octopus
const O = Octopus
for T in (Float64, Float32), r in O._cross_backend_regime_instances(T)
    el = r.element
    el isa O.AbstractElementSpec || continue
    op = Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        compile_runtime(el)
    end
    c = O._tracked_rounding_class(op)
    inner = op
    while inner isa O.MisalignedElement || inner isa O.RefTilted
        inner = inner.inner
    end
    rt = inner isa O.LatticeMagnet ? typeof(inner).parameters[9] : :na
    println(T, " | ", r.label, " | route ", rt, " | measured ", c.measured, " | bound ", O._cross_backend_bound(c, T))
end

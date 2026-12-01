p=LARGE_HETEROGENEOUS_PROBES[256]
println("NESTED METHODS ",methods(Octopus._line_has_nested_tuple))
println("NESTED SELECTED ",which(Octopus._line_has_nested_tuple,Tuple{typeof(p.ops)}))
println("ANY METHODS ",methods(Octopus._any_host_bounded))
println("NESTED LOWERED ",code_lowered(Octopus._line_has_nested_tuple,Tuple{typeof(p.ops)}))
println("DIRECT ANY BYTES ",@allocated Octopus._any_host_bounded(op->op isa Tuple,p.ops))
println("DIRECT ANY REPEAT BYTES ",@allocated Octopus._any_host_bounded(op->op isa Tuple,p.ops))
println("NESTED LATEST BYTES ",@allocated Base.invokelatest(Octopus._line_has_nested_tuple,p.ops))
flush(stdout)

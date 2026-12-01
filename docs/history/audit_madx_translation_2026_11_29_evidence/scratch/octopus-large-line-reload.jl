function _large_declaration_name(expression)
    expression isa Expr || return nothing
    expression.head==:macrocall && return _large_declaration_name(last(expression.args))
    expression.head in (:function,:(=)) || return nothing
    signature=expression.args[1]
    while signature isa Expr && signature.head in (:where,:(::))
        signature=signature.args[1]
    end
    return signature isa Expr && signature.head==:call ? signature.args[1] : nothing
end
for (file,names) in (("src/track/Track.jl",Set((:_any_host_bounded,:_requires_tracking_task))),
        ("src/elements/aperture.jl",Set((:_requires_tracking_context,))),
        ("src/elements/beam_line.jl",Set((:_line_has_nested_tuple,:_required_beam_eltype,:_required_line_beam_eltype))),
        ("src/track/phase6d_track.jl",Set((:_host_line_type_weight,:_host_fusion_large))))
    for expression in Meta.parseall(read(file,String)).args
        _large_declaration_name(expression) in names || continue
        Core.eval(Octopus,expression)
    end
end
println("HOST WALKER METHODS RELOADED; constructor source will be checked in a fresh process")
flush(stdout)

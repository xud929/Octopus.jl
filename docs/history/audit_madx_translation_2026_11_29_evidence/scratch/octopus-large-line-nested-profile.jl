Base.@nospecializeinfer function _nested_check_trial(@nospecialize(ops::Octopus._LongHostTuple))
    for i in 1:length(ops)
        getfield(ops,i) isa Tuple && return true
    end
    return false
end
_nested_predicate_trial(op) = op isa Tuple
Base.@nospecializeinfer _nested_named_trial(@nospecialize(ops::Octopus._LongHostTuple)) =
    Octopus._any_host_bounded(_nested_predicate_trial,ops)
for n in (256,512,1024)
    p=LARGE_HETEROGENEOUS_PROBES[n]
    large_allocation_metric("nested_direct_trial",n,()->_nested_check_trial(p.ops))
    large_allocation_metric("nested_named_trial",n,()->_nested_named_trial(p.ops))
end
p=LARGE_HETEROGENEOUS_PROBES[256]
Octopus._line_has_nested_tuple(p.ops)
Profile.Allocs.clear()
Profile.Allocs.@profile sample_rate=1.0 Octopus._line_has_nested_tuple(p.ops)
allocation_profile=Profile.Allocs.fetch()
for allocation in sort(allocation_profile.allocs;by=a->a.size,rev=true)[1:3]
    println("NESTED ALLOCATION size=",allocation.size," type=",sprint(show,allocation.type;context=:limit=>true))
    for frame in allocation.stacktrace
        occursin("/src/",String(frame.file)) && println(frame)
    end
end
flush(stdout)

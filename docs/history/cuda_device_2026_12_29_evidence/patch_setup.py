from pathlib import Path
import sys
root=Path(sys.argv[1])
f=root/'src/track/Track.jl'
s=f.read_text()
a='''        @nospecialize(entries::_LongHostTuple)) where {F}
        Base.@noinline
        mapped'''.replace("        ","\t\t",1).replace("\n        ","\n\t")
assert s.count(a)==1
s=s.replace(a,'''\t\t@nospecialize(entries::_LongHostTuple)) where {F}
\treturn _map_tuple_indexed(mapper, entries)
end

# Also used for kernel arguments below the host fusion limit, where the
# generic tuple map already allocates one copy of the tuple per entry.
Base.@nospecializeinfer function _map_tuple_indexed(mapper::F,
\t\t@nospecialize(entries::Tuple)) where {F}
\tBase.@noinline
\tmapped''')
f.write_text(s)
f=root/'src/tasks/turn_segments.jl'
s=f.read_text()
a='mutable struct _DevicePiece{H,D}'
assert s.count(a)==1
s=s.replace(a,'''# Adapt 4.7 maps a long tuple with Base.map. At 32 or more entries
# that can box the whole tuple at every index. Keep one CUDA adaptor
# for the complete argument and apply it to the same members in order.
# External callables may define their own adaptation for a tuple.
struct _SegmentInput
    ops::Tuple
end
Adapt.adapt_structure(to, input::_SegmentInput) =
    _map_tuple_indexed(Adapt.adapt(to), input.ops)

_foreign_segment_entry(x) = !(x isa AbstractTrackOp && parentmodule(typeof(x)) === (@__MODULE__))
Base.@nospecializeinfer function _convert_segment(@nospecialize(ops::Tuple))
    if length(ops) >= 32 && !_any_host_bounded(_foreign_segment_entry, ops)
        return CUDA.cudaconvert(_SegmentInput(ops))
    end
    return CUDA.cudaconvert(ops)
end

'''+a)
a='''        ops = elems[bounds[j]:bounds[j+1]-1]
        converted = CUDA.cudaconvert(ops)
        isbits(converted) || return nothing
        n = _cuda_resolve_fused_blocks(policy,rep,ops,1,ctx)
        push!(pieces,_DevicePiece(ops,_DeviceLine(converted),n))'''
assert s.count(a)==1
s=s.replace(a,'''        ops = length(plan.starts) == 1 ? elems : elems[bounds[j]:bounds[j+1]-1]
        converted = _convert_segment(ops)
        isbits(converted) || return nothing
        # Query occupancy with the actual launch argument. Passing the
        # original host tuple here would adapt it a second time.
        ready = _DeviceLine(converted)
        n = _cuda_resolve_fused_blocks(policy,rep,ready,1,ctx)
        push!(pieces,_DevicePiece(ops,ready,n))''')
f.write_text(s)

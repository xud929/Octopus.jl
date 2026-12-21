# A local failure should reach the vote even when the exception is
# an explicit interrupt from a user iterator. No launcher in this probe.
using Octopus, Test
const O = Octopus
t = TrackingTask((CorrectorSpec(hkick=TurnValue(n->throw(InterruptException());name="interrupt",nominal=0)),))
O._runtime_entries(t)
@eval O begin
    _mp_nranks() = 2
    const _tv3_votes = Bool[]
    function _agree_turn!(plan, ok, turn)
        push!(_tv3_votes,ok)
        throw(ArgumentError("interrupted vote"))
    end
end
try
    O._refresh_plan!(O._turn_plan(t),nothing,0)
catch e
    @show e
end
@test O._tv3_votes == [false]

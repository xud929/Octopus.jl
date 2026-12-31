# From the root of either tree, run in a fresh process with this same file:
# julia --startup-file=no --project=. --threads=4 PATH/probe.jl > sample.toml
# Float64 CPU, one particle per beam. Each accepted turn n adds gain*(n+1)/1024
# to px and max(n-1,0)/1024 to py. All sums are exact. Compare the TOML with
# verify.py, including the baseline refusals, positions, delay rings and owners.
using Octopus, SHA, TOML

const ROOT = pkgdir(Octopus)
@assert realpath(ROOT) == realpath(dirname(first(Base.load_path()))) && isempty(ARGS) && Threads.nthreads() == 4
const FILES = ("Project.toml", "Manifest.toml", "src/knobs/turn_generators.jl",
    "src/knobs/turn_values.jl", "src/tasks/turn_buffer.jl", "src/tasks/turn_plan.jl",
    "src/tasks/Tasks.jl", "src/tasks/strongstrong/interface.jl", "src/elements/thin_elements.jl",
    "src/tasks/ExecutionMeasurement.jl", "src/policies/Policies.jl")
digest(path) = bytes2hex(sha256(read(path)))
sources() = Dict(name => digest(joinpath(ROOT,name)) for name in FILES)
const BEFORE = sources()

# Mutate only the returned iterator state. A shallow copy would be visible.
struct Steps end
function Base.iterate(::Steps, state=[0])
    state[1] += 1
    return only(state)/1024, state
end

function aliases(v, a)
    x,y,p,q = deepcopy((v,a,v.source,a.source))
    b,c,d,e = deepcopy((v.source,a.source,v,a))
    return [x.source.owner === y.source.owner, p.owner === q.owner, x.source.owner === p.owner,
            d.source.owner === e.source.owner, b.owner === c.owner, d.source.owner === b.owner]
end

plans(t::TrackingTask) = (Octopus._turn_plan(t),)
plans(t::StrongStrongTask) = ntuple(i -> Octopus._strong_strong_cache(t,i)[][1].turn_plan,2)
sequence(t) = only(values(t.turn_streams.committed))
# The baseline used a Ref to store the claimant.
claim(key) = key isa Ref ? key[] : key.token
function snapshot(t, beams, declaration)
    s = t.turn_streams
    h = sequence(t)
    key = only(keys(s.committed))
    inputs = [x for p in plans(t) for x in p.row.inputs]
    return (; cursor=t.next_turn[], position=h.next, state=only(something(h.state)),
        ring=only.(h.history), key_matches=key === h.source.owner,
        declared=key === declaration, owns=claim(key) === s.token,
        bound=count(x -> x.owner === declaration, inputs), inputs=length(inputs),
        clean=isempty(s.pending) && isempty(s.claimed) && isempty(s.plans) && s.reserved == 0,
        phase=[collect(map(only,coordinate_arrays(b))) for b in beams])
end

function advance(t, beams, turns; start_turn=nothing)
    audit = Octopus.ExecutionAudit()
    verdict = "ok"
    try
        with_execution_audit(() -> execute!(t,beams...;turns,start_turn),audit)
    catch err
        err isa ArgumentError || rethrow()
        verdict = err.msg
    end
    receipts = [r for r in execution_receipts(audit) if r.consumer === :turn_values]
    observed = map(receipts) do r
        a = r.values
        @assert a.active && r.backend === CPUThreadsBackend
        [a.beam,a.first_turn,a.turns,a.requested_turn_value_buffer,a.lookahead,a.fills]
    end
    return (; verdict, observed)
end

function experiment(gain, paired, buffer, copy_first)
    set_knob!(gain,1.)
    policy = CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=buffer)
    v = TurnValue(Steps();name="steps",nominal=0.)
    owner = v.source.owner
    line() = (KickerSpec(hkick=gain*v,vkick=delay(v,2)),)
    t = paired ? StrongStrongTask(line(),line();policy,loss_report=false) :
                 TrackingTask(line();policy,loss_report=false)
    beams = ntuple(_ -> Beam(Phase6DRep(ntuple(_ -> [0.],6)...),policy),paired ? 2 : 1)
    entrance = advance(t,beams,3)
    c, copies = deepcopy(t), deepcopy(beams)
    function both()
        h,k = sequence(t), sequence(c)
        return (; live=snapshot(t,beams,owner), copy=snapshot(c,copies,owner),
            separate=t.turn_streams.token !== c.turn_streams.token && h !== k &&
                     h.history !== k.history && something(h.state) !== something(k.state),
            original_claim=claim(owner) === t.turn_streams.token)
    end
    initial = both()
    events = NamedTuple[]
    function step(copy, turns; start=nothing)
        task, bunches = copy ? (c,copies) : (t,beams)
        old = plans(task)
        result = advance(task,bunches,turns;start_turn=start)
        replaced = map(!==,old,plans(task))
        push!(events,(; actor_is_copy=copy, replaced, result..., both()...))
    end
    for copy in (copy_first,!copy_first)
        step(copy,2)
    end
    set_knob!(gain,2.)
    for copy in (copy_first,!copy_first)
        step(copy,1)
    end
    step(true,1)                  # retry against the rebuilt cache
    step(true,1;start=0)          # cannot reset a claimed declaration
    step(false,1)                 # the owner can still continue
    return (; paired,buffer,copy_first,entrance,initial,events)
end

plain(x::NamedTuple) = Dict(String(k) => plain(v) for (k,v) in pairs(x))
plain(x::Union{Tuple,AbstractVector}) = [plain(v) for v in x]
plain(x) = x

gain = @knob generator_probe_gain = 1.
v = TurnValue(Steps();name="steps",nominal=0.)
walk = RandomWalk(1e-6;rng_id=41)
ou = OrnsteinUhlenbeck(1e-6,40;rng_id=42)
alias(v) = TurnValue(v;name="alias",nominal=2)
runs = [experiment(gain,p,k,first) for p in (false,true) for k in (0,2) for first in (false,true)]
@assert sources() == BEFORE
TOML.print(stdout,plain((; julia=string(VERSION), threads=Threads.nthreads(), sources=BEFORE,
    probe=digest(@__FILE__), iterator=aliases(v,v), walk=aliases(walk,alias(walk)),
    ou=aliases(ou,alias(ou)), runs)); sorted=true)

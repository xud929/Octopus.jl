## U2 — Turn-plan lifecycle and MPI agreement

Read-only review of the stage 3 diff against `13d2dd29`. I read `src/tasks/{turn_buffer,turn_plan,turn_record}.jl` and `src/knobs/{turn_values,turn_generators}.jl` in full, the changed portions and relevant callers in `Tasks.jl`, `strongstrong/interface.jl`, `ExecutionMeasurement.jl`, `RunArtifact.jl`, `turn_segments.jl`, `turn_noise.jl`, `Policies.jl`, `Beam.jl`, `Knowledge.jl`, `crab_cavity.jl`, `Contracts.jl` and `ext/OctopusMPIExt.jl`. I compared D2, D6, D9, D12 and D16 with the changed turn modulation, reference preparation, policy and MPI tests. `git diff --check 13d2dd29` exited 0. All predictions below are static leads. I ran no Julia, MPI, CUDA, contract or performance checks during the reserved timing run.

### LEAD U2-1 [Moderate, confidence high] src/tasks/turn_buffer.jl:71
Claim: Adding a one-turn delay after three direct turns refuses a contiguous window despite retaining the needed sample.
Mechanism: The original ring has capacity 1 and holds turn 2. Increasing the lag to 1 requires the entire prefix by `length(h.history) == h.next`, even though every required earlier sample is present. Increasing an existing delay by one has the same issue.
Repro: Run the CPU script below with `julia --project=. /tmp/u2.jl`. Expect an insufficient-history error at turn 3 where the field should be `0.003`.

### LEAD U2-2 [Moderate, confidence high] src/tasks/turn_buffer.jl:145
Claim: A rejected owner can retain an allocated chunk and pending iterator state in the cached plan.
Mechanism: Allocation and binding precede reservation. Both cleanup scopes start later at `Tasks.jl:1675` and `strongstrong/interface.jl:4645`. The outer `finally` clears `streams.pending` correctly but leaves the plan’s matrix and generator references alive. The allocation can reach 64 MiB per refused `:auto` task.
Repro: The CPU script should print `(56, 1, 0)` after the competing owner refusal. Released storage should give `(0, 0, 0)`.

### LEAD U2-3 [Moderate, confidence high] src/tasks/turn_buffer.jl:290
Claim: An in-window expression change with the same source roster can misreport bytes or exceed the automatic budget.
Mechanism: `_carry_turn_buffer!` keeps the old matrix and width. `turn_plan.jl:307–314` multiplies that width by the final row size. On a later refill `turn_buffer.jl:234–236` resizes using the old width, without recomputing the automatic bound.
Repro: The CPU script should print `(48, 96)` for allocated and reported bytes. The reference and phase begin with two registers and `2*x` adds two more. The only chunk was allocated before that change.

```julia
using Octopus
rep() = Phase6DRep(ntuple(_ -> zeros(2), 6)...)
cavity(x) = ThinCrabCavitySpec{1}(394e6; strengthX=(1e-4,), phase=(x,))
source() = TurnValue((0.001*i for i in 1:20); name="seq", nominal=0.)
p = CPUThreadsExecutionPolicy(turn_value_buffer=7)
v = source()
c = cavity(v)
t = TrackingTask((c,); policy=p)
b = rep()
execute!(t,b; turns=3)
other = TrackingTask((c,); policy=p)
try
    execute!(other,rep(); turns=7)
catch e
    @show e
end
q = Octopus._turn_plan(other)
println((sizeof(q.buffer.data), length(q.row.generators), length(other.turn_streams.pending)))
set_param!(c,:phase,(delay(v,1),))
try
    execute!(t,b)
catch e
    @show e
end

struct U2Change{F} <: Octopus.AbstractBeamAction
    f::F
end
function Octopus.apply_action!(a::U2Change, ctx::TrackingContext, rep)
    ctx.turn == 1 && a.f()
    nothing
end
energy = @knob u2probe.energy = TurnProgram([2.5e9,2.51e9,2.52e9])
ref = ReferenceParticle(:proton; E0=energy)
x = source()
spec = cavity(x)
allocated = Ref(0)
act = U2Change() do
    allocated[] = sizeof(Octopus._turn_plan(task).buffer.data)
    set_param!(spec,:phase,(2*x,))
end
task = TrackingTask((spec,); policy=p, reference_program=ref, hooks=(act,))
beam = Beam(16,p,Float64; reference=ref, npart=1e10, emit=(1e-8,1e-9,1e-4), rng_id=1)
audit = with_execution_audit(() -> execute!(task,beam; turns=3))
r = only(r.values for r in execution_receipts(audit) if r.consumer === :turn_values)
println((allocated[],r.bytes))
```

### LEAD U2-4 [Major, confidence high] src/tasks/turn_plan.jl:276
Claim: An iterator interrupt on one rank can leave its peers waiting indefinitely.
Mechanism: `turn_generators.jl:146`, `turn_buffer.jl:214` and `_refresh_plan!` rethrow `InterruptException` before the failure vote. With K=7 the interruption on source row 2 occurs while rank 0 is preparing to vote on row 0.
Repro: Run the MPI script below under `timeout -k 15s 180s mpiexec -n 2 julia --project="$MPI_ENV" /tmp/u2mpi.jl` from the repository in an environment with Octopus and MPI. Expect only rank 1 to print the caught interruption, followed by a timeout or collective mismatch.

### LEAD U2-5 [Minor, confidence high] src/tasks/turn_plan.jl:281
Claim: D16’s single digest collective per fill remains two reductions per turn per active beam.
Mechanism: `_agree_turn!` calls `allmin` and `allmax` on every refresh. This preserves the valid prefix on a later fault. The difference from D16 merits explicit documentation if retained.
Repro: The first part of the MPI script should print `(2, 18)` on each rank for 9 turns at K=7, excluding the window vote.

```julia
using Octopus
import MPI
MPI.Initialized() || MPI.Init(threadlevel=:funneled)
rank = MPI.Comm_rank(MPI.COMM_WORLD)
p = MultiProcessExecutionPolicy(threads=1,ranks=2,turn_value_buffer=7)
include(joinpath(pwd(),"test","mpi_seam_check_fixture.jl"))
b = _mpi_check_build_beam(p)
make(x) = TrackingTask((ThinCrabCavitySpec{1}(394e6; strengthX=(1e-4,), phase=(x,)),);
                       policy=p, loss_report=false)
a = with_execution_audit(() -> execute!(make(0.1*TURN),b; turns=9))
rs = execution_receipts(a)
println((only(r.values.fills for r in rs if r.consumer === :turn_values),
         count(r -> r.consumer === :multi_process_collective &&
                    r.values.kind in (:allmin,:allmax) && r.values.count == 2, rs)))
flush(stdout)
sample(n) = rank == 1 && n == 2 ? throw(InterruptException()) : 0.1*n
v = TurnValue((sample(n) for n in 0:8); name="interrupt",nominal=0.0)
try
    execute!(make(v),b; turns=9)
catch e
    println((rank,typeof(e)))
    flush(stdout)
end
MPI.Barrier(MPI.COMM_WORLD)
```

### LEAD U2-6 [Moderate, confidence med] src/tasks/turn_record.jl:152
Claim: A delayed white source can reuse a walk’s prior counter cell silently when a run is split across windows.
Mechanism: D12’s overlap check intersects only the current window’s draw intervals. The walk uses turn 0 in the first window and delayed white uses that cell in the second. This is adjacent to the stage 2 addressable-source behavior.
Repro: Append the following to the CPU script. Expect one overlap warning for `(2,)` and zero for `(1,1)`.

```julia
for windows in ((2,), (1,1))
    x = RandomWalk(0.001; rng_id=812347)
    y = delay(WhiteNoise(0.001; rng_id=812347),1)
    trial = TrackingTask((cavity(x),cavity(y)); policy=p, loss_report=false)
    beamlet = rep()
    for n in windows
        execute!(trial,beamlet; turns=n)
    end
end
```

**Clean by inspection.** Both tasks commit generator state alongside `next_turn` after the output tail. Failed windows discard the pending state, copied with `deepcopy` at continuation. Reservations are checked as a group before assignment. Shared beam inputs are prepared in first-beam order. Ordinary future source failures wait for the failing row, earlier realiser failures take precedence, and both artifact cursors move after refresh. Measurement copies fork the iterator state and preserve the caller’s position. The stale statements about successor lifetime and unrestricted repositioning at `Tasks.jl:248–251,1257–1260` and `strongstrong/interface.jl:3912–3913` need the generator exception during documentation updates.

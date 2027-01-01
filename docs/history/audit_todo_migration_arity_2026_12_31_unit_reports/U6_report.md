# U6 · Beam identity at the task return sites

4434da8d10a04f4090ec8eb07243bb10

Read-only at `4b71377831cc0c5fe5eeabf3495fa08edfb5a150`, Unix
1798770377–1798770444. `git rev-parse HEAD` matched and `git status --short`
was empty at both ends. Julia 1.12.4 reported one thread. CUDA was hidden,
OpenBLAS limited to one thread and the first depot private.

### LEAD U6-1 [Minor, confidence high] src/tasks/Tasks.jl:1301

Claim: The shared `TrackingTask` docstring lists four forms but describes only the representation return.
Mechanism: The beam overload ends with `beam` at line 1311. The attached overload forwards that result at lines 1453–1456 and 1482. Only the coordinate-only call in the probe returned `rep`.
Repro: The probe below printed `r === a = true` and `r === a.rep = false`. The explicit beam and representation assertions both passed.

## Ordered resolution and continuation

Read `src/tasks/Tasks.jl:1249–1325,1446–1485` and
`src/tasks/strongstrong/interface.jl:4095–4194,4323–4438,4710–4737,4968–5005`.
The attached pair flows through `f(r1, r2, sources)` at line 4183. Both
routes reach the same ordered `return beam1, beam2` at line 5004.
Checked the forwarding wrappers at `src/beam/Beam.jl:647–655` and
`src/policies/Policies.jl:201–205,1214–1218,1237–1241`.
Read the matching identity, refusal and report assertions at
`test/suite/task_selection.jl:226–369,739–800`.

On two successive attached calls, `next_turn` read 1 and 2. Each result
was identical to `(p,q)` and differed from `(q,p)` and `(p,)`. For both
task types the final coordinate arrays equaled the explicit two-turn
controls exactly. No producer-side loss or reordering appeared.
The probe exercised CPU Float64 fixtures only. No suite, GPU, MPI,
artifact run or malformed producer injection was executed by this unit.

```sh
JULIA_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 CUDA_VISIBLE_DEVICES='' \
julia --startup-file=no --compiled-modules=existing --compile=min --project=. - <<'JL'
using Octopus
println(VERSION, " threads=",Threads.nthreads())
x=readlines("test/suite/task_selection.jl")
for r in (9:18,101:109)
    include_string(Main,join(x[r],"\n"))
end
w=_ts_ws_lattice()
a=_ts_beam(32); b=_ts_beam(32)
w.beam=a
t=TrackingTask(w)
r=execute!(t)
@show r===a r===a.rep
@assert r===a && execute!(t)===a && t.next_turn[]==2
@assert execute!(TrackingTask(w.line),b;turns=2)===b && _ts_bytes(a)==_ts_bytes(b)
@assert execute!(t,b.rep)===b.rep
la,lb=_ts_ss_lattices()
p,q=_ts_ss_beams()
la.beam,lb.beam=p,q
s=StrongStrongTask(la,lb)
u,v=_ts_ss_beams()
for i in 1:2
    y=execute!(s)
    @show s.next_turn[] y===(p,q) y===(q,p) y===(p,)
    @assert s.next_turn[]==i && y===(p,q)
end
@assert execute!(StrongStrongTask(la.line,lb.line),u,v;turns=2)===(u,v)
@assert _ts_bytes(p)==_ts_bytes(u) && _ts_bytes(q)==_ts_bytes(v)
println("ok")
JL
```

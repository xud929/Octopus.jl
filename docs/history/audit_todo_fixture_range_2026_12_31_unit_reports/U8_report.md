# U8 · Artifact stream claims at the UInt64 ceiling

26e64e254d284d6d8c4684fec9ce44f2

Read-only review at `7a01c9d1451c0db5cc74fa4a088046d1e19554d6`, Unix 1798773136–1798773238. `git rev-parse HEAD` matched and `git status --short` was empty at both ends. Read `src/contracts/Contracts.jl:1397–1403,1559–1711` and `docs/history/deploy_streams_2026_12_30_evidence/probe.jl:1–95` line by line. Executed the constructor expressions in Julia 1.12.4 on one CPU thread with CUDA hidden.

### LEAD U8-1 [Minor, confidence high] src/contracts/Contracts.jl:1569

Claim: Exhaustion can leave one, two or three artifact IDs held.
Mechanism: Each constructor claims its ID before the next query at lines 1574, 1608 and 1613. A later refusal leaves the successful prefix in the registry.
Repro: Run the probe below. For `(d,taken)` equal to `(0,())`, `(1,())` and `(3,(2,))`, the named `no unheld rng_id` refusal left one, two and three queried IDs held respectively. The last case skipped the preoccupied ID.

### LEAD U8-2 [Minor, confidence high] src/contracts/Contracts.jl:1574

Claim: A wrapped counter offset can assign low IDs and share the intervening beams’ IDs.
Mechanism: All four queries add `1_000_000` in UInt64 before looking for free IDs. Lines 1588–1589 request beam IDs 105 and 106 after the first pair.
Repro: At `d=-1` the query returned zero and `WhiteNoise` refused it. At `d=-2` all four IDs 1–4 were held. At `d=-106` the queries returned 105–108 and the registry warned that the BPM already held 106 when the beam requested it. At `d=-105` the IDs were 104, 105, 107 and 108, with a corresponding warning for 105. These are shared IDs. No coincident draws were measured.

## Probe

```sh
JULIA_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 CUDA_VISIBLE_DEVICES='' julia --startup-file=no --project=. - <<'JL'
using Octopus
using Octopus: _GLOBAL_RNG_ID_COUNTER, _rng_id_held, _unheld_rng_id
@show VERSION Threads.nthreads()
s = readlines("src/contracts/Contracts.jl")
Base.include_string(Main, "function fixture(_unheld_rng_id)\n    cpu = CPUThreadsExecutionPolicy(threads=1)\n"*join(s[[1569:1574;1588:1589;1608:1613]],"\n")*"\nend")
M = typemax(UInt64)
for (d, taken) in ((6,(6,4,1)), (3,()), (3,(2,)), (1,()), (0,()), (0,(0,)), (-1,()), (-2,()), (-107,()), (-106,()), (-105,()))
    c = UInt64(big(M)-1_000_000-d)
    reset_rng_id_counter!(c)
    for k in taken
        Beam(16, CPUThreadsExecutionPolicy(threads=1), Float64; rng_id=M-k)
    end
    avail = [M-k for k in d:-1:0 if k ∉ taken]
    expect = length(avail)<4 ? UInt64[] : avail[1:4]
    ids = UInt64[]
    query(x) = (push!(ids, _unheld_rng_id(x)); last(ids))
    result = try
        fixture(query)
        "ok"
    catch e
        sprint(showerror, e)
    end
    println((d, taken, [big(i)-M for i in expect], big.(ids), count(_rng_id_held, ids), _GLOBAL_RNG_ID_COUNTER[] == c, result))
end
JL
```

## Controls and limits

Both exact fits matched independent enumeration. The four offsets below `M` were `(5,3,2,0)` with `(6,4,1)` occupied and `(3,2,1,0)` without holes. An occupied sole candidate yielded zero new IDs. The counter stayed unchanged in all 11 cases. An initial run omitting the two beam constructors also returned 106–109 at `d=-107`.

The historical probe at lines 7–8, 13–20 and 25–46 hashes the contract and registry sources and splices selected expressions into `Main` with a local `_unheld_rng_id` argument. Changes to those expressions or their private dependencies can invalidate the replay. Keep the original evidence paired with its recorded sources. This isolated review skipped tracking, disk and memory output, the four-thread historical replay, suites and GPU work.

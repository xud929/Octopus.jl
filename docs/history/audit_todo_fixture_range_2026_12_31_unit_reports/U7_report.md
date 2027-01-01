# U7 · Histogram trial range

90e00c3d98794fe2a3e0c299ea8dc255

Read-only at `7a01c9d1451c0db5cc74fa4a088046d1e19554d6`, Unix 1798773109–1798773235. `git rev-parse HEAD` matched and `git status --short` was empty at both ends. Read `src/contracts/Contracts.jl:1082–1195` and `src/math/counter_rng.jl:115–242,325–384` line by line. Executed the original CPU helper in Julia 1.12.4, one thread, CUDA hidden, seed zero, Philox.

### LEAD U7-1 [Minor, confidence high] src/contracts/Contracts.jl:1156

Claim: A two-trial request with just one free ID leaves that ID claimed after refusal.
Mechanism: The first trial constructs its spec and tracks before the second `_unheld_rng_id` search. The catch at line 1186 retains the registry mutation and omits the stream tuple.
Repro: Rows 5–6 below gave eight receipts, one new explicit claim and `ArgumentError: no unheld rng_id at or above` the search start. Row 6 repeats U5-2.

### LEAD U7-2 [Moderate, confidence high] src/contracts/Contracts.jl:1158

Claim: Counter addition can silently select low streams or advance the automatic sequence before failing on a receipt.
Mechanism: The unsigned sum wraps before `_unheld_rng_id` sees it. Its guard at `src/math/counter_rng.jl:235` checks only the later increment. Zero requests automatic assignment. Small positive IDs below the reset floor are free.
Repro: Rows 8–10 below have no mathematical candidates. Row 8 returned streams `(0,1)` and failed `rng_id/seed/method did not reach the particle-tune initialization consumer`. Rows 9–10 passed with two low streams.

## Reproduction and controls

```sh
JULIA_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 CUDA_VISIBLE_DEVICES='' julia --startup-file=no --project=. - <<'JL'
using Octopus
O = Octopus
M = typemax(UInt64)
@show VERSION Threads.nthreads() global_rng_seed() global_rng_method()
for (s, busy) in ((0,()), (65535,(1065535,1065537,1065540)), (M-1000001,()),
                  (M-1000002,(M-1,)), (M-1000001,(M,)), (M-1000000,()),
                  (M-1000000,(M,)), (M-999999,()), (M-999998,()), (M,()))
    reset_rng_id_counter!(s)
    for b in busy
        O.claim_rng_id!(b; consumer=:beam)
    end
    lo = big(s) + 1000000
    free = [i for i in lo:min(big(M),lo+length(busy)+1) if i ∉ busy]
    r = O._particle_tune_effectiveness(CPUThreadsBackend)
    counter = O._GLOBAL_RNG_ID_COUNTER[]
    claimed = sort!(big.([i for i in keys(O._RNG_ID_REGISTRY.explicit) if i ∉ busy]))
    @assert all(O._rng_id_held_by(b,:beam) for b in busy)
    println(s," ",min(2,length(free))," ",r.passed," ",r.metrics[:receipts_checked]," ",
            claimed," ",big(counter)-s," ",get(r.metrics,:streams,())," ",r.passed ? "" : r.message)
end
JL
```

`M` denotes 18446744073709551615. The independent `BigInt` enumeration counts up to two available IDs. Each occupied ID retained its beam holder.

| Row | Free | Passed | Receipts | New explicit IDs | Counter change |
|---:|---:|---|---:|---|---:|
| 1 | 2 | yes | 9 | 1000000, 1000001 | 0 |
| 2 | 2 | yes | 9 | 1065536, 1065538 | 0 |
| 3 | 2 | yes | 9 | M−1, M | 0 |
| 4 | 2 | yes | 9 | M−2, M | 0 |
| 5 | 1 | no | 8 | M−1 | 0 |
| 6 | 1 | no | 8 | M | 0 |
| 7 | 0 | no | 7 | none | 0 |
| 8 | 0 | no | 9 | 1 | 1 |
| 9 | 0 | yes | 9 | 1, 2 | 0 |
| 10 | 0 | yes | 9 | 999999, 1000000 | 0 |

Rows 1–4 matched the first two mathematical candidates and the returned stream tuples exactly. Row 7 refused before any histogram claim. This isolated probe did not run the artifact fixture, other contracts, the suite, concurrent callers or GPU tracking.

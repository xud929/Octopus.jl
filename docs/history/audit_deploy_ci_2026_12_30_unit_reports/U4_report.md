# U4 — CI shard accounting and MPI evidence

17952b9eba924d4cacc86f1cf2a520a5

Unix start `1798675886`, end `1798675947`. Clean `55fb0f11e433800991c63c31bfa11aca9bef4b83` before and after. Read all 103 lines of `test/join_shard_reports.jl` and all 259 assigned lines of `test/parallel_driver.jl` (892–1150). Compared with the `AGENTS.md` verification matrix and `docs/design/testing_lanes.md` §6. Executed read-only source probes.

### LEAD U4-1 [Major, confidence high] test/join_shard_reports.jl:86
Claim: A monitor accepting a successful MPI timing or minutes notice can certify an incomplete join.
Mechanism: `main` prints `ok` worker rows and publishes timings before calling `pw_join_shards`. Missing units can still produce `SHARD JOIN: RED`. Require the green footer, matching checkout and totals, successful join and shard jobs, and an `mpi.jl` worker marked `ok`.
Repro: `awk '/push!\(measured/{p=NR} /::notice/{n=NR} /violations = pw_join_shards/{j=NR} /SHARD JOIN: green:/{g=NR} END{print p<n&&n<j&&j<g}' test/join_shard_reports.jl` produced `1`.

### LEAD U4-2 [Major, confidence high] test/parallel_driver.jl:1051
Claim: The join alone cannot certify that all evidence belongs to the requested workflow attempt.
Mechanism: The report header records shard, count, lane and digest. Stable facts and commit distinguish suite settings and checkout but do not establish the GitHub run and attempt. A monitor must bind job and log provenance separately.
Repro: `awk '/^function pw_write_shard_report\(/,/^end$/; /^function pw_join_shards\(/,/^end$/' test/parallel_driver.jl | grep -Ec 'GITHUB_RUN_ID|GITHUB_RUN_ATTEMPT'` produced `0`.

### LEAD U4-3 [Minor, confidence med] test/parallel_driver.jl:1079
Claim: A malformed report with contradictory shard headers may be interpreted using only the last header.
Mechanism: Each valid-width header overwrites the previous tuple. The join counts parsed reports. Whether a lower-level reader already rejects duplicate headers remains unchecked.
Repro: `awk '/^function pw_read_shard_report\(/,/^end$/ {a+=/k, n, lane, digest = tryparse/; e+=/error\(|throw\(|@assert/} END{print a,e}' test/parallel_driver.jl` produced `1 0`.

## Clean checks and limits

`pw_join_shards` at lines 1107–1147 checks report count, each shard index, lane, digest, known commit, stable facts, assigned file multiset, worker verdicts and worker facts. It invokes `pw_exactly_once` with `lane_full=true` and expression totals. The join script has one success return and two failure returns. Worker rows at line 77 may have no space after names of 28 or more characters.

No Julia, MPI, GPU, network or live CI execution was authorized for this unit. Lower-level helper implementations and individual MPI launches were outside the assigned region. No runtime pass claimed.

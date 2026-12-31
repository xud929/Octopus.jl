## U3 workflow review

f37a40346ddf490c95be7b812ded336b

Unix start 1798675868, end 1798675911. Clean `55fb0f11e433800991c63c31bfa11aca9bef4b83` before and after. Read `.github/workflows/ci.yml` lines 1–146 against the `AGENTS.md` verification matrix and `docs/design/testing_lanes.md` §6. Executed local Git, Python/PyYAML, awk and grep probes.

### LEAD U3-1 [Major, confidence high] .github/workflows/ci.yml:126
Claim: A monitor accepting successful shards and join alone can miss the entire offline harness.
Mechanism: The join depends solely on `test` and runs after shard failures unless cancelled. The harness independently runs four commands in one step at lines 31–36. Verify that step and each shard’s test step separately.
Repro: `grep -c 'needs: harness' .github/workflows/ci.yml` gives 0 and `grep -c 'needs: test' .github/workflows/ci.yml` gives 1.

### LEAD U3-2 [Moderate, confidence high] .github/workflows/ci.yml:103
Claim: A report name or successful upload step alone cannot establish current-attempt accounting.
Mechanism: All six report names repeat across attempts, the downloader matches every shard name, and missing files only warn. The monitor needs attempt-bound evidence. Actual stale download behavior remains unverified.
Repro: `awk '/^ *shard: \[/ {n=NF-1} /name: shard-report-/ && !/run_attempt/ {shared=n} /pattern: shard-report-\*/ {wildcard++} /if-no-files-found: warn/ {warn++} END {print shared, wildcard, warn}' .github/workflows/ci.yml` gives `6 1 1`.

### LEAD U3-3 [Major, confidence high] .github/workflows/ci.yml:92
Claim: Workflow job and step names alone cannot attest to MPI execution.
Mechanism: The shard invokes `Pkg.test` for its assigned files. MPI runs inside a shard and requires execution evidence from that attempt. Section 6 describes six MPI launches.
Repro: `grep -iwc MPI .github/workflows/ci.yml` gives 0.

**Clean checks.** PyYAML matrix expansion produced eight distinct jobs, six numbered shards, two four-thread settings in the shard command and two failure-only crash steps whose skips are expected. The join fetches reports and runs the accounting command separately. `git rev-parse {HEAD,ea66c1aa,f88d8a49}:.github/workflows/ci.yml` gives the same blob `bccf07818d99070348fcc1efa5375be976749e85` three times.

**Unchecked.** Read-only scope excluded live GitHub runs, artifact retrieval, Julia, MPI execution, CUDA and the join implementation. No gate ran.

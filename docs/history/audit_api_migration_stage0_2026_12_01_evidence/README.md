# API migration stage 0: evidence directory

The evidence behind the parent record
[`audit_api_migration_stage0_2026_12_01.md`](../audit_api_migration_stage0_2026_12_01.md),
grouped by its section headings; the Codex-era coordinator (gpt-6-astra, max
reasoning) executed the baselines, and the corrections batch of 2026-12-01
added three subdirectories (`comparisons_2026_12_01/`,
`corrections_2026_12_01/`, `smokes/`) for the review's leads. Later status
belongs to
[`api_migration_handoff_2026_12_01.md`](../api_migration_handoff_2026_12_01.md)
and the [review record](../audit_api_migration_stage0_review_2026_12_01.md),
never to a file here.

**Where the run archives are.** The 31 run archives (`<run>.tar.gz`, 41 MB of
binary coordinate records, HDF5 artifacts and receipts) are not in the
repository, by the owner's decision of 2026-12-01: campaign data of that size
is not Octopus, and every archive is regenerable from the starting revision
`7e0b74a` with the drivers kept here (the review's phase 2 reproduced the
archived digests bit for bit). They live in the git-ignored evidence store of
this checkout, `result/evidence_store/api_migration_stage0_2026_12_01/`, and
`archive_manifest.json` here verifies them (the command below). The repository
keeps the record, the manifest, the summaries and the small receipts.

Counts derived on 2026-12-01 from the repository root:

```bash
D=docs/history/audit_api_migration_stage0_2026_12_01_evidence
S=result/evidence_store/api_migration_stage0_2026_12_01     # the git-ignored store, same checkout
find $D -type f ! -path $D/README.md | wc -l    # 180 files besides this README (211 before the archives moved to the store)
ls $S/*.tar.gz | wc -l                           # 31 run archives in the store
find $D -type f ! -path $D/README.md ! -path '*/comparisons_2026_12_01/*' ! -path '*/corrections_2026_12_01/*' ! -path '*/smokes/*' | wc -l   # 107: the stage-0 record's files in git (138 with the 31 archives)
for p in '*.json' '*.log'; do find $D -name "$p" ! -path '*/comparisons_2026_12_01/*' ! -path '*/corrections_2026_12_01/*' ! -path '*/smokes/*' | wc -l; done   # 23, 47
for d in drivers environments; do find $D/$d -type f | wc -l; done        # 30, 5
for d in comparisons_2026_12_01 corrections_2026_12_01 smokes; do find $D/$d -type f | wc -l; done   # 36, 31, 6: the corrections batch's
```

46 logs are in `logs/`, one at top level; the other two files are
`affinity_probe.jl` and `approval_checkpoint_recovery.txt`. `<run>.tar.gz`
(in the store) unpacks to `<run>/` and pairs with `logs/<run>.log`.

## The groups, by section of the parent record

**Instrument validation and remaining work.** `baseline_{cpu4,cpu1,cpu1pool1,cuda,mpi2_resolved,mpi3}`
are the numerical matrices; `baseline_cpu1` is the one-worker/four-thread
policy control, `baseline_cpu1pool1` the true `--threads=1` process. Members:
per-case TOML receipts, `.bin` coordinate bytes, `.h5` artifacts and, for
MPI, `_compiled.txt` projections. `numerical_matrix_summary.json` gives each
arm's records, controls and largest control floor;
`baseline_{cpu4,cuda}_summary.json` per-case digests. `cpu1_vs_cpu4.json`,
`true_cpu1_vs_cpu4.json`, `final_cpu_thread_comparison.json` and
`baseline_cpu4_integrity.json` are byte-identical `api_migration_compare.py`
outputs: the comparator records per-case results, not the arms compared, so
only the file name names the arms (kept as they were; the corrected
comparator's re-comparisons below record their roots and hashes). `mpi2_vs_cpu4_progress.json` holds
two-rank-MPI-versus-CPU4 maximum coordinate differences, observations rather
than a verdict, and lacks `PICPoissonSolver_explicit_Float64_artifact` and
`SpectralPoissonSolver_explicit_Float64_{artifact,bare}`. The four
`comparator_*` files are injected-defect controls (status `different`, exit
1); `compiled_{cpu,cuda}` the stable compiled-operation captures;
`logs/instrument_ss.log` a fixture error kept as one (a solver keyword the
constructor rejects), `instrument_ss2.log` a later smoke that completed.

**Confirmed starting-tree reference-chain defect.** `ramp_cpu_complete` and
`ramp_cuda` hold the ramp controls with explicit two-cavity refusals;
`logs/ramp_cpu.log`, the first CPU attempt, stopped on that defect's uncaught
error in `_validate_reference_chain`. `acceleration` and
`acceleration_summary.json` hold, per precision, both consumers' frozen and
live-counterfactual scales and the accepted repeated strong-strong pass.

**Timing instruments, controls and limits.** `perf_cpu{1,4}_{a,b}` are the
paired unchanged CPU arms; `perf_cuda_a`, the first CUDA arm, stopped on the
1024-operation kernel-parameter refusal (exit 1), which `perf_cuda_a_complete`
and `perf_cuda_b` inventory. `logs/perf_cpu_smoke.log` (exit 1, a fixture
error), `perf_cpu_smoke2.log` and `perf_cuda_smoke.log` are smokes, not
acceptance timing. `performance_integrity_summary.json` lists sample and
digest counts and cache bytes per arm and fixture; the five `*_calibration.json` are
`api_migration_timing.py` calibrations. `{pinned,batched}_cpu4_line8_{a,b}`
are the short-line controls: per-thread pinning, then 32 restored seven-turn
windows per sample (`sample_windows`, `turns` in their receipts).
`affinity_probe.jl` and `logs/affinity_probe{1,4}.log` are the placement
probe; `logs/timing_*_red.log` show the timing tool's three defects failing,
and `timing_{controls,verdict_green,final_controls}.log` its self-test passing.

**Existing fixed drivers.** The nine `existing_*` runs (parity, track, collide
per solver, reference ramp): `input.toml` names the unchanged driver and
inputs, `observations.toml` consumed globals, raw repetitions, fingerprints.

**Evidence and pending acceptance.** `execution_commands.json` and
`live_state.json` are Codex-era campaign state captured before the fast-lane
failure (`updated` 09:28:27 and 09:23:57 UTC), differing only in `updated` and
`remaining`; the handoff supersedes both. `approval_checkpoint_recovery.txt`
records a Codex approval review rejecting a completion mark for session 85523
(CPU1 timing arm A), and the read-only host check behind the approved retry.

**Corrections of 2026-12-01 (the stage-0 review).** The parent record's last
section; three subdirectories added by that batch. `comparisons_2026_12_01/`:
`run_comparisons.sh` rebuilds every comparator control from the tarballs here
and re-compares the archived CPU arms with the corrected
`validation/api_migration_compare.py`, writing one `<name>.json` (the tool's
stdout) and `<name>.stderr.txt` per run, and `comparator_runs.txt`: the tool's
SHA-256, then one line per run with its exit code, the expected exit code and
the verdicts. `summarize_recomparisons.py` turns the `recompare_*.json` into
`recompare_summary.txt`; `judge_policy_receipts.py` re-judges the three CPU
arms under the former and the corrected CPU policy rule into
`judge_policy_receipts.txt`; `inventory_receipts.py` lists every receipt
consumer and key of the six numerical arms into `receipt_key_inventory.txt`,
the basis of the comparator's volatile-field list. Each script takes a scratch
directory and reads only this directory. `corrections_2026_12_01/` holds the
instrument's runs, their stdout/stderr captured as `.txt` (so `.gitignore`'s
`*.log` does not apply). Red: `former_instrument_append_run{1,2}.txt`, the
former instrument run twice into one `out=`, its records before and after the
second run in `former_instrument_append/run{1,2}/`, read by
`probe_former_append.py` into `former_instrument_append_probe.txt`, and the
former comparator's verdict `former_comparator_append_compare.json`. Green:
`green_<run>.txt` for the corrected instrument's runs, which
`final_summary.txt` lists with each command, the live-process check before
it, its exit code and wall; `policy_constructor.txt`, the policy constructor
refusing a worker count outside the pool; `green_runs_records.tar.gz` with
those runs' environments, record TOMLs and compiled projections (their `.bin`
and `.h5` omitted; each record carries the SHA-256 of its coordinate bytes),
read by `summarize_green_runs.py` into `green_runs_summary.txt`; the corrected
comparator on them, `compare_green_runs.txt` with
`compare_green_t1_vs_t4.json` and `compare_ws1025_vs_archived_cpu4.json`
(their roots are scratch directories holding the omitted coordinate bytes);
and the extracted CUDA-arm logs, the coordinator's before the batch
(`coordinator_cuda_arm_extracted_1.txt`) and this batch's
(`cuda_arm_extracted_corrections.txt`). `smokes/`: the records
behind the parent record's two smoke numbers (review lead R4-2), copied from
the git-ignored `result/api_migration_2026_12_01/` after a search for
credential-like strings found none: `instrument_smoke3/` (the bare and
artifact records, final digest `65695f29...`, and the run's environment),
`perf_cuda_smoke/` (`kernel_launches = 6`, `memcpy_events = 11`,
`memcpy_bytes = 216`, and its environment) and `comparator_smoke.json`.

## Reproducing a run

1. Source: `starting_manifest.json` records revision `7e0b74a` and SHA-256s of
   `Project.toml`, `Manifest.toml` and the four frozen drivers (each equals
   `git show 7e0b74a:<path> | sha256sum`) and of two first instrument
   versions; its ramp-instrument hash `4aa25fd1` is in neither `drivers/` nor
   any run's record.
2. Command: `execution_commands.json` gives each `completed` run's `label`,
   `exit`, `log` and, for entries 8 to 30, the exact `command` (`session` is a
   Codex number, provenance only). Entries 0 to 7 (the six matrices, both ramp
   runs) have none: pass the archive's `environment_rank*.toml` `[config]`
   (ramp: `environment.toml` `[settings]`) to the driver as `key=value`. The
   reconstruction below does that, from the repository root at `7e0b74a`, with
   each archive's own driver version from `drivers/` (the instruments under
   `validation/` have changed since). Placement and launcher are what the
   Codex checkpoint recorded, `result/api_migration_2026_12_01/checkpoint.md`
   (git-ignored, so its words are quoted here): line 172 "Full CPU4 baseline now
   running with numactl cores0-3/memory0", line 186 "Actual Julia --threads=1
   numerical arm now running in baseline_cpu1pool1.log (cores0,memory0)", line
   183 "Launcher /cfs/ad/dxu/.julia/packages/MPI/iGOlM/bin/mpiexecjl
   --project=/tmp/octopus_api_mpi_env -n2 julia --project=/tmp/octopus_api_mpi_env
   --threads4 ... ; do not use unrelated /opt/anaconda mpiexec" (the brief of
   the corrections batch cited them as lines 166 and 177, before later entries
   were inserted above them). `--physcpubind`/`--membind` below are a reading
   of "cores"/"memory"; the exact `numactl` flags were not recorded, nor any
   placement of the one-worker, CUDA, three-rank and ramp runs, nor the
   three-rank launcher, which the two-rank one gives by analogy.
   `/tmp/octopus_api_mpi_env` is `environments/mpi_resolved/` (step 4). The
   CUDA `[config]` holds `threads = "4"` as the driver's default, which a CUDA
   run refuses as an argument; the ramp environments do not record the process
   thread count, given here as the ramp header's `--threads=4`.

   ```bash
   E=docs/history/audit_api_migration_stage0_2026_12_01_evidence; R=result/api_migration_2026_12_01
   # 0 CPU4 numerical (driver 2593bb2d)
   numactl --physcpubind=0-3 --membind=0 julia --project=. --threads=4 $E/drivers/2593bb2d0efd80462307e8a99dff65c8b48a58ec9747686db6dfb0820bafb6fb.jl backend=cpu threads=4 mode=numerics precision=both n=1025 turns=3 repeats=3 case=all out=$R/baseline_cpu4
   # 1 one-worker/four-thread control (driver 2593bb2d; placement not recorded)
   julia --project=. --threads=4 $E/drivers/2593bb2d0efd80462307e8a99dff65c8b48a58ec9747686db6dfb0820bafb6fb.jl backend=cpu threads=1 mode=numerics precision=both n=1025 turns=3 repeats=3 case=all out=$R/baseline_cpu1
   # 2 true one-thread process (driver 93a4223d)
   numactl --physcpubind=0 --membind=0 julia --project=. --threads=1 $E/drivers/93a4223dffca2a4a2d60bfff30261cd1d0fab43f34aa25e225037f11a171eebe.jl backend=cpu threads=1 mode=numerics precision=both n=1025 turns=3 repeats=3 case=all out=$R/baseline_cpu1pool1
   # 3 CUDA numerical (driver 53ed09f3; placement not recorded)
   julia --project=. --threads=4 $E/drivers/53ed09f3b15246af944af2e9f1f2cfa645043a9dc3168b920af028570c3f97e2.jl backend=cuda mode=numerics precision=both n=1025 turns=3 repeats=7 case=all out=$R/baseline_cuda
   # 4 two-rank chunk-aligned MPI (driver efb59555)
   /cfs/ad/dxu/.julia/packages/MPI/iGOlM/bin/mpiexecjl --project=/tmp/octopus_api_mpi_env -n 2 julia --project=/tmp/octopus_api_mpi_env --threads=4 $E/drivers/efb595558cae18a827e5ad07d63ae1e5a730c544c0b5e9ae4f4e9b854513e51e.jl backend=mpi threads=4 ranks=2 shard=chunk_aligned mode=numerics precision=both n=1025 turns=3 repeats=3 case=all out=$R/baseline_mpi2_resolved
   # 5 three-rank balanced MPI (driver e6ddbbd7; launcher by analogy)
   /cfs/ad/dxu/.julia/packages/MPI/iGOlM/bin/mpiexecjl --project=/tmp/octopus_api_mpi_env -n 3 julia --project=/tmp/octopus_api_mpi_env --threads=4 $E/drivers/e6ddbbd7a52e67fb2047291903424e7377c7a5ffbdea384af9d78519c0376675.jl backend=mpi threads=4 ranks=3 shard=balanced mode=numerics precision=both n=1025 turns=3 repeats=3 case=all out=$R/baseline_mpi3
   # 6 and 7 the ramp runs (driver 31529ea8)
   julia --project=. --threads=4 $E/drivers/31529ea8b87551fe59f94477c341b849b9de8d49308fd775157488055a98a2ed.jl backend=cpu precision=both turns=6 n=257 out=$R/ramp_cpu_complete
   julia --project=. --threads=4 $E/drivers/31529ea8b87551fe59f94477c341b849b9de8d49308fd775157488055a98a2ed.jl backend=cuda precision=both turns=6 n=257 out=$R/ramp_cuda
   ```
3. Driver: every archive records `driver_sha256`, the version it ran; for
   `existing_*` that is the frozen script (`git show 7e0b74a:<driver>`) and
   `wrapper_sha256` names the wrapper. `drivers/<sha256>.jl|.py` holds the
   instrument and wrapper versions (`sha256sum` reproduces every name). A
   search of every file here, archive members included, finds 14 of the 30
   named; the other 16 (eight Python versions of the comparator and timing
   tool, eight Julia versions) are named by no record of the original
   directory: the tools' outputs recorded no tool hash, and log-only runs left
   no receipt here. The corrections batch's `smokes/` names one more
   (`aa4aaadd`, the smoke's driver), so the same search now finds 15; the
   corrected comparator records its own SHA-256 in every output.
4. Environment: package-mode runs record `manifest_sha256` `8041d345` (root
   `Manifest.toml` at `7e0b74a`), both MPI arms `4d67b2d4`
   (`environments/mpi_resolved/Manifest.toml`, whose `Octopus` entry is a
   `path` dependency on this checkout: point it at the source revision).
   `mpi_before_resolve/` is the first copy, its `Octopus` entry (manifest line
   626) lacking `SHA` and `TOML`; its launch failed before physics
   (`mpi_environment_failure_redacted.log`), and
   `logs/mpi_environment_resolve.log` is the offline refresh that fixed it.
   `LocalPreferences.toml` equals the repository root's ignored copy and holds
   only a `CUDA_Runtime_jll` preference (`version = "13.0"`).
5. Verify: `archive_manifest.json` holds each archive's and member's SHA-256;
   recomputed on 2026-12-01, all 31 archives and 2310 members matched, and
   again after the move to the store (31 of 31 archives). From the repository
   root, with `S` the store:

   ```bash
   python3 -c 'import json,hashlib,os; D="docs/history/audit_api_migration_stage0_2026_12_01_evidence"; S="result/evidence_store/api_migration_stage0_2026_12_01"; m=json.load(open(D+"/archive_manifest.json")); r=[hashlib.sha256(open(os.path.join(S,n),"rb").read()).hexdigest()==(e["sha256"] if isinstance(e,dict) else e) for n,e in m.items() if n.endswith(".tar.gz")]; print("ok",sum(r),"bad",len(r)-sum(r))'   # ok 31 bad 0
   ```


## What is tracked, and what is deliberately absent

`find $D -type f | git check-ignore --no-index --stdin | wc -l` gives 48: the
47 `*.log` files (`mpi_environment_failure_redacted.log` among them) and
`environments/LocalPreferences.toml`, matching `.gitignore`'s `*.log` and
`LocalPreferences.toml`. Before this directory's commit
`git ls-files --others --ignored --exclude-standard $D` lists the same 48
(the corrections batch's files match no ignore rule, so the count stays 48);
they are committed with `git add -f`, like the earlier `.log` evidence
(`git ls-files docs | grep -c '\.log$'` gave 62 before this commit: 56 in
`audit_machine_description_composition_2026_11_29_evidence/`, 6 in its
`gate_followup` sibling). The raw `baseline_mpi2.log` of the failed first MPI
launch is deliberately absent: the failing launcher printed environment data
into it. Only the redacted excerpt is tracked (line 201 marks the redaction);
the raw file stays in the git-ignored `result/api_migration_2026_12_01/`.

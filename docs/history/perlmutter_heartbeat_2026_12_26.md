# MPI artifact-lock heartbeat on Perlmutter, 2026-12-26

**HB-VERDICT CLEAN** for [job 63927014](perlmutter_2026_12_26_evidence/jobs.tsv).
Rank zero started and stopped the watcher, refreshed the lock once per
enabled run, and released the lock every time. The coordinate digests and
luminosity series agreed across all six measured runs. All eight rank
stderr files were empty.

The production default remains **off** (`_RA_MPI_HEARTBEAT = Ref(false)`). This closes the multi-node
measurement requested in [plan step 9](machine_description_items_2026_12_09.md).
The owner still decides whether to enable it. The observed timing variation
and the single refresh per run leave the cost of sustained operation open.

## Timing and correctness

Each row reports the slowest rank's wall time divided by 200 turns.
Three interleaved pairs followed a separate two-turn warmup with the
watcher disabled. See the [rank records](perlmutter_2026_12_26_evidence/ranks.tsv)
and [watcher observations and verdict](perlmutter_2026_12_26_evidence/heartbeat.txt).

| Run | Watcher | Refreshes | ms per turn |
|---:|---|---:|---:|
| 1 | OFF | 0 | 12.286 |
| 2 | ON | 1 | 13.099 |
| 3 | ON | 1 | 16.699 |
| 4 | OFF | 0 | 13.673 |
| 5 | OFF | 0 | 10.700 |
| 6 | ON | 1 | 10.595 |

The median was **13.099 ms ON and 12.286 ms OFF**. From the per-rank
times, the ratio was 1.06617. The harness accepts a deviation from one
no larger than the OFF range divided by its median. The measured 6.62%
increase was within that 24.20% spread. This criterion does not rule out
a smaller performance penalty. Only three pairs were measured.

Each rank owns a different particle shard. Its final coordinate digest
was identical across all six runs.
Every ON run reported a two-second heartbeat and the watcher gone at
release. Every OFF run reported zero heartbeat and no watcher. No fabric
warning was recorded. The [harness](../../profiling/mpi_lock_heartbeat.jl)
printed the following verdict verbatim.

```text
HB-VERDICT CLEAN: the watcher started, refreshed and stopped in every ON arm; results bitwise identical ON and OFF; turn time ON/OFF 1.0662 (within the OFF arms' spread 24.20 %); no fabric warning. Whether to enable the heartbeat under MPI is the owner's decision.
```

Octopus `TaskOutput` read all seven HDF5 execution ledgers and luminosity
row counts locally. Each measured run recorded turns 0 through 199 with
Philox seed 123456789 and 200 finite luminosity values. An independent
HDF5 read showed that all six series were bitwise identical. The SHA-256
of each series as little-endian Float64 values was
`ccd01473443d271d505f7e9e157611d7f8976493e971bb68bcd626565b0347ca`.

## Configuration and reproduction

The CPU debug job completed in 2 min 23 s, exit `0:0`. Slurm reserved
two nodes with 512 logical CPUs total. The step used 256, four ranks
per host and 32 logical CPUs per rank, with eight Julia threads per
rank. Each rank tracked 32,768 of the 262,144 particles. The input was
the harness's 275 GeV proton beam with a seven-slice Gaussian strong beam
and radiation excitation.

The checkout was `c81104eee8cfec73d857e7fe22bcf0386d5060da`, tree
`98bb9f9dda812606d08e39789139ad67c6343521`. Julia 1.12.4 used MPI.jl
0.20.29 and system Cray MPICH 9.1.0.794 with libfabric 2.3.1 and
`FI_PROVIDER=cxi`. The preflight also listed an artifact copy of libmpi.
The selected library path and `MPI.Get_library_version()` identified Cray
MPICH, and the rank headers confirmed four ranks on each of two hosts.
An initial diagnostic read a nonexistent MPIPreferences field. The
corrected diagnostic used `MPI.API.libmpi` and passed before job release.

Use a separate Julia environment with this checkout and MPI.jl, selecting
the system library through MPIPreferences with ABI `MPICH` and launcher
`srun`. From the checkout root in a two-node CPU allocation, with
`MPI_ENV` set to that environment and shared writable `result/`, run

```bash
set -eu
module reset
module load cpu
export LD_LIBRARY_PATH="$CRAY_MPICH_DIR/lib:${LD_LIBRARY_PATH:-}"
export FI_PROVIDER=cxi
unset OCTOPUS_HB_N_MACRO OCTOPUS_HB_TURNS OCTOPUS_HB_PAIRS OCTOPUS_HB_PERIOD
mkdir -p result/perlmutter
OCTOPUS_HB_OUT=$(mktemp -d "$PWD/result/perlmutter/hb_${SLURM_JOB_ID:?}.XXXXXXXX")
export OCTOPUS_HB_OUT
srun -N 2 -n 8 --ntasks-per-node=4 -c 32 --cpu-bind=cores \
    julia --project="${MPI_ENV:?}" --startup-file=no --threads=8 \
    profiling/mpi_lock_heartbeat.jl
cat "$OCTOPUS_HB_OUT/summary.txt"
```

The original run used a fresh shared CFS directory. No extended run
was triggered. The [evidence guide](perlmutter_2026_12_26_evidence/README.md)
covers offline verification. The probe tests one fabric configuration
and a two-second interval. It does not establish how a longer run or
the usual 60-second interval would behave.

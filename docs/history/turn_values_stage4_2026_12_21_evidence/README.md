# Reproducing the stage 4 checks

Read the [stage record](../turn_values_stage4_2026_12_21.md) and
[neighbour audit](../audit_turn_values_stage4_2026_12_21.md) for
interpretation. `ci.txt` contains the previous push's job list and join
notices. The local gate receipt is in the handoff commit.

## Working revisions

Each patch reconstructs one development revision from the stage 4
implementation that introduced this guide. `revisions.tsv` gives its Git tree for
`src/`. The patches omit test and documentation edits. Use a separate
checkout and first depot per revision. The original GPU setting
selected CUDA runtime 13.0. Examples below assume Linux, Julia 1.12.4,
the recorded dependencies in the default depot and a shell in the
stage 4 checkout.

```bash
e="$PWD/docs/history/turn_values_stage4_2026_12_21_evidence"
scratch=$(mktemp -d)
revision=review02
stage=$(git log -1 --diff-filter=A --format=%H -- "$e/README.md")
git worktree add --detach "$scratch/trial" "$stage"
git -C "$scratch/trial" apply --unidiff-zero "$e/$revision.patch"
git -C "$scratch/trial" add src
git rev-parse "$(git -C "$scratch/trial" write-tree):src"
cd "$scratch/trial"
export JULIA_DEPOT_PATH="$scratch/depot:$HOME/.julia:"
julia --project=. --threads=4 --startup-file=no "$e/controlprobes.jl"
```

Run each probe in its own scope. The CPU probes used `--compile=min`
with CUDA hidden. GPU controls used normal compilation. The
`verify04` prefix identifies runs of the integrated source. Extracted
testsets use the titles in `active04.txt` with the repository's
`test/run_extracted_testsets.jl`, four threads and `--check-bounds=yes`.
`quick02.txt` is a CPU development extract with CUDA hidden.
`commands02.txt` checks the schedule and the split point. These
extracts omit every unnamed block. They do not replace the suite.

| Source | Probe | Initial result |
|---|---|---|
| `4383edad` | `before.jl` | `before.txt`, ten placement errors |
| `review` | `warnings.jl`, `roll.jl`, `labels.jl`, `neighbours.jl` | Corresponding `-red.txt` files for static warnings, the Float32 line roll, reference labels, newly aligned flat root and isolated luminosity |
| `review02` | `assigned.jl`, `empty.jl`, `replay.jl`, `preflight.jl`, `controlprobes.jl` | Direct writes to a typed leaf, empty assemblies, early replay, preflight and comparison key. See `-red.txt` and `review02-controlprobes.txt` |
| `review03` | `widen.jl`, `action.jl`, `followup.jl` | `other-red.txt` and `review03-followup.txt` for widening, action order, cleanup and selected schedule |
| `verify01` | `followup.jl`, `sign.jl` | `verify01-followup.txt`, `sign-red.txt` and `mpi-red.txt` for the extra predicate call and missed rank disagreement |
| `verify02` | `profile.jl`, `alloc.jl` | `profile.txt` and `alloc.tsv` localise warm allocation |
| `verify03` | `alloc.jl`, `nested_alloc.jl`, `dispatch.jl` | `alloc3.tsv`, `allocs3.txt` and `dispatch.txt` isolate dispatch on a partially specialised binding |
| Integrated | The preceding CPU and GPU controls, `public.jl` and `precision.jl` | `verify04-green.txt`, `verify04-preflight.txt`, `verify04-controlprobes.txt`, `verify04-followup.txt`, `verify04-dispatch.tsv` and `precision.txt` |

The MPI control runs the coherent turn-values block of
`test/mpi_seam_check.jl` in package mode at two ranks with four Julia
threads, MPICH, a separate receipt directory and `--compile=min`.
The recorded outcome comes from the per-rank files. The full gate runs
the complete child at all the rank and shard settings. The first
failed log retains its two failure messages only. Error traces
containing the process environment are excluded.

## Numerical and performance controls

`parallel.py` runs the committed preservation instruments concurrently
with separate first depots, deriving arguments from the collector.
Run from the project root. `summarize.py` reads the two comparison
directories. The stage record names the bulk stores. `intermediate/`
contains the earlier comparison on `verify02` before removing the
frame allocations. Its manifest describes that separate capture.
An unused cell at the end of a fixture row is marked NA in the
committed reports. The driver writes empty cells. Log excerpts trim
trailing whitespace.

The profiling driver checks its own settings and digests.
`first.tsv` and `baseline.tsv` are the two control runs. The
`baseline-load.txt` and `repeat-load.txt` samples record other jobs.
`grid.tsv`, `generator.tsv` and `placements.tsv` are the final runs.
`allocation-before.tsv` and `allocation-after.tsv` use the same
`placement_cost.jl` with its particle count reduced to 257 on
`verify02` and on the integrated source. These smoke checks ran
beside other work. Only their allocation and digest comparisons
are used. The allocation probes are diagnostics. In particular
an unused returned tuple can be eliminated, so the performance
numbers use the driver that stores the result and tracks the beam.

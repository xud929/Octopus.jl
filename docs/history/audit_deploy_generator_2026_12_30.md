# Generator ownership after copying a task

The copy could advance a generator on a cached line and fail
after a retune. All eight cases reproduced this on the original
source. The repair enforces the one-task rule on both paths. Each
original advanced to turn 7 with the expected kicks. Each copy
remained at turn 3.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Generator ownership after copying a task | Closed | The eight cases reproduced the duplicated claim before repair. The original now reaches turn 7 while all 24 copied continuations refuse and the copy remains at 3. | [71.8](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L71) |

## Scope and coverage

The question in [U3-6](audit_turn_values_2026_12_22_unit_reports/U3_report.md)
was whether an executed task and its deepcopy can both advance a
generator. This audit covers host admission for a cached line and
a line rebuilt after a change to a static knob. Octopus evaluates
turn-dependent fields on the host before tracking six-dimensional
particle coordinates. The [one-task rule](../design/turn_values.md)
applies to a declaration across placements, delays, execution windows
and the two lines of a single strong-strong task.

Two read-only reviewers worked in separate clean clones of
`43fc9b6b0dcd58b15ee12134a524c61d09d6af65`. Their recorded work
overlapped by seven seconds, Unix 1798678076 through 1798678083.
[U7](audit_deploy_generator_2026_12_30_unit_reports/U7_report.md)
read `src/knobs/turn_values.jl:1–180` and all of
`src/knobs/turn_generators.jl` line by line.
[U8](audit_deploy_generator_2026_12_30_unit_reports/U8_report.md)
read all of `src/tasks/turn_buffer.jl` line by line. The coordinator
checked the connection between these paths, ran the measurements
and wrote the changes.

## Finding and correction

**71.8, U7-1 and U8-1, Minor.** A copied task could advance the
same declared generator until a knob change rebuilt the line. Its
accepted kicks were correct. The fault was that the cache determined
whether the second task could execute. This violates D2 and the
[generator rules](../public_api.md#generators-and-buffering).
The API requires a new declaration for another task. A copy does
not provide a supported generator restart.

The initial hypothesis was that the two tasks shared changing state.
The [unfixed trace](deploy_generator_2026_12_30_evidence/before.toml)
showed distinct mutable states, histories and task tokens. Reaching
turn 5 independently on each beam initially looked consistent. But
the spec still held the original declaration while each copy of the
cached plan and committed table had its own owner. Rebuilding the
copy restored the original key. The copied table lacked a sequence
under that key, so binding demanded turn zero before the ownership
check could run. U8's specific reproduction suggested a placement
edit. The experiment used its alternate static gain change to make
the rebuild and its physical effect observable together.

The fix gives the owner a private identity type. Copying preserves
both that key and the bare declaration in the cached plan. A copied
task still has a distinct token, so the existing locked reservation
rejects it before tracking. The [repaired trace](deploy_generator_2026_12_30_evidence/after.toml)
shows the same owner on cached and rebuilt inputs. The existing
measurement preview retains its separate copy rules. Neither the
lock boundaries nor the sequence recurrence changed.

### Traceability and neighbour coverage

The coordinator inspected these paths selectively. Line numbers
refer to the starting revision unless marked as new.

| Boundary | Evidence |
|---|---|
| Declaration through spec and plan | `src/knobs/turn_values.jl:90–110,131,402–423` and `src/knobs/turn_generators.jl:3–52,65–76,94–96,126–147,150–183`. A declaration keeps its identity through spec copies. Lowering stores bare inputs. Both stochastic relabel methods retain their owner. The new `_GeneratorOwner` and `_TurnGenerator` copy rules sit at lines 3–9 and 41–46. |
| Binding and cleanup | `src/tasks/turn_buffer.jl:7–165,204–222,270–312,420–442` and `src/tasks/turn_plan.jl:275–305,320–338,507–536`. Sequence state and delay rings are copied per window. The same identity key reaches binding, reservation, commit and rollback. Check all pending keys before claiming any. The copied task cannot release the original claim. |
| Rebuild and paired sharing | `src/tasks/Tasks.jl:271–273,405,1283–1290,1702–1776,2702–2772` and `src/tasks/strongstrong/interface.jl:4127–4141,4203–4214,5912–5940`. A knob epoch invalidates dependent lines. Compare the actual plan objects on each beam. `src/tasks/turn_record.jl:191–196,275–307` uses the same owner for generator spans and relabelled sources. |
| Allowed previews | `src/tasks/ExecutionMeasurement.jl:124–154,201–232` gives both task kinds a preview with the original token and a fresh cache. `src/contracts/Contracts.jl:2071–2119` uses nonclaiming comparisons. `test/mpi_seam_check.jl:632–669` also checks refusal across ranks. Only inspected the MPI case. |
| Physical effect | `src/elements/thin_elements.jl:75–95` and the [corrector convention](../theory/ptc_finite_length_elements.md) give the sign of each kick. The probe uses a zero-length kicker in a single line or in two marker-free lines with a shared generator. This isolates admission from collision physics. |

## Independent calculation

The [probe](deploy_generator_2026_12_30_evidence/probe.jl) starts
one zeroed Float64 particle per beam. At turn `n` the source returns
`(n+1)/1024` and advances a one-element vector. The horizontal kick
multiplies it by one through turn 4 and two thereafter. The vertical
kick uses the same source delayed two turns with zero prehistory.
From the generating potential `-h*x-v*y`, the negative gradients add
`h` and `v` to the respective momenta. After `N ≥ 3` accepted turns,
let `T=N(N+1)/2`. Summing the two series gives
`1024 px=T+max(T-15,0)` and `1024 py=(N-2)(N-1)/2`. The remaining
four coordinates stay zero. Every value is an exactly representable
binary fraction. The tolerance is zero.

| Next turn | State | Ring in storage order, ×1024 | px ×1024 | py ×1024 |
|---:|---:|---|---:|---:|
| 3 | 3 | 1, 2, 3 | 6 | 1 |
| 5 | 5 | 4, 5, 3 | 15 | 6 |
| 6 | 6 | 4, 5, 6 | 27 | 10 |
| 7 | 7 | 7, 5, 6 | 41 | 15 |

The grid crosses both task types, buffer requests 0 and 2, and
original-first and copy-first order. Each run advances three turns,
copies the executed task and its beams, then requests two turns on
each task. Both next calls request one turn after doubling the gain.
The copy retries once and requests turn zero explicitly. The owner
then advances once more. Each event saves both tasks' positions,
history, ownership and coordinates, plan replacement for every line
of the acting task, and the actual turn-value receipts. Each receipt
lists beam, first turn, turns, requested buffer, resolved lookahead
and fills in that order. The three-turn entrance used three live
fills at zero or two fills at width two. No refused call produced
a turn-value receipt.

In each of the eight unfixed runs the copy reached 5 on the cached
line. The rebuild and its retry reported `expected start_turn=0, got 5`.
Explicit turn zero reached the foreign-owner check. On the repaired
tree all 24 ordinary copy continuations named the competing owner.
The eight explicit rewinds reported `expected start_turn=3, got 0`
because the copy can now find its original position. Every copy
remained at 3. All originals reached 7, with the values in the table
on every beam. The owner, token separation and mutable state checks
held after every attempt. Each trace contained 24 plan replacements
and 128 clean post-window task snapshots, counting the two initial
snapshots in each run. All 56 original-task snapshots after the copy
agreed between revisions. All 11 baseline file hashes matched the
starting commit.

The additional declaration checks cover an iterator, a random walk
and an Ornstein–Uhlenbeck process, the latter two with relabelled
aliases. For both copy orders the three comparisons check whether
the wrappers agree, the bare sources agree, and the wrapper agrees
with the bare input. All six triples changed from `(true,true,false)`
to `(true,true,true)`.

## Reproduction

Use Julia 1.12.4 in package mode, four threads on the CPU and
Python 3.11 or later. The recorded host was acnlinj4. Run from
the candidate root. The archive below supplies only the original
source and environment for the first measurement. Use an existing
checkout of that revision if the local history is shallow.

```bash
set -euo pipefail
e=docs/history/deploy_generator_2026_12_30_evidence
tmp=$(mktemp -d)
mkdir "$tmp/ref" "$tmp/depot"
git archive 43fc9b6b0dcd58b15ee12134a524c61d09d6af65 -- src ext Project.toml Manifest.toml |
  tar -x -C "$tmp/ref"
export CUDA_VISIBLE_DEVICES=''
export JULIA_DEPOT_PATH="$tmp/depot:$HOME/.julia:"
JULIA_LOAD_PATH="$tmp/ref:@:@stdlib" julia --startup-file=no --project=. --threads=4 \
  "$e/probe.jl" > "$tmp/before.toml"
cmp "$tmp/before.toml" "$e/before.toml"
julia --startup-file=no --project=. --threads=4 "$e/probe.jl" > "$tmp/after.toml"
python3 -B "$e/verify.py" "$tmp/after.toml"
python3 -B "$e/verify.py"
python3 -B "$e/contraries.py"
```

The [offline verifier](deploy_generator_2026_12_30_evidence/verify.py)
checks a fixed baseline digest and replays both traces from the
case grid. It checks the Julia probe hash and every measured source
file against the candidate. After later source changes, reproduce
at this audit's commit. The verifier checks the supplied records.
It does not execute Julia or establish who ran a measurement.

A first draft stored a Boolean and the copy's state under the same
name. Julia kept the state. The revised probe stores `actor_is_copy`
separately. Both measurements were repeated and compared with the
first draft, excluding the new field and the changed script hash.
All 56 post-copy events matched on each tree. The new field confirmed
the intended actor at all 112 calls. The new probe digest is in each trace.
A final fresh Julia process reproduced all 61296 bytes of the repaired
trace and passed the offline check. Its SHA-256 was
`3c94a0df63b760c52c92fa5c6bee18d514a09741ce1e1447b0e302535ace899c`.

The [contrary controls](deploy_generator_2026_12_30_evidence/contraries.py)
run the actual command in a separate process with separate output
streams. All 19 [negative results](deploy_generator_2026_12_30_evidence/controls.txt)
exited 1 with empty stdout and a diagnostic naming the affected field.
They include the unfixed runs under the repaired metadata, a second
owner, a false successful receipt, a wrong refusal, changed momentum,
missing paired coverage and a stale source digest. The intact command
exited zero with `71.8 verified` on stdout alone.

## Regression and neighbour checks

The new test in `test/suite/turn_modulation.jl:4182–4222` exercises
a mutable-state iterator, random walk and Ornstein–Uhlenbeck process.
On the unfixed implementation, 27 assertions passed and 24 failed
with no errors. For each generator the cached copy ran when the test
expected a refusal. After the rebuild the refusal named the wrong
position. The [failure summary](deploy_generator_2026_12_30_evidence/unfixed.txt)
retains each failing expression and its observed result.

Run the [selected blocks](deploy_generator_2026_12_30_evidence/testsets.txt)
in the same environment as the probe. For the red check, insert only
the new test into the baseline suite and use only the first title.

```bash
mapfile -t names < "$e/testsets.txt"
julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${names[@]}"
```

The [extracted results](deploy_generator_2026_12_30_evidence/extracted.txt)
show 3616 passes in 17 blocks and one explicit CUDA skip. All 51
assertions of the new regression passed. The unchanged neighbours
covered competing owners, rollback after failed windows, growth
of delay history, concurrent claims, recompile during a buffered
turn and private measurement previews on both task types. They
also covered shared generator rows through a collision and retry,
automatic buffer admission and CPU Float32 and Float64 tracking.
The generator validation block ran
`validate(ElementTrackingBackendConsistencyContract(;line=(c,),n_particles=8,turns=2))`
on the random-walk corrector. The Core.Box, thread-count invariance,
architecture (including registry snapshot) and detached docstring
checks passed.

The extraction printed 16 incomplete-window warnings from the
iterator exhaustion checks and eight warnings about static changes
inside recorded windows. Three stream warnings concerned explicit
reuse of IDs 1 and 2 in the same process. A diffusion-only fixture
warned that neither damping nor excitation applied. The extraction
could not load the test-only ForwardDiff or MPICH_jll imports.
The skipped assertion was the device arm of the buffer comparison
at `test/suite/turn_modulation.jl:4074–4076` with CUDA hidden.

On Python 3.13.14,
`python3 -B tools/harness/test_workflow.py -v Records.test_declarations_and_item_coverage`
passed. The documentation doctor counted 767 documents with
zero unresolved references. The earlier stream verifier also
accepted the tree with the generator repair.

## Scope limits and remaining work

No tracking arithmetic, tolerances, source formulas or scheduling
policies changed. No performance claim or benchmark. The probe
tests copying idle tasks after successful windows. It does not
test duplication during a running call, persistence of an iterator
in a file or external mutable state inside a user iterator.
The [API](../public_api.md#generators-and-buffering) requires the
iterator to keep changing data in its returned state.

This was a targeted CPU round. Other suite blocks, fast and full
lanes, separate backend-consistency drivers, examples, CUDA, MPI
and the supervised 57.8 repeat did not run here. The original
coordinator owns the backend checks, combined four-thread full
gate with CUDA, attended publication and CI. OCT-DEPLOY stays open.

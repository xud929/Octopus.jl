# U4 · Device argument conversion and occupancy

Read-only source review against `cba286ad0483c01b04752588fe3f02c5f464f5c0`. Read the five-file working diff and all assigned lines in `src/tasks/turn_segments.jl:69–238`, `src/track/Track.jl:1–43` and `src/track/phase6d_track.jl:789–847,908–1049,1076–1209`. Compared the original preparation and bounded tuple walk with `git show`. No Julia, tests, GPU probes or edits.

### LEAD U4-1 [Unconfirmed, confidence med] src/tasks/turn_segments.jl:90

Claim: A foreign operation inside an Octopus wrapper may lose an external specialization of `Adapt.adapt_structure` on the whole tuple at length 32.

Mechanism: `_foreign_segment_entry` checks only `parentmodule(typeof(x))` of each outer operation. A qualifying `CompositeLine` can contain foreign entries. `_SegmentInput` then adapts members individually, bypassing a method specific to the outer tuple. Preflight and sizing still convert the original tuple at `phase6d_track.jl:962–963,1126,1145`. This concerns whole-tuple extensions only. No in-tree failing case established.

Repro: `julia --project=. -e 'using Octopus; import Adapt; struct LocalOp <: Octopus.AbstractTrackOp; i::Int; end; const W=typeof(Octopus.CompositeLine((LocalOp(0),))); Adapt.adapt_structure(to,xs::NTuple{32,W})=reverse(xs); xs=ntuple(i->Octopus.CompositeLine((LocalOp(i),)),32); @show Octopus.CUDA.cudaconvert(xs)[1].ops[1].i Octopus._convert_segment(xs)[1].ops[1].i'` predicts 32 versus 1 if the wrapper qualifies. Unexecuted. The wrapper declaration and extension support are outside this unit.

## Clean by source comparison

- `_map_tuple_indexed` retains the original `getfield` traversal in ascending order. `_SegmentInput` uses one adaptor for all entries, calling `Adapt.adapt(to)` for each. Per-entry methods for modulation, composite lines, both frame wrappers and `ParticleLinear6D` remain reachable at `phase6d_track.jl:835–840`.
- Preflight and rejection still precede conversion. `_DevicePiece` retains `ops` separately from the converted argument. Refresh still reads host entries and patches only changing positions. Lifted beams retain the shared walker at `turn_segments.jl:211–234`.
- Occupancy cache identity **does change**. The third key component at `phase6d_track.jl:914` becomes `typeof(_DeviceLine(converted))` for prepared launches. Unprepared launches retain host keys. `_DeviceLine` unwraps to the same converted tuple for occupancy and launch at `turn_segments.jl:78,136–137,163–165`. Distinct converted types remain distinct. Explicit block counts bypass occupancy as before. Host preflight and segment-plan keys are unchanged.

The new test compares three ordinary converted lines against raw `CUDA.cudaconvert`. It does not exercise external whole-tuple dispatch or occupancy. Device execution, lifetime under GC, timing and allocation evidence remain unchecked by this reading unit.

## U4 follow-up

Source review only. No concrete regression found. Homogeneous tuples use the original CUDA conversion, which covers U4-1. Heterogeneous tuples defer to external methods on either `Adapt.adapt` or `Adapt.adapt_structure` before indexing.

One coverage gap remains. The new probe exercises only `adapt_structure`. A second probe specializing `Adapt.adapt(::SecondProbe, ops::NTuple{32,Any}) = reverse(ops)` would catch removal of the first `which` check. No Julia or GPU checks run.

## U4 follow-up on the cap and survey

Read-only diff and source review. No Julia, tests or GPU work.

### LEAD U4-2 [Moderate, confidence high] profiling/gpu_element_survey.jl:167

Claim: Relative `OCTOPUS_SRC` can load one source directory and report another.

Mechanism: `include` resolves relative to the script directory, while `abspath` at lines 200–201 resolves relative to the working directory. The scratch regression at `result/perf29/measure/survey_receipt.jl:14–35` uses only absolute paths and bypasses source selection.

Repro: From the repository root, `OCTOPUS_SRC=../src OCTOPUS_SURVEY_BACKEND=cpu OCTOPUS_SURVEY_ONLY=probe julia --project=. profiling/gpu_element_survey.jl` should print one incorrect source path, the parent’s `src/`, before rejecting the synthetic row. Unexecuted.

**Clean by inspection.** All 22 forwarding sites across 19 kernels retain compatible positional arguments. `pic_cuda.jl:86–116` preserves `maxthreads`, cap receipts, stream selection and integer block rescaling. The four bounds calls at 1933–1957 retain `max_blocks`. The fused two-dimensional grid at 1479–1484 retains its x-stride at 6422–6425. Checked all four hybrid sites at `gaussian_pic_cuda.jl:787,797,1174,1183` and both copy sites at `collision_copy.jl:304,311`.

For correctly selected source directories, `gpu_element_survey.jl:591–609,679,710` checks tracking of the entry file, scopes status to the source directory, and forwards both values to the header. The scratch fixture covers clean, unstaged, staged and nested archive cases.

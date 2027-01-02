# U5: lifetime and aliasing of the kept FFT plans in the CUDA PIC repair (ledger row 70.1)

f5e1c641a1fb49f19a2040f7b18f49c0

## Result

Candidate 5 is sound on the lifetime and aliasing side. Two things are left to change, both minor: a false sentence in `docs/current_runtime.md` (U5-4) and an unused buffer (U5-5).

Candidate 1 had two real defects, and both are repaired: a release that an interrupt could leave half done (U5-1, repaired in candidate 2), and device garbage that filled half the card at the 128 mesh (U5-2, measured on candidate 2, repaired in candidate 3). One lead of mine was wrong and is withdrawn (U5-3): the claim that held plans could make a run at mesh 384 fail where the base runs.

## Identity and times

- Base commit 9787056af056b45108139703ed616fbda9f89652. The assigned checkout is unchanged (0 modified files at the end).
- Start 1798875475, end 1798905101 (`date +%s`). Most of it was waiting for the GPU lock.
- Machine: RTX 4500 Ada (24,570 MiB), Julia 1.12.4, CUDA.jl, CUDACore and cuFFT.jl 6.3.1. Load 25 to 40.

| Name here | sha256 of the patch | What changed |
|---|---|---|
| candidate 1 | fdb55511b3a8dc20bbe126fd56b074ba057675e8718186bf65b041dc5c5a74df | the patch I was given |
| candidate 2 | 85ac326d926bad01f7c9b2100d88bf69f42a1b5abcc89fa13c451f697854400c | release in a `finally`, each plan taken out of the dictionary first, release inside `_cuda_pic_reclaim` |
| candidate 3 | 669d3689d9b42c420750fdeb93a14b16fd8726b6c453e7942d1d41c345b0f526 (src tree 19fe7f78) | three slicing arrays freed by hand |
| candidate 4 | 3de01157b564e91df3a179d59a23d44dd115012d9bf5b0cf05157d989972a20e (src tree a051f9fa) | release after every batch |
| candidate 5 | 5d22a7cb28bb952db3f2f9ef3692918287d69ff825683c5cf819950483bc7b62 (src tree 4fd5ef9e) | one release per collision again, none inside `_cuda_pic_reclaim` |

A later candidate 2 file (aa31f0c6...) differs from the one I ran only by a comment in `src/`.

## Scope and method

Read in full for this question: the plan, Green cache, workspace, solve, kick, luminosity and slicing parts of `pic_cuda.jl`; `gaussian_pic_cuda.jl` except the kick kernels; `collision_copy.jl`; the plan cache of `spectral_cuda.jl`; the turn loop in `interface.jl`; the installed cuFFT.jl (6.2.1 to 6.6.0) and the memory code of CUDACore 6.3.1. The packed launch, the tests and the timing evidence belong to the other reviewer.

Probes and logs are in `/var/tmp/octopus-claude-20270102/c4/u5-scratch`. Each was run as `c4/gpu.sh TREE c4/depot-u5 MINUTES LOG PROBE ARGS`.

| Probe | What it does | Finished on (exit status) |
|---|---|---|
| `plans.jl` | life of one plan, work areas | base (0). A first run hung and timed out (124), see "Not run" |
| `faults.jl`, `faults4.jl` | a throw in each phase, NaN in the buffers, the same task again, SIGINT during the release | base (0), candidate 2 (0), candidate 5 (0) |
| `faults2.jl` | reclaims forced inside a collision, candidate 1's release form | candidate 3 (0) |
| `routes.jl` with `detector.jl` | an event behind every transform; NaN poison; 20 PIC and 7 hybrid routes | base, 8 PIC routes (0); candidates 2 and 5, all 27 (0, 0); candidates 3 and 4, 20 PIC (0, 0); candidate 3, 7 PIC routes in Float32 with luminosity off (0) |
| `tasks.jl` | two tasks colliding at once | base (139), candidate 2 (0). The 139 is a fault of my detector at process exit, after the results were printed |
| `memory.jl` | pool, `nvidia-smi` and handles over many turns | base (0), candidates 2, 3, 4, 5 (0) |
| `limit2.jl` | least available memory, with a ballast outside the pool | base at 256 (0), candidate 3 at 256 (0) |
| `race.jl`, `race2.jl` | one handle moved to another stream during a transform | base (0, 0) |
| `slices.jl` | slice members while the freed memory is overwritten | candidate 3 (0) |

## Leads

### LEAD U5-1 [Moderate, confidence high] pic_cuda.jl `_cuda_pic_release_plans!` (candidate 1)
Status: confirmed by a run. Repaired from candidate 2 on.
Claim: an interrupt during candidate 1's release can leave finalized plans in the dictionary, and then every later collision of that task fails.
Mechanism: `foreach(finalize, values(plans)); empty!(plans)` has a gap between the two steps. A finalized plan has handle 0, and `_cuda_pic_plan!` hands it out again. With no `finally`, the failing collision never reaches the release. The base keeps no such state, and its documentation describes a failed call as one the task continues from.
Scenario: Ctrl-C while the plans are given back.
Repro: `faults2.jl` puts candidate 1's form into candidate 3's tree. Stopped by hand after the first plan: 9 entries left, 5 of 5 later calls failed. Real SIGINT sent during the release: in 1 of 12 trials the interrupt fell in the gap, left 8 finalized plans, and both later calls failed. My detector raised its own error there. `faults.jl` without the detector gave `CUFFTError: cuFFT was passed an invalid plan handle`.
After the repair: candidate 5 recovered in 12 of 12 SIGINT trials, candidate 2 in 4 of 4.
Also in candidate 1, by reading: a throw anywhere in the collision skipped the release, so up to 31 handles stayed in use until that task collided again.

### LEAD U5-2 [Moderate, confidence high] pic_cuda.jl `_cuda_indices_from_mask`, `_cuda_slices_from_boundaries` (base code, exposed by the repair)
Status: confirmed by a run on candidate 2. Repaired from candidate 3 on.
Claim: without the collections that the plan cache had forced, device temporaries fill the pool to about half the card.
Mechanism: on the base, FFT plans made Julia collect about once per turn, which also freed the slicing arrays (about 0.5 GB per turn). Candidate 2 collects 0.05 times per turn.
Scenario: a second process on the same card finds 7 GB less than before. The process itself should not fail, because an allocation that runs short collects first.
Repro: `memory.jl Float32 128 1000 100`. `nvidia-smi` at turn 1000: base 5,140 MiB, candidate 2 12,554 MiB, candidate 3 2,538 MiB.

### LEAD U5-3 [withdrawn] held plans and memory at mesh 384
What I claimed: at meshes where a plan owns a work area, the base can free idle work areas when memory runs short and the candidate cannot, so a run could newly fail.
Why it is wrong: on cuFFT.jl 6.2.1 to 6.5.1 nothing frees an idle handle. The handle cache is not registered with CUDA.jl's reclaim, so neither `CUDA.reclaim()` nor the retry after a failed allocation touches it. Only 6.6.0 registers it, and there a handle owns no work area. After full collections and `CUDA.reclaim()`, 65 handles stayed on the base and 31 on candidate 5.
An earlier form of the claim, for meshes 128 and 256, was also wrong: plans have no work area there.
Candidate 4 was built on this lead. It gained no memory, and candidate 5 rightly drops it. My first ballast run at 384 is void, because it left the retained work areas out of the count.

### LEAD U5-4 [Minor, confidence high] docs/current_runtime.md, the paragraph the patch adds (candidate 5)
Status: open, by reading.
Claim: the text still says the plans go back "also when it throws, or earlier if device memory runs short". Candidate 5 has no earlier release.
Mechanism: the sentence was written for candidate 2, whose `_cuda_pic_reclaim` released the plans.
Repro: `grep -n "earlier if device memory" docs/current_runtime.md` finds it; `_cuda_pic_release_plans!` is called only from the two `finally` blocks.

### LEAD U5-5 [Minor, confidence medium] pic_cuda.jl:2875 (candidate 5)
Status: open, by reading. No candidate was run for memory in these modes.
Claim: `:node` and quadratic modes allocate a `spectral` buffer in the `:standard` workspace and never use it.
Mechanism: these modes take only the bounds and luminosity buffers from that workspace and transform in the `:node` one.
Size: 60 planes at 15 slices, so 60 MiB at mesh 128 and 240 MiB at 256 in Float64. The base already leaves other buffers of that workspace unused in the same way.

### LEAD U5-6 [Minor, confidence high] pic_cuda.jl:2241, `_cuda_pic_node_mesh!(::Nothing, ...)` (base and every candidate)
Status: neighbour, unchanged by the patch. Confirmed on the base.
Claim: `:node` with `green_cache=false` makes one plan per node mesh, about 480 per turn with 15 slices, and the plan cache then forces about 15 collections per turn.
Repro: `memory.jl Float64 128 16 8 node nocache`: 15.25 collections and 460 ms per turn.
Cure: pass the workspace's plans here, as the other Green builds do.

## The five questions

**1. A collision that throws. Settled as fine for candidate 5.** Five routes (indexed with and without the Green cache, node, sequential, hybrid indexed), a throw injected in up to six phases, as an error and as an interrupt followed by NaN in the charge, field, Green and spectral buffers. Every throw left 0 plans and 0 extra handles. The same task then agreed with a clean task within a clean repeat (7e-16 to 2.9e-14; repeats 2.6e-15 to 3.1e-14). The base passes the same probe. Every buffer is fully overwritten before use.

**2. A plan reaching another stream. Settled as fine.**
- By reading: held plans run in two helpers, called from eight functions, all on the calling task's stream. The `@async` blocks run the luminosity, which has no FFT, or field solves with their own plans. The release waits for that one stream, including on early returns, one-pair batches and empty slices, since it sits in the outer `finally`.
- By runs: on candidate 5, 27 routes in Float64, no handle was given back or moved while its transform ran. With two tasks at once (candidate 2), handles moved between streams 1,782 times, never during a transform, and results agreed with each task alone (1.4e-13 against a repeat of 1.3e-13).
- Limit: I could not show that such a move does harm. I forced 119 of them, 100 with a work area, and the second stream's result was never wrong. The wait is a precaution, not the repair of a demonstrated fault.

**3. Is the charge free when the potential overwrites it? Settled as fine.** On candidate 5, 27 routes including TSC, `:lattice`, node, quadratic, gathered, sequential and hybrid, I filled the charge, Green and spectral buffers with NaN after their last use and every reusable buffer after the collision. No result moved beyond a repeat. Luminosity off: 7 routes in Float32, on candidate 3. By reading:
- The luminosity uses its own grids and never the charge.
- `green_spectral` written in place has no earlier holder, because it is read only within the same batch.
- Views passed to a plan are contiguous, so they are ordinary device arrays.
- The key `(make, size)` cannot mix element types: a workspace has one type and a mixed beam pair is refused. It cannot mix devices either, since the workspace is keyed by device.

**4. Device memory.** One process each, 15 slices, a million particles per beam, `nvidia-smi` in MiB.

| Run | Base | Candidate 2 | Candidate 3 | Candidate 5 |
|---|---|---|---|---|
| Float32 solver, mesh 128, turn 1000 | 5,140 | 12,554 | 2,538 | not run |
| Float64, mesh 256, largest sample in 200 turns | 20,906 | 13,120 | 8,288 | not run |
| Float64, mesh 384, range over 90 turns | 16,410 to 18,240 | not run | not run | 16,584 to 20,234 |

- I expect candidate 5 to match candidate 3 at 128 and 256: they differ only in a release inside the reclaim. That is not measured.
- Slope: the pool still creeps on candidate 3, by 1.1 GiB from turn 100 to 1000 at 128, about as much as the base. At 256 it was still rising by about 0.5 GiB per 25 turns at turn 200. It is garbage, not a leak: after a full collection 465 MiB are live at 128 and 2,642 MiB at 256.
- Live memory rises by exactly the new `spectral` buffer: 240 MiB at 256, 540 MiB at 384.
- Ballast, Float64, mesh 256, 200,000 particles: the base runs with 3.0 GiB available and fails at 2.8. Candidate 3 runs at 2.8 and fails at 2.6.
- `finalize` returns a handle at once (in use 1 to 0, idle 0 to 1). A second `finalize` and four later full collections do not return it again.

**For the documentation: work areas at mesh 384, Float64, 15 slices.**

| | Base | Candidate 5 |
|---|---|---|
| FFT handles kept by the process | 65 | 31 |
| Work areas they own | 9,999 MiB | 8,649 MiB |
| Pool reserved over 90 turns | 6,144 to 9,056 MiB | 7,712 to 11,360 MiB |

Once made, these work areas stay until the process ends, on the base as well. The repair lowers them by 1.3 GiB (14 %) but does not remove them, and the pool grows by more than that, so the total is not lower. Work areas in Float64 by solver mesh: none at 16 to 1024 in powers of two, nor at 48, 50, 96, 100, 125, 160, 192 and 240. At 127, 250, 255 and 384 they are as large as the data. In Float32 only 127 and 250 of these need one.

**5. Neighbours.**
- Three routes still plan per call: PIC without batched transforms, `:node` Green tables with `green_cache=false` (U5-6), and the hybrid's sequential route. The author's report missed the last one. The documentation now lists all three.
- The spectral solver keeps two plans per workspace in a cache with a fixed key, hands them between streams with an event, and returns them in a `finally`. The soft Gaussian solver has no FFT. I found no cache keyed by a per-turn quantity.
- By reading, with 16 slices or more one collision holds more than 32 handles. CUDA.jl then collects whenever it finds no idle handle, which should be limited to the first turn.

**The slicing frees (candidate 3, same code in candidate 5). Settled as fine.** By reading, the three arrays never leave their functions, each is a fresh array, all readers run on the calling stream, the free is ordered on that stream, and a second free is ignored. By a run, slice members matched the CPU's in every case while the freed sizes were taken and overwritten at once, by one task, by two tasks with a third filling, and with lost particles allowed. Whole collisions on PIC, hybrid, soft Gaussian and spectral agreed with their repeats. There was no positive control, so this does not prove that the overwriting always hit the freed block. `:equal_count` does not use the changed code.

## Not run or not complete

- Candidate 5: memory at 128 and 256, ballast, two tasks at once, luminosity off, Float32 routes, node and quadratic memory. The figures above are from the candidates named.
- Any ballast result at 384. The corrected probe was dropped with the rest of the queue at your request.
- Candidate 1's memory. Its collection rate is in the author's report.
- CUDA.jl other than 6.3.1 (read only), the A100, several ranks, more than one collision per turn, a real out-of-memory or kernel exception inside a collision, `Pkg.test`.
- In `plans.jl`, applying a ComplexF64 plan in place to a ComplexF32 array overflowed the stack and hung until the time limit. Mixed beam types are refused before any plan is made, so the solver cannot reach it. I removed the line.
- In the first fault run on candidate 2, two sections did not test what they say, because my overrides had not taken effect. `faults2.jl` replaces them.
- One command was denied: a loop with `rm -f` on a path built from variables. I did not retry the removal. No file was deleted and nothing depended on it.

# Review U6: packed launch, tests and evidence of the row 70.1 repair

3c035a3f4da948099fe60f5db045d241

- Base commit 9787056a. Reviewed patch `candidates2/pic_host_time.patch`, sha256
  fdb55511b3a8dc20bbe126fd56b074ba057675e8718186bf65b041dc5c5a74df ("candidate 1").
- The coordinator adopted early leads while I worked. I then tested candidate 2 at sha256 5fb04abd
  (`u6-scratch/candidate2-v3.patch`). The latest I have seen is aa31f0c6 (`candidate2-v5.patch`). It differs from
  5fb04abd in one source comment and in the argument mix of the launch-bytes test.
- Start 1798875474, end 1798880663 (`date +%s`).

## Result

The packed launch is sound in everything I could run: same compiled form, same results bit for bit, same cap, warning and
receipt. Old and new physics agree within the spread of twelve runs per precision. The gain and the account follow from
the raw files. The defects were in the tests, one document sentence and some evidence statements. Candidate 2 fixes those
I could check. Seven GPU jobs are still queued (last section), so the `@inline` mutant and the launch-bytes limit have no
GPU result yet.

## What ran

Logs and scripts are in `/var/tmp/octopus-claude-20270102/c4/u6-scratch/`.

| Run | Where | Exit |
|---|---|---|
| `ptx_cpu.jl`: 8 kernels, 2 precisions, 2 bounds settings, 3 forms, `ptxas -v` | CPU | 0, both settings |
| `order.jl`, `infer.jl`, `name.jl`, `pins.jl`, `argcount.jl` | CPU | 0 (`argcount.jl` once cut short by `head`) |
| Source sweeps and launch pins, candidate 1 (`sweeps-cpu.log`) | CPU | 1, one red testset: U6-2 |
| The same on candidate 2, sha 85ac326d (`sweeps-c2.log`) | CPU | 1, the routes testset only: `CUDA` undefined, fixed since |
| `capture.jl`, Float32 solver on Float64 beams | GPU | 124, limit reached after 5 PIC routes and 1 hybrid route |
| `capture.jl`, Float32 solver on Float32 beams, 2 routes | GPU | 0 |
| `phys.jl`, base and candidate 1, 6 runs per precision each | GPU | 0 and 0 |
| `mutants.jl` on candidate 2 (`mut-c1.log`) | GPU | 0 |
| `reader.py`, `stages_u6.py`, `phys_cmp.py`, `verify/pic.py` | CPU | 0; the verifier exits 1 on the base source, as it should |

## Leads

### LEAD U6-1 [medium, confidence high] test/suite/cuda.jl:1049 (candidate 1)
Claim: the handle testset passes when the plans are never given back.
Mechanism: it counts handles around a third turn of the same task. Plans kept in that task's workspace are already in `before`.
Repro: `_cuda_pic_release_plans!` replaced by a no-op, routes "indexed wavefront" and "hybrid". Result: 2 pass, 0 fail.
Confirmed by a GPU run. This is the author's first version, which took a neighbouring task from 1 to 30 collections per turn.
Candidate 2 closes it. Same process, handle half, same two routes:

| Mutant | Result |
|---|---|
| none | passes |
| no release anywhere | red, 7 handles kept on each route |
| release missing in `_cuda_pic_collide!` | red, PIC route only |
| release missing in `_cuda_gpic_collide!` | red, hybrid route only |
| release on the normal path only | red at the collision that throws, 4 kept |

### LEAD U6-2 [high for the gate, confidence high] test/suite/cuda.jl:1018 (candidate 1)
Claim: the new packing testset turns an existing testset red.
Mechanism: `@allocated` outside `least_allocated` is refused by test/suite/core.jl:771.
Repro, no device needed: `test/run_extracted_testsets.jl "Every allocation pin reads the least of several measurements, or is
exempt by name with its reason"`. Candidate 1: 8 pass, 1 fail, naming the line. Candidate 2: 9 pass. Confirmed by runs.

### LEAD U6-3 [medium, confidence high] src/tasks/strongstrong/pic_cuda.jl:45-54
Claim: nothing in candidate 1 fails if the call-site `@inline` is removed.
Mechanism: no test looks at the device form.
Repro: `mut_noinline.jl`, then the packing testset. It passes on the CPU; its device half does not look at the form either.
In the CPU compiles the stack grows by 664 to 2,648 bytes in all 32 cases. Registers grow only where they were below 255.
Candidate 2 compares registers, ceiling and local memory with the plain form. That should go red. The GPU run is pending.

### LEAD U6-4 [low, confidence high] test/suite/cuda.jl, "A launch with 32 or more arguments packs them in order"
Claim: with plain numbers as arguments, `long < 3 * short` does not see an unpacked launch of 32 arguments.
Repro on candidate 2, 5fb04abd. Threshold 40: testset green. Threshold 46: red, 30,496 bytes against a limit of 25,632
(31 arguments: 8,544). Candidate 1 never measured 32. Confirmed by a GPU run.
By reading, threshold 40 would still fail candidate 2's kernel loop, as three kernels would have no packed instance.
The coordinator has changed the argument mix. Its byte counts are pending, so I cannot yet say whether the factor 3 is right.

### LEAD U6-5 [low, confidence high] docs/current_runtime.md:876-879 (candidate 1)
Claim: the sentence that a turn of the batched routes builds no plans is false for one of them.
Mechanism: `interaction_grid=:node, green_cache=false` calls the Green build without the workspace (pic_cuda.jl:2229), one
`fft` plan per mesh. The report also lists two such routes; the hybrid's sequential route (gaussian_pic_cuda.jl:1110, 1152)
is a third, and detailed phase timing also leads to one plane at a time. By reading. Candidate 2 names all three.

### LEAD U6-6 [medium, confidence high] candidate 2 at d33e3756, the kernel loop of the routes testset
Claim: no listed route compiled `_cuda_pic_kick_node_kernel!` (33 arguments), so the loop would fail on it.
Mechanism: only the sequential node route launches it; the listed one launches the 29-argument indexed kernel. By reading.
Later versions run that route first.

### LEAD U6-7 [low, confidence high] src/tasks/strongstrong/pic_cuda.jl, comment on `_CUDAPackedKernel`
Claim: packed kernels lose their name in device traces, and candidate 2 first said the name was still in the symbol.
Repro: `name.jl`. The packed entry has 294 characters and holds neither "kick" nor "_cuda_pic". trace_fix.tsv agrees.
Effect: a filter on "kick" finds nothing and all eight kernels share one name. Confirmed on the CPU. The comment is now right.

### LEAD U6-8 [low, confidence high] candidates2/pic_host_time.md, statements that do not follow from the data
- "After the repair", column "Device ms", is from `trace.tsv`, arm `persist+group`: a prototype, not the repaired tree. The
  repair's own trace is `trace_fix.tsv`, arm new. Totals are close: 38.9 against 38.5 to 38.9 ms.
- "113 us per submission and a final wait of 44 us before, 28 us and 944 us after" is from `account2`, which the report
  rejects as a baseline. At 15 pairs the clean files give 83 and 364 us before, 20 and 1,057 us after. Before the repair the
  kick is clearly limited by the host up to 10 pairs, where the wait is about one kernel. At 15 pairs it is not.
- "21 to 23 us" per slicing wait is 20.0 to 22.1 us.
- "Then the host needs 59.3 ms" adds two medians. The median of the sum is 57.9 ms.
- "Every caller of the changed helpers" is too strong. The 33-argument node kick and the 36- and 44-argument hybrid kicks
  were not run.
- The claim that the `@inline` costs 3.6 times on the device was measured on the nine-tuple prototype, not on `_CUDAPackedKernel`.
- Confound, not harmful: the arms of `ab32` share cuFFT handles. In all 13 odd rounds the repaired arm's one collection was
  asked for by the plan cache, in none of the 13 even rounds. It ran after the `packed` arm in the odd rounds. Alone in its
  process the repaired tree had no such request, so `ab32` slightly understates the gain.

### LEAD U6-9 [low, confidence high] verify/pic.py, last check
Claim: the verifier passes on a source that has lost the repair's fragile parts.
Repro: delete every release call from pic_cuda.jl, keep the definition, remove `@inline`. It prints PIC HOST TIME VERIFIED.
Confirmed by a run. Suggested patterns were sent to the coordinator.

### LEAD U6-10 [low, confidence medium] cost of the new routes testset in the gate
Two of its thirteen routes took 118 s, compilation included, and one hybrid pair kick took about two minutes to compile in
both forms in my probe. The complete testset was not timed here. If it is too slow, four PIC kernels and one hybrid kernel
would still catch a lost `@inline`, since all eight share one wrapper.

## Settled as fine

1. **Compiled form.** Eight kernels have 32 or more arguments: 32, 33, 36, 43, 44, 45, 45 and 47.
   - CPU, sm_89: registers, stack, spills, device calls and exception sites are equal in 32 of 32 comparisons. Opcode counts
     differ only in parameter loads, so there is no added throw or call. The order of compilation does not
     matter for the four PIC kernels (the hybrid ones were not checked for that).
   - GPU, at the real launch on the real route, bounds checks auto, Float32 solver: registers, `maxthreads` and local memory
     equal for the four PIC kernels (the quadratic one in both argument forms) and the 47-argument hybrid kernel.
   - The 45-argument kick reads 150 registers on the device and 112 in my CPU compile. I did not find out why. Plain and
     packed agree in both.
2. **Results of the launch.** One launch of each form on the same inputs gave bitwise equal coordinates in all eight GPU
   captures, and the particles moved.
3. **Cap, warning, receipt.** With `kick_threads = 1024`, above every ceiling, text, `_id`, `maxlog` and receipts are equal in
   both forms on all eight captured routes, kernel name included.
4. **Other launches with 32 or more arguments.** None. The longest raw `CUDA.@cuda` site in src/ and ext/ has 23. No other
   code reads `nameof` of a strong-strong kernel, except the ceiling testset, which asserts raw kernels only.
5. **Argument conversion.** Views reach the kernel as the same device types inside a tuple. The launch has no dynamic call
   in the optimized host code.
6. **Launch-site pins.** Five source mutants, all caught: a raw packed launch inside the cap function, one in a new function,
   a second compile-only site, a long kick launched raw, a long kernel without its stride loop. Unmutated: all four pins pass.
7. **Mutants of `_cuda_packs`.** Two arguments swapped across packs, and the last pack lost: both caught on the CPU.
8. **Physics.** Separate processes, base against candidate 1, a million particles, 15 turns. Medians over run pairs:

   | | base-base (15) | new-new (15) | new-base (36) |
   |---|---|---|---|
   | Float32 luminosity | 6.3e-7 | 5.8e-7 | 5.7e-7 |
   | Float32 emittance | 2.8e-6 | 2.4e-6 | 2.9e-6 |
   | Float32 coordinates, beam 1 / 2 | 1.27e-4 / 2.0e-5 | 1.24e-4 / 1.9e-5 | 1.25e-4 / 2.0e-5 |
   | Float64 luminosity | 1.1e-15 | 8.9e-16 | 1.2e-15 |
   | Float64 emittance | 4.0e-15 | 4.0e-15 | 6.1e-15 |
   | Float64 coordinates, beam 1 / 2 | 2.4e-13 / 3.6e-14 | 2.3e-13 / 3.7e-14 | 2.4e-13 / 3.7e-14 |

   The Float64 emittance medians differ most, but the ranges overlap (up to 1.0e-14 across, 9.6e-15 within).
   Of 42 shifts of a mean, the largest is 3.0 standard errors, as chance allows. Coordinates are a fixed sample of 40,000
   particles. This covers the default PIC route. For the others there are the author's small runs, one repeat each.
9. **Numbers that follow.** Both account tables (host, wait, collector, allocation), `ab32`, `ab64`, the paired changes in
   both orders, collections and their cause, cost with the collector off, stamp residual, traced totals, 163 to 7 kB and 86 to
   21 us per kick. Without the first six rounds the changes are -28.2 % and -10.6 %.
10. **Verifier.** Passes on candidates 1 and 2 with the raw files in place, fails on the base source.
11. **Sweeps.** `Core.Box`, detached docstrings, control characters, stride pin and parser pin pass on both candidates.

## Not run or pending

Seven jobs wait behind the emittance scan. They write to `u6-scratch/` and need no further action:

- `mut-c2-noinline.log`: `@inline` removed, PIC kernels.
- `bytes-auto.log`, `bytes-yes.log`: launch bytes at 31, 32, 33, 36, 45 and 47 arguments, packed and unpacked, with the new
  argument mix, then the testset at thresholds 32, 40 and 46.
- `capture-64-64-pic.log`, `capture-64-64-gpic.log`, `capture-64-32-gpic.log`, `capture-64-32-pic-yes.log`: bitwise, cap and
  register captures for Float64, for the other hybrid kernels and under `--check-bounds=yes`.

`u6-scratch/guard.sh` stays alive with them. It ends any of these jobs 15 s past its limit and exits with the last one.

Not run: the complete routes testset of candidate 2, unmutated; any new testset in a process with other tests before it; CUDA.jl
6.2.1 and 6.6; the A100. The physics runs used candidate 1, not candidate 2.

Two events to record. My first probe hung after its SIGTERM and held the GPU lock about five minutes too long, until I killed
it. One command was denied because of an `rm` with variable paths. The deletion was not needed and was dropped.

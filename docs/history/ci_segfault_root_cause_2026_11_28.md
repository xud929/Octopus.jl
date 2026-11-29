# The intermittent signal 11: the suite's precompile probe replaced the test process's own package image (2026-11-28)

CI run 504 on `bbe7469` (a markdown-only commit whose code had passed CI three hours earlier)
died seven minutes into the test step with `Package Octopus errored during testing (received
signal: 11)`. It was the crash the `docs/todo.md` row "CI segfault on Julia 1.12.6" had tallied
since 2026-08-12 (two deaths in about 330 runs before the 2026-08-14 re-float, none in the 163
runs after it until this one) and the row F-244 had seen locally (four deaths in twelve native-arm
runs on 2026-10-19, always at one testset, no core captured). This record names the cause, a
chain of four facts:

1. the suite's testset "The module precompiles without overwriting its own methods"
   (`test/suite/core.jl`) ran `Base.compilecache(Octopus)` in a child with the test process's
   own Julia binary, flags and project, so the child unconditionally rebuilt Octopus's package
   image and **replaced on disk the file the running test process had mapped**;
2. two builds of the same source are not laid out alike (`.eh_frame` moves by 16 to 64 bytes);
3. Julia's package images carry no `.eh_frame_hdr` and are not registered with libunwind (only
   JIT code is), so every libunwind lookup into a package image takes libunwind 1.8.1's fallback,
   which **re-opens the image file by path and takes `.eh_frame`'s address from that file**;
4. libunwind does that lookup **with every signal blocked**.

After the replacement, every unwind through precompiled Octopus code (every exception's
backtrace) walked the old image's bytes at the new image's `.eh_frame` offset. Usually the walk
returned garbage or nothing; when it followed a garbage CIE offset into unmapped memory, the fault
could not be delivered to Julia's handler and the kernel killed the process: signal 11, no Julia
banner, no kernel log line, at whatever testset next threw through an unlucky frame. The fix
gives the probe a depot of its own; two new pins, each shown red on the unfixed tree, keep it so.

## 1. The failure and its signature

- **Run 504.** Run id 46197394054, job 141141586428; Julia 1.12.7, runner image `ubuntu-26.04`
  20261122.9.1, CPU `znver4` (runs 500, 502 and 503 had the same CPU class; 503 passed on the
  same code). The owner's download of the job log shows 45 testset summaries, every one passing
  (the CUDA-coverage `@test_broken` is the expected one without a GPU). The last summary is
  "Edwards-Teng: normalizer (B10) ..." at 22:43:00.05Z; Pkg's `received signal: 11` follows at
  22:43:11.28Z, so the process died about 11 s into "LinearOptics: the shared optics object
  feeds every consumer by one flattening rule" (14.4 s locally). The runner stamped that last
  summary row only when the next output arrived, a quirk the same log shows without a crash
  (the Stage 8 tables row, 23.3 s late).
- **Tally.** Since the 2026-08-14 re-float CI ran 164 times with 8 reds; seven have named causes
  in the ledger (416-418, 434, 436, 437, 502), so 504 was the first signal 11 since then.
- **No banner.** Between the last summary and Pkg's error there is nothing: no `[pid] signal 11
  (1): Segmentation fault`, no `in expression starting at`. Probes on this machine showed Julia
  1.12 prints that banner for a segfault on the main thread, on a worker-thread task and even on a
  foreign pthread (a `strlen(NULL)` thread start); so the run-504 process was killed without its
  handler running. The four F-244 local logs (in both the `2>&1` and the `script` pseudo-terminal
  gate scripts) have no banner either, and the kernel ring buffer, which reaches back to
  2026-10-18 11:44, holds no `segfault at` and no `bad frame` line at any of their four times.
  Both silences fit a fault taken while SIGSEGV was blocked.
- **Ruled out on the way.** No library replaces Julia's signal handlers (an allocation-free
  watchdog compared the SIGILL, SIGABRT, SIGBUS, SIGFPE, SIGSEGV and SIGUSR2 dispositions every
  second in every capture run below: no change in any). `Pkg.test` runs with `--check-bounds=yes`,
  so an out-of-bounds index in Julia code throws rather than corrupts. A read-only audit of every
  concurrent region in `src/` and `ext/` (the single spawn site `_run_logical_workers` and its 26
  call sites, the sticky `@async` CUDA stream tasks, the one `Timer`, every module-level mutable
  container) found no unsynchronized mutation of a shared container. Child stdout through a pipe,
  as on the runner, survives a crash, while stdout redirected to a file is block-buffered and lost:
  CI's death sites are the true ones, file-redirected local logs' are not.

## 2. The capture

A reproduction farm ran on the 128-thread GPU box from 20:30 to 22:57 EST, every slot a full
`Pkg.test` lane in its own worktree on `/dev/shm`, with its own `TMPDIR`, a compile depot of its
own placed first (`JULIA_DEPOT_PATH="<slot depot>:/home/cfsd/dxu/.julia:"`; packages and
dependency caches from the user depot, Octopus's per-path image in the slot's), `ulimit -c
unlimited` and the machine's `core_pattern = core`:

- 20 CI-like slots: Julia 1.12.7 (CI's), `CUDA_VISIBLE_DEVICES=""`, `--threads=4`,
  `JULIA_CPU_THREADS=4`, `OPENBLAS_NUM_THREADS=4`, each pinned to two physical cores (`taskset`,
  four hyperthreads); ten of them with a `GC.gc(false)` every 50 ms from an interactive-pool task;
- 2 slots in the F-244 configuration (Julia 1.12.4, CUDA active, default threading);
- 6 stress loops re-running the two crash-site testsets ("LinearOptics ..." and "One rng_id
  policy ...") extracted, two of them with the runtime method redefinitions of `core.jl` too.

Result: 22 completed full runs, 20 passes (the first run of every CI-like slot) and **2 deaths
with the run-504 signature**, slots 12 and 19 (both GC-stress slots, both in their second run,
both at the run-504 testset, about 5 s after the same Edwards-Teng summary). The stress loops ran
24,545 block executions without a death. Both deaths left a core; the two read alike:

```
Program terminated with signal SIGSEGV, Segmentation fault.
#0  dwarf_readu32 ()                                   libunwind.so.8
#1  parse_cie ()
#2  _ULx86_64_dwarf_extract_proc_info_from_fde ()
#3  linear_search ()
#4  _ULx86_64_dwarf_callback ()
#5  dl_iterate_phdr ()                                 libc.so.6
#6  _ULx86_64_dwarf_find_proc_info ()
#7  fetch_proc_info ()
#8  find_reg_state ()
#9  _ULx86_64_dwarf_step ()
#10 _ULx86_64_step ()
#11 jl_unw_step ()      src/stackwalk.c:585
#12 jl_unw_stepn ()
#13 rec_backtrace ()    src/stackwalk.c:227
#14 record_backtrace () src/task.c:407
#15 ijl_throw ()        src/task.c:796
#16 jfptr_YY.ElementMetaYY.10_14901 () from .../compiled/v1.12/Octopus/EFkxE_esuDc.so
```

(slot 12's frame 16 is a `NamedTuple` constructor in its image). The faulting thread is the main
thread, throwing an ordinary exception; `$_siginfo` gives `si_code = 1` (SEGV_MAPERR) at
`0x7f8fcf08647c`, an address in no mapping, about 1.7 GB below the image (a garbage 32-bit CIE
offset reaches that far). `eu-readelf -n` on the cores gives the faulting thread `sighold:
~<9,11,19,32-33>`: every signal blocked, SIGSEGV shown clear only because the kernel unblocks it
to force the kill (9 and 19 cannot be blocked, 32 and 33 are glibc's). The only file path among
the values on `dl_iterate_phdr`'s stack frame is the callback's `dlpi_name`, Octopus's package
image; and gdb reports that image's mapping as `(deleted)` with a *different* file now at its path
(`.dynamic section ... is not at the expected address`).

## 3. The mechanism

**libunwind** (Julia 1.12.7 ships LibUnwind_jll 1.8.1+2; `src/dwarf/Gfind_proc_info-lsb.c` at
v1.8.1):

- `dwarf_find_proc_info` (line 806) sets the signal mask to `unwi_full_mask` around
  `dl_iterate_phdr (dwarf_callback, ...)`;
- `dwarf_callback`, for an object with no `PT_GNU_EH_FRAME` (line 642), calls
  `dwarf_find_eh_frame_section(info)` (lines 521-557), which `elf_map_image`s the object's file by
  `info->dlpi_name` and returns the **file's** `.eh_frame` `sh_addr` plus the load base, and then
  `linear_search`es from there with the FDE count unknown and `max_load_addr` as the end (line 730).

**Julia 1.12.** No package image has a `PT_GNU_EH_FRAME` (0 of the 60 images sampled from
`~/.julia/compiled/v1.12`; `libjulia-internal` and `sys.so` have one). `register_eh_frames`
(`src/debuginfo.cpp`), which hands libunwind a sorted table, is called only for JIT objects
(`src/jitlayers.cpp:1177`); for a package image `jl_register_fptrs_impl` records symbolization
data only. A package image's cache-file name (`compilecache_path`, `base/loading.jl:3229-3250`) is
a CRC of the active project, the sysimage, the Julia binary, the cache flags, the CPU target and
the preferences; `Base.compilecache` writes unconditionally into `DEPOT_PATH[1]`; and loading a
cache `touch`es its `.ji` (lines 1927 and 2157) so that it is tried first next time.

**The trigger.** The probe in `test/suite/core.jl` launched `$(Base.julia_cmd()) --project=
$(pkgdir(Octopus)) -e 'Base.compilecache(...)'`: the test process's binary, sysimage and flags,
the package's project, so the name of the file it wrote was the name the test process had loaded
its Octopus image from, and the rename replaced it under the running process.

Measured, in a scratch depot on `/dev/shm`:

- **E1, builds differ.** Three `Base.compilecache` runs of one tree with one key gave three
  binaries (md5 `0afd3bae9b21`, `961d03acc0d8`, `495d683548f4`), `.text` sizes `0x276de8`,
  `0x276ec8`, `0x277428`, and `.eh_frame` at `0x11e00`, `0x11dd0`, `0x11dd0`; the images loaded in
  the later experiments had it at `0x11e10`, `0x11df0` and `0x11dc0`. Sometimes a replacement keeps
  the offset; usually it moves.
- **E4, the lookup reads the file.** In a process that loaded Octopus, libunwind's own
  `unw_get_proc_info_by_ip` (`_ULx86_64_get_proc_info_by_ip`, the same `dwarf_find_proc_info`
  path) at 400 addresses spread over the image's executable segment found an FDE for 398 of them.
  After the probe's command replaced the file (`.eh_frame` `0x11dc0` -> `0x11e00`), the same 400
  lookups found **0**, none identical to before. Under `strace -e trace=open,openat` each phase
  opened the image file 399 times (`openat(..., O_RDONLY)`, libunwind's `elf_map_image`; the
  loader's two opens carry `O_CLOEXEC`).
- **E2/E3, the narrowing.** Repeated throws from one site never re-read the file (libunwind's
  register-state cache is keyed by instruction pointer), and throw sites with call signatures the
  image never precompiled are compiled at run time as JIT code, which *is* registered; so a
  harmful lookup needs a first unwind through a precompiled frame after the replacement. The suite
  throws through hundreds of such frames (every `@test_throws` on a precompiled path), and both
  cores died throwing from one.

Why the crash is rare and moves around: the replacement happened in every full run, but harm
needs a shifted `.eh_frame` and a misaligned walk that meets unmapped memory before it ends, and
the first such walk falls wherever the next unlucky exception does. The CI depot cache restores
the previous run's images, which is consistent with every CI run being exposed. Both farm deaths
were in GC-stress slots and in second runs (0 of 20 first runs, 2 of 20 second runs at the crash
site; 2 of 10 GC-stress slots, 0 of 10 plain ones): counts too small to rank either factor.

## 4. The fix and its pins

- **The probe gets a depot of its own** (`test/suite/core.jl`): the child runs with
  `JULIA_DEPOT_PATH` set to a fresh `mktempdir()` followed by the test process's own
  `DEPOT_PATH`, so `Base.compilecache` writes into the temporary depot and reads every dependency
  from the real ones. The probe still forces a full precompile and still reads its stderr for
  overwrite warnings (its two original pins are unchanged).
- **Its regression pins.** After the probe: (a) the probe's depot holds an Octopus `.ji` (it
  compiled, and the environment variable was read, not just set); (b) every Octopus cache file in
  the test process's depots is unchanged, by inode and size (loading `touch`es a `.ji`, so mtime
  is no identity; a rewrite is a rename onto a new inode). Shown red with the unfixed invocation
  (the extracted block, scratch depot): (a) failed, and (b) evaluated to the loaded image
  replaced, `EFkxE_xau8f.ji` inode `0x56f69` -> `0x56f70`, `EFkxE_xau8f.so` inode `0x56f6c` ->
  `0x56f73`, 28,939,272 -> 28,939,800 bytes. Green with the fix: 5 of 5 in 25.7 s.
- **The class pin** (`test/runtests.jl`). The driver records every package image this process
  has mapped (`Base.pkgorigins`, each `.ji` and its `.so`, by inode and size) after its top-level
  `using`s, and the run's last testset, "The run left every package image this process mapped in
  place", requires them all unchanged, with an anti-vacuity pin that Octopus's own image is among
  them. It runs in every lane and every `only=` selection. With `HEAD`'s probe (an `only=core`
  run) it was red naming exactly the replaced image (`EFkxE_onRel.ji`, `EFkxE_onRel.so`); its
  first draft, which also compared mtimes, was red on ten dependency `.ji` files the probe had
  only loaded, which is how the `touch` was found. With the fixed probe: green, 2 of 2, beside the
  probe's 5 of 5 (`only=core`, exit 0).
- **The unwinder stays intact.** E4 with the fixed probe: the on-disk `.eh_frame` did not move,
  398 lookups found an FDE after the probe as before, 399 of 400 results identical (the one
  difference is an address that found no FDE either time, whose output buffer keeps the previous
  lookup's bytes).

The suite's 13 other Julia launch sites (`Base.julia_cmd()` in `legacy.jl` and
`artifact_observers.jl`, some in loops) only load Octopus, and code loading accepts any valid
cache file whatever its name, so they are expected to reuse the image the test process uses
rather than compile one; the MPI-launcher children also load MPI, whose extension image the test
process never maps. That expectation is not measured child by child: the class pin measures its
consequence on every run. No tracked code that runs calls `Base.compilecache` besides the probe
(the copies under `docs/history/` are frozen audit probes).

## 5. What it explains, and what it leaves

- It explains every recorded death of this class: the two August CI deaths, F-244's four local
  ones (the probe ran in every native arm; F-244's runs failed at one site and passed in the
  next six, as a per-build layout would make them) and run 504. The probe has existed since the
  Part 6 §8.7 guard. It also gives a mechanism to the `experiences.md` rule "Nothing that
  recompiles may run while a gate or a launcher does": any process that recompiles, with the
  same key, a package image a running process has mapped breaks that process's unwinder the same
  way, inside the suite or outside it.
- The hazard is general to Julia 1.12 with libunwind 1.8.1: images without `.eh_frame_hdr`, a
  fallback that reads them back from disk by path, and that lookup under a full signal mask. It
  has not been reported upstream (an owner's decision; this record is the reproduction: the E4
  probe below with a `Base.compilecache` of any package the process has loaded).
- The CI workflow keeps a core-capture instrument from the same batch: on a failed test step it
  writes cores to a file and `.github/ci_core_report.sh` posts the faulting thread and the last
  testset summaries as annotations, readable without a token, so a recurrence of any silent death
  names itself.

## 6. Reproduction

The farm's scripts were scratch (`/dev/shm/octopus_segv`, removed after the batch); its
configuration is section 2. The decisive probe is E4, run as
`JULIA_DEPOT_PATH="<scratch>:<your depot>:" julia --check-bounds=yes --threads=4 --project=<a
worktree> e4.jl` (Linux x86_64, Julia 1.12.7):

```julia
using Octopus
so = replace(Base.pkgorigins[Base.PkgId(Octopus)].cachepath, r"\.ji$" => ".so")
ehf(path) = match(r"\.eh_frame\s+PROGBITS\s+([0-9a-f]+)", read(`readelf -SW $path`, String))[1]
lo, hi = [parse.(UInt, split(split(l)[1], '-'); base = 16) for l in eachline("/proc/self/maps")
          if occursin(basename(so), l) && occursin("r-xp", l)][1]
AS = unsafe_load(cglobal((:_ULx86_64_local_addr_space, "libunwind"), Ptr{Cvoid}))
LOOKUP = cglobal((:_ULx86_64_get_proc_info_by_ip, "libunwind"))
PI = zeros(UInt8, 256)
lookup(ip) = (ccall(LOOKUP, Cint, (Ptr{Cvoid}, UInt, Ptr{UInt8}, Ptr{Cvoid}), AS, ip, PI, C_NULL),
              reinterpret(UInt, PI[1:8])[1], reinterpret(UInt, PI[9:16])[1])
ips = [lo + UInt(k) * ((hi - lo) ÷ 400) + 0x10 for k in 0:399]
before = lookup.(ips); loaded = ehf(so)
prog = "Base.compilecache(Base.identify_package(\"Octopus\"))"      # the unfixed probe's command
run(`$(Base.julia_cmd()) --startup-file=no --project=$(pkgdir(Octopus)) -e $prog`)
after = lookup.(ips)
println(".eh_frame $loaded -> $(ehf(so)): found before ", count(r -> r[1] == 0, before),
        ", after ", count(r -> r[1] == 0, after), ", identical ", count(before .== after))
```

If the rebuilt `.eh_frame` happens to sit where the loaded one did, nothing changes; run the
`compilecache` line again until it moves (E1: usually the first time). Adding the fixed probe's
`addenv(..., "JULIA_DEPOT_PATH" => join([mktempdir(); DEPOT_PATH], ':'))` to the command leaves
the results identical.

## 7. The gates (addendum, 2026-11-29)

**The fix commit's full gate.** `77c4fcd` (tree `56b58cc`, the working tree clean), at CI settings
(`Pkg.test(julia_args=["--threads=4"])`, the full lane) on this host, native arm, Julia 1.12.4,
CUDA active (the RTX 4500 Ada: "CUDA coverage status" 3 of 3, and the CUDA testsets ran, e.g.
"CUDA tracks a wrapped strong beam elementwise and matches CPU within its declared rounding class"
96 of 96), cores armed: 2026-11-28 23:25:12 to 2026-11-29 01:07:34 EST (102 min 22 s), exit 0.
531 testsets, 163,783 assertions passed, none failed or errored, 3 broken (the standing three:
"Misalignment maps" 2, "Machine description: every registered kind expands through @elements,
derived from the registry" 1), no lane skip, no core file under the checkout or `/tmp`, no kernel
line. Against the loss-convention batch's gate on `8ae87e0` (530 testsets, 163,779 assertions)
the differences are this batch's own: the class pin's testset, the run's last (2 of 2), and the
probe's two new pins (its testset 5 of 5, 28.2 s). Log `result/gates/segv/full_gate_77c4fcd.log`
(untracked).

**The core report, read on a real core before the push.** The committed
`.github/ci_core_report.sh`, run on the farm's two cores, gave a fault annotation holding frame
#0 alone: it took the faulting thread's frames from the first `#0` line of gdb's output, which is
the frame gdb prints when it loads a core, not the `bt 30` that follows (its first test, before
the commit, counted three annotations of plausible size without reading the frames). `5a13035`
fences that backtrace with markers, drops each frame's address, argument values and directories
(a package image keeps its package's name) so the top twenty frames fit, groups the thread list
by top frame, ends an annotation at its last whole line under 850 bytes, and strips colour codes
from a log captured on a terminal. On both cores it now gives three annotations (400, 931 or 954,
and 258 bytes) whose fault annotation runs from `dwarf_readu32` through `jl_unw_step`,
`rec_backtrace` and `ijl_throw` to the throwing frame (#16); on run 504's downloaded log it names
section 1's death site (the Edwards-Teng summary, then the signal-11 line) and warns that no core
was written. Its outputs on the cores are kept untracked in `result/ci504_segv/`.

**The batch's full gate.** `5a13035` (tree `42ee68e`, the working tree clean), at the same
settings, CUDA active (the same CUDA testsets ran, 96 of 96 and 278 of 278 among them): 2026-11-29
01:17:51 to 03:02:42 EST (104 min 51 s), exit 0. 531 testsets, 163,783 assertions passed, none
failed or errored, the same 3 broken, no lane skip, no core file, no kernel line; the probe 5 of 5
(28.9 s), the class pin 2 of 2. Log `result/gates/segv/full_gate_5a13035.log` (untracked). The
record commit on top of it changes this file and `docs/experiences.md` only; its gate is the fast
lane on its tree (the matrix's markdown row).

**Not run.** The AVX2 parity arm: the batch changes no numerics, and the CI run on the push (Julia
1.12.7 on its runner) covers the CPU testsets there. The CI workflow's new steps execute only on a
runner: "Arm core dumps" runs on every CI run and warns by annotation if it cannot set
`kernel.core_pattern` or the core limit; the report steps run only after a failed test step, so a
green CI run leaves them unexercised, and the cores above are their only test.

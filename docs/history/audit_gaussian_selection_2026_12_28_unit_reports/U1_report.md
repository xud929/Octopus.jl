# U1. Generated code and the continued fraction

I read the Faddeeva implementation in `src/math/SpecialMath.jl:1–761`,
the probes under `docs/history/faces_offset_horner_2026_12_13_evidence/H/probes`
and `horner.jl`, `regions.jl` and `delay_matched.jl` under
`docs/history/gaussian_2026_12_28_evidence`. I compared the previous campaign’s saved and
new disassemblies of the weak-strong kernel. I checked the two argument
formations in `src/track/strong_beam_track.jl:849–875`, the existing
near-axis exclusion in `src/elements/strong_beam.jl:2098–2108` and the
launch, upload and reduction sequence in
`src/track/strong_beam_track.jl:67–71,554–564,579–590,640–674`.
The test fixture puts the first collision at the interaction point.
Both arguments see the same fixed variance pair. Sorting is outside
the timing and the coordinates are returned to their original order
before hashing.

### LEAD U1-1 [moderate, confidence high] src/math/SpecialMath.jl:399

Claim: The two ways of entering the continued fraction are enough to
explain why the unrolled unified method gains time even on inputs that
never execute either Horner polynomial.

Mechanism: In the saved sm_89 machine code, the instructions corresponding
to `y > 7` and the remaining x-dependent clauses both jump to the
fraction target. The tree sets a nested reconvergence barrier after
the first jump and synchronizes on the side that skips the fraction.
The `q` and `tu` controls have the same pattern. In `uq` the barrier
precedes both jumps. Other lanes leave it, and both jumps land on
`BSYNC B8` just before the test for the large-argument shortcut.
This pattern repeats at the four inlined sites. In the first site,
the baseline jumps at SASS lines 2800 and 2813 target `.L_x_166`
without a barrier there. In `uq`, the jumps at 2795 and 2808 target
`.L_x_166` with that barrier. The fraction arithmetic at
`src/math/SpecialMath.jl:727–739` is unchanged. The distinction is
inside the class previously labeled homogeneous.

Repro: In a fresh process on the opening tree `0ca058ed` with a private depot,
one BLAS thread and an idle GPU, run
`taskset -c 27-30 julia --project=. -t4 rejoin.jl /tmp/sass`.
Use `python3 jumps.py /tmp/sass/*.sass` for the local labels or inspect
the SASS excerpts in the output. The probe installs H's variants in
the Julia process, captures each new compiled handle, and launches the
handles in rotated order. Its `eager` intervention changes only the
five short-circuit operators in the guard into Boolean operations,
leaving the baseline Horner loops and fraction intact.

At η=0.001, the three-class sort in `horner.jl` leaves four
mixed warps by that definition but 27,942 and 27,946 warps containing
both fraction entry routes for arguments one and two. Sorting by all
four classes reduces these counts to one and two. Restricting the
sample to two fraction calls per particle still leaves 31,249 such
warps for each argument out of 31,250 before the finer sort.

A manufactured input alternates (10, 8) and (14, 5.7) in units of
the first argument. Both arguments take nine fraction levels, with
no shortcuts, for both points. This keeps loop counts fixed as the
permutation varies. Alternating these particles puts both entry
routes into every warp. Grouping them eliminates the split. In the
`eager` arm, the fraction follows one conditional jump over it at
each of the four sites. This also tests the mechanism independently
of sorting. Registers per thread were 171, 166, 167, 185 and 171,
occupancy 1/6 throughout.

The table gives CUDA event times in ns per particle for one kick of
one million particles at η=0.001 on the RTX 4500 Ada. All five rounds
used two warmups and seven samples per arm. These are medians of
the five round medians. The script checks the six-coordinate digest
after undoing the permutation. All 300 rows agreed with their
respective controls.

| Input | tree | q | tu | uq | eager |
|---|---:|---:|---:|---:|---:|
| Two points, alternating | 4.252 | 4.252 | 4.253 | 2.928 | 2.927 |
| Two points, grouped | 2.904 | 2.902 | 2.903 | 2.904 | 2.927 |
| Two fraction calls, original order | 4.870 | 4.870 | 4.870 | 3.402 | 3.402 |
| Two fraction calls, finer sort | 3.207 | 3.206 | 3.206 | 3.206 | 3.244 |
| All points, original order | 6.531 | 6.458 | 6.571 | 5.224 | 5.085 |
| All points, three classes | 4.709 | 4.709 | 4.714 | 3.517 | 3.389 |
| All points, four classes | 3.209 | 3.210 | 3.214 | 3.336 | 3.241 |

For the synthetic alternating control, the tree and `uq` round
ranges were [4.251, 4.252] and [2.926, 2.928]. Grouping reduced
these to [2.903, 2.904] and [2.902, 2.905]. The same effect appears
among the 327,353 two-fraction particles at η=0.01, resampled to
one million. In original order the tree and `uq` took 5.336 and
3.674, grouped 3.490 and 3.489. On the full η=0.01 draw, `uq`
is slower after either sort. Its rational-only cost also matters
at this aspect ratio. These results identify the contribution of
fraction entry divergence. They do not measure the number of actual
warp replays or justify adopting a new guard on every workload.
No hardware counters, production code changes or tolerance changes
were part of this unit.

### LEAD U1-2 [unconfirmed, confidence low] src/track/strong_beam_track.jl:640

Claim: The historical delay remains unattributed. Making the host
wait directly changes the time it spends active and its clock rate
but fails to reproduce a three-millisecond shift.

Mechanism: The original loop in
`docs/history/faces_offset_horner_2026_12_13_evidence/H/probes/h_cost_gpu.jl`
times `track!` on a tuple. It launches once per turn and consumes a
reduction per turn. The default path includes device execution in
the host time spent inside the reduction. An extra synchronization
before the reduction, as used to isolate stages in `delay_matched.jl`,
changes where the waiting happens. CUDACore 6.3.1,
`lib/cudadrv/synchronization.jl:201–216`, can transfer a wait to a
worker, while `blocking=true` issues the stream synchronization
on the caller. Neither C6 counts nor frequency snapshots by themselves
establish the cause of a past delay.

Repro: From the same project root on this Linux machine, run
`taskset -c 27-30 julia --project=. -t4 replaybase.jl`. The probe
requires `cpuidle/state3` to name C6, and records the caller's CPU at
both ends. Run `python3 analyze.py rejoin.txt replay.txt` beside the
saved outputs. Each of eight rotated rounds used H's three warm-ups
and seven timed ten-turn calls. The state is restored between modes.
The 32 checks of the 100-turn final six-coordinate digest and
luminosity agreed. No warm sample recorded JIT or GC time.
Monitoring every four seconds saw the two probe processes at
different times, with no other compute process in the samples.

| Arm | Median wall ms | Median caller CPU ms | Round medians of wall minus kick events, ms |
|---|---:|---:|---:|
| Public `track!` | 44.415 | 6.884 | No events |
| Native replay | 44.404 | 6.928 | 0.893–0.977 |
| Extra default synchronization | 44.893 | 6.892 | 1.375–1.511 |
| Extra blocking synchronization | 43.936 | 43.791 | 0.588–0.658 |

The blocking arm saw zero C6 transitions on the initial caller CPU
and median starting frequency 2.6 GHz. The native arm saw medians
of 13 transitions and 0.8 GHz. The residual includes setup, upload,
other launches, waits and the reduction. The public-call range was
44.273–45.789 ms. The largest native residual was 1.418 ms. A
reproduction of the original slow state would be needed for causal
attribution. These short comparisons do not test H's full ten-minute
sequence of recompilations. No gate, other backend or solver work
was undertaken by this unit.

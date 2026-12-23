# U2 report: turn-noise sources, counter cells, overlap check, spectral synthesis (2026-12-22)

Tree: `57fedefe`. Unit U2 of the independent audit of turn values. No lead gives wrong numbers in ordinary use: the
sources, their cells, the synthesis, the cache and the tracked values all agreed with independent references. The four
leads are Minor: one edge case of the hertz band, two gaps in the sharing check, one promise of the design note.

## Region and provenance

- Read in full: `src/knobs/turn_noise.jl`, `src/knobs/turn_generators.jl`, `src/knobs/turn_values.jl`,
  `src/math/counter_rng.jl`, `src/tasks/turn_record.jl`; `src/tasks/turn_buffer.jl` lines 1 to 420.
- Read in part: `turn_plan.jl` 1 to 330, `Tasks.jl` (`_runtime_entries`, `_execute_tracking_window!`),
  `strongstrong/interface.jl` (`_start_turn_plans!` caller, `_rebind_collision_lines!`), and the draw sites of
  `Beam.jl`, `radiation.jl`, `BPMObserver.jl`, `particle_tunes.jl`.
- Documents: `turn_values.md` sections 0, 2 to 5, 8, 11; `spectral_turn_table.md` "Current convention";
  `public_api.md` turn-value sections; `crab_cavity_noise_response.md` 5.1 to 5.3.
- The stage histories were opened only after the leads existed.
- Executed probes, all in `result/tva/probes/U2/`:

| Probe | What it does |
|---|---|
| `p1_export.jl`, `crng.py`, `p1_check.py` | exports source values; rebuilds them from a Philox, SplitMix and synthesis written in Python |
| `p2_hz_edges.py` | counts edge bins lost by the hertz conversion |
| `p3_overlap.jl`, `p7_wrappers.jl` | what the sharing check reports, case by case, through `execute!` |
| `p4_cache_tracked.jl`, `p9_ss.jl` | spectral cache keys; tracked runs against a static element rebuilt each turn |
| `p5_misc.jl`, `p5_check.py`, `p6_misc.jl`, `p8_named.jl` | lag sign, degenerate matrices, table end, generators, refusals, seeds, allocation |

Six suite testsets of the region were also run extracted; all passed.

## Leads

### LEAD U2-1 [Minor, confidence high] src/knobs/turn_noise.jl:254 (MEASURED)
Claim: A band given in hertz loses a bin that lies exactly on an edge, although the band is documented as closed.
Mechanism: The edges are divided by `f_rev` and rounded (line 254), then compared with the separately rounded `k/N`
(line 354). The frequency the same code hands to `S` for that bin is `k*f_rev/N`, which is the edge the user gave. The
receipt records the band and not the resolved bins, so the loss is not visible.
Repro: `p5_misc.jl` part (a). With `f_rev = 78196.75`, `turns = 1000` and band `(9*f_rev/1000, 115*f_rev/1000)` the bins
are 10:114. The correct set, which the same band in tunes gives, is 9:115. `p2_hz_edges.py`: at N = 1000, 21.8% of the
aligned lower edges and 11.8% of the upper ones are lost; none at N = 1024 or 65536. A band whose only bin is that edge
bin is refused with "no bin lies in the band".

### LEAD U2-2 [Minor, confidence high] src/tasks/turn_record.jl:164 (MEASURED)
Claim: The sharing check compares cells inside one `execute!` window, so a divided run is silent on an overlap that the
undivided run reports.
Mechanism: `times` intersects the turns read in the current window. A delayed source or a slow pink octave reads cells
that another source drew in an earlier window. Stage 3 fixed this for generators (its leads U1-2 and U2-6, through
`since`); the sources without state were left as they were, and no ledger row says so.
Repro: `p3_overlap.jl` cases D1 and D2. `WhiteNoise(1; rng_id=i)` beside `delay(WhiteNoise(1; rng_id=i), 600)` over 1500
turns warns once in one window and never in three windows of 500. One warning is correct in both: the shifted series are
equal bit for bit on 900 of 900 turns (`p5_out.txt`). Cases C1 and C2: white lane 129 beside pink lane 1 warns over turns
1000:3999, and is silent as 1000:1999 then 2000:3999. The correlation of the shared cells there is 0.69 (two octaves),
against 0 +- 0.03 for independent draws.

### LEAD U2-3 [Minor, confidence medium] src/tasks/turn_record.jl:279 (MEASURED)
Claim: Two offline spectral tables on the same cells but with different `sigma` are fully correlated and give no
warning; nor does a live `SpectralNoise` beside such a table.
Mechanism: An offline table takes part only through the SHA-256 of its values, so a scaled copy is a different digest. The
offline `lane` defaults to 0, so two tables made with one `seed` and one `rng_id` share every phase. `public_api.md` says
"Coincident counter cells cause a warning". The docstring says "Offline tables claim no stream", which may make this
intended; hence the medium confidence.
Repro: `p6_misc.jl`, "offline scaled twin": `spectral_turn_table(:pink, 1e-5, (0.01, 0.4); turns=256, seed=42, rng_id=i)`
and the same with `1e-4` on two kickers give 0 warnings at correlation 1.0; one warning is expected. The same pair at equal
`sigma` gives one. `p3_overlap.jl` G4: the live source beside its offline copy at twice the `sigma`, 0 warnings. G6: an
offline table on lane 3 beside radiation on the same id, 0 warnings.

### LEAD U2-4 [Minor, confidence high] docs/design/turn_values.md:780 (MEASURED)
Claim: D13 promises `v.x` for named outputs, and no constructor or accessor provides named outputs.
Mechanism: `TurnSource` defines `getindex` only. A function returning a named tuple counts as one output, and a named
nominal is refused.
Repro: `p8_named.jl`. `TurnValue(n -> (x=1.0n, y=2.0n); name="f", nominal=(x=0.0, y=0.0))` throws "needs finite real
values"; with a plain tuple nominal, evaluation throws "returned 1 outputs ... expected 2"; `v.x` on a `CorrelatedNoise`
is a `FieldError`. The note expects a named output to be readable.

## Clean, with the evidence

1. **White, pink and correlated values.** Rebuilt in Python for both RNG methods at turns 0 to 299, near 2^20 and near
   2^33, with the largest lane and ids and seeds near 2^64: agreement better than 1e-12 of `sigma`. No key field wraps or
   truncates there. Bitwise equal to the pre-change formula of section 2 on 180 of 180 comparisons.
2. **Pink spectrum.** 64 streams, 10 octaves, 8192 turns: variance 0.993 against 1; octave-band power over the theory
   note's formula is 1.00 within 2 standard errors in every band. The plateau below 2^-10 is (2^K - 1)/K, as expected.
3. **Spectral synthesis.** 138 comparisons in all with the Python synthesis (N = 2, 3, 4, 5, 64, 65, 1000, 1001; flat, pink
   and a custom shape; tunes and hertz; zero and positive lower edge; both amplitude laws), worst 6.3e-13. This includes the
   absolute one-sided periodogram and the rms. An injected relative error of 1e-9 turns the comparison red.
4. **Joint spectra.** `S12 = exp(+2 pi i f d)` with d = 7 gives `x2(n) = x1(n - 7)`, correlation 1.00: channel 1 leads,
   which is what `X[i]*conj(X[j])` implies. The documents do not say in words which channel leads. A common channel is
   proportional to 2e-13; a zero-rms channel is exactly zero; 0 of 300 random rank-deficient matrices were refused; a
   diagonal joint source equals the scalar sources bit for bit. With `:fixed`, correlated channels scatter about the target
   rms (3% for a coherent pair on 103 bins), as documented.
5. **`CorrelatedNoise`.** Lower Cholesky orientation confirmed; the 1x1 case equals white noise; non-positive-definite,
   singular, asymmetric, complex, non-square and duplicate-lane inputs are refused by name.
6. **Sharing check inside a window.** Correct on white, pink, correlated and generator pairs, on spectral pairs with common
   and disjoint bands, on BPM occurrence 0, and on radiation behind ten placements and nestings, in a 202-element line and
   on the other beam. Silent where no cell is shared. It is conservative for `CorrelatedNoise`: lane 2 is reported even when
   only `v[1]`, which does not depend on it, is used.
7. **Other consumers.** Live sources use particle 0 and components above 1024; beam generation uses turn 0 with particles
   from 1; particle tunes use the high-bit components. These sets are disjoint (READ).
8. **Cache keys.** 23 variants, each differing from its base in one input (the custom zero-edge pair in two): none stale.
9. **Seeds.** White noise follows each `execute!`; a spectral table keeps its compile seed and warns; the recorded seeds are
   the ones used, also after a knob move in a strong-strong task.
10. **`turn_value` against tracking.** 160 single-beam cases (ten sources, both precisions, start 0 and 1000, both methods,
    buffers 0 and 5) and 16 strong-strong cases: bitwise equal. One wrong turn was detected.
11. **Generators.** Recorded walk and Ornstein-Uhlenbeck series over three windows match the Python recurrence to 1.1e-15.
12. **End of table and allocation.** A run one turn past the table is refused with the beam untouched. A warm row fill
    allocates nothing, up to 100 correlated channels.

## Unchecked

- CUDA and MPI runs: every source is evaluated on the host; not run here.
- The TOML codec and artifact storage of these sources, and `measure_execution`: other units' regions.
- The sharing check under several ranks: read only.
- Memory of the joint factors (`n^2 * bins * 16` bytes): read, not measured.
- Spectral tables longer than 65536 turns.

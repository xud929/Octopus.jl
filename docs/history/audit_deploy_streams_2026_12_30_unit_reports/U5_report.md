## U5 — Histogram trial independence

dc097fee1c5c439abf3256de5ea3f1f2

Unix start 1798676808, end 1798676905. Clean SHA `d2682059901ad2c83e197cbd5c29b2769a9e541b`.

Read `src/contracts/Contracts.jl:1082–1195` line by line. Targeted references included `docs/design/particle_tunes.md:187–251,338–345,411–419`, `src/math/counter_rng.jl:173–405,626–730,789–798,861–883` and `test/particle_tunes_probe.jl:81–110,293–317`. Executed read-only Python models.

### LEAD U5-1 [Moderate, confidence high] src/contracts/Contracts.jl:1180
Claim: The effectiveness check can miss partial draw reuse despite distinct IDs and valid receipts.
Mechanism: The maximum coordinate difference across four particles needs just one changed particle. An independent Python Philox model passed all three known-answer vectors. With seed and epoch zero and streams 1000000 and 1000001, the modeled maximum was 0.0005322556325862018. Reusing the first particle left it unchanged. Reusing the first three still cleared `1e-8`.
Repro: With three zero differences, run `python3 -B -c 'from cmath import exp,pi; d=(-.004+.001j)*(exp(-2j*pi*.1740403670380592)-exp(-2j*pi*.19384628752616)); print(max(abs(d.real),abs(d.imag)))'` to obtain 0.0005053683350353718.

### LEAD U5-2 [Minor, confidence med] src/contracts/Contracts.jl:1158
Claim: An extreme valid counter can exhaust the fixture’s search band on trial two, outside the primary hypothesis.
Mechanism: Starting one million below UInt64 maximum leaves just one candidate. Its explicit claim persists, so `_unheld_rng_id` then throws.
Repro: `python3 -B -c 'm=2**64-1; c=m-10**6; print(c,m-(c+10**6)+1)'` prints `18446744073708551615 1`.

**Clean checks and recommendation.** Ordinary serial explicit claims persist without advancing the counter. The seven deterministic masks compare all six coordinates. For histogram trials, retain each task, capture the actual draw sequence and bound table, and replay four particles × two draws using components `0x8100000000000000 | d` for `d=0,1`. Verify the 1:3 bin masses, within-bin interpolation and independent rotations. Inject partial reuse with intact receipts. Separate starting counters by at least two in fresh registries.

Julia, CUDA, runtime mutation tests and artifact review were excluded by assignment. The model measures sensitivity only.

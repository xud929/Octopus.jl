# RNG keys, claims and test isolation

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

The fixed stream offset in L1843 was superseded by the [registry query](#a-fresh-id-above-the-counter-is-a-hand-copy-of-the-counters-semantics) in L1887.

<!-- L1739 -->
## A shared stream id separates nothing when two consumers key the same cell

The counter RNG key is `(seed, turn, rng_id, particle slot, component)`. The
rule's first draft keyed particle slot 0 and component 1 or 2, exactly the
cell the BPM's occurrence-0 reading noise draws, so a cavity and the BPM
measuring it would have drawn identical normals under one `rng_id`: the
U14-2 shape again, two consumers on one stream. The repair is a band per
consumer class, written down in one place (the key-layout comment above
`_RULE_COMPONENT_BASE` in `src/elements/turn_modulated.jl`), and claimed ids
(`rng_id = 0` assigns a fresh stream, an explicit id is claimed). The tell:
any new consumer that reuses "slot 0" or "component 1" without reading the
layout.

<!-- L1752 -->
## A documented layout assumption is not an enforced one

The pink rule's component band assumed `2N <= 64` slots per element, and
the assumption lived in a comment and a docstring ("assumed, not enforced:
a crab cavity has few harmonics"). The audit compiled a crab cavity with
N = 33 and a pink rule: it compiled silently, and on a shared `rng_id` a
pink generator's component coincided with a white rule's, 64 of 64 draws
identical (corr +0.2873), where N = 32 gave 0 of 64 (corr +0.0043). The
configuration is outside practice; the silence is the defect. Every bound
a key layout assumes gets a check at the constructor and a test on both
sides of it (N = 33 refused, N = 32 accepted).

<!-- L1825 -->
## A new consumer of a keyed RNG must carry every dimension the existing promise spans

The spectral producer (2026-10-16, `docs/history/spectral_turn_table_2026_10_16.md`,
review F1) keyed its synthesis on the seed, the stream id and the bin, and
left out the slot, while the live rules key on the slot too and their
docstring promises that one `rng_id` on every entry of a cavity gives
independent draws per entry. Two `SpectralNoise` rules sharing one explicit
id on two slots of one cavity therefore resolved to identical tables, fully
correlated noise on two harmonics, and nothing warned: the shared-id warning
counts ids per element, and the equal-digest warning sees no digest before
resolution. The implementer's tests covered two cavities sharing an id and
missed the two-slots-of-one-cavity case the promise was actually about. The
fix put the slot into the key's turn field and added the regression, which
failed red on the old tree (equal digests, correlation 1.0). The rule: when
a new consumer joins an existing keyed stream, list every dimension the
existing consumers' guarantees span and show each one in the new key, with
a test per dimension that the two draws differ.

<!-- L1843 -->
## A process-wide registry makes a strict silence pin order-dependent

The counter-RNG registry remembers every stream id this process issued or
recorded and warns once when a class first claims an id an auto-assigned
consumer or another class already holds (fix group C of the 2026-10-16
crab-noise neighbour audit, leads S1-1/S1-2/S1-5/S1-6/S1-7, todo rows 34
and 38). The suite is one long process whose testsets reuse small literal
ids across classes, so by the time a strict `@test_logs f()` pin builds
`WhiteNoise(rng_id = 26)`, id 26 has been auto-assigned to something: the
pin failed in the full lane and passed in a short runner process. The first
repair, `next_rng_id!() + 20`, failed the other way round: in a short
process the fresh id was 26, which the very next testset's literal met. An
id that is "fresh" for a strict silence pin must sit above the counter AND
above every literal of the suite (`next_rng_id!() + 1_000_000`), and a
testset that pins the registry's own warnings clears the memory first
(`reset_rng_id_counter!(next_rng_id!())`) so its pins describe its own
claims. The same memory is why the package clears it in `__init__`: the
`@element_spec` examples claim streams while the package precompiles, and
without the clear every `Beam(...; rng_id = 1)` would warn against an
example nobody built.

<!-- L1887 -->
## A "fresh id above the counter" is a hand-copy of the counter's semantics

The suite's convention for an explicit stream id a strict silence pin may
claim -- `next_rng_id!() + 1_000_000`, "above the counter and above every
literal" -- was written when an explicit claim raised the counter past its
id, so two testsets drawing from that band could never meet: the first claim
moved the counter a million past the second's start. Fix group F of the
2026-10-16 crab-noise neighbour audit changed the registry so that the
automatic sequence steps over explicit ids instead of jumping past them (an
explicit `typemax(UInt64)` had exhausted the counter), and the convention
broke at once: the neighbour-audit testset claimed `base`, `base + 1` as
radiation streams, the effectiveness testset's "fresh" id landed on
`base + 1` two testsets later, and the registry warned, by design, about a
turn rule sharing a radiation stream. Five sites carried the convention, and
three more pins read consecutive automatic ids off the counter (`next ==
claimed + 1`), which the skip also breaks once a small literal sits ahead of
the sequence. The repair is one derived query, `_unheld_rng_id(start)`, which
asks the registry rather than assuming what the counter does, and pins that
read the registry (`_rng_id_held`) instead of inferring a claim from
arithmetic. The rule: a test convention that encodes how an internal counter
moves is a hand-copy of that mechanism; derive the property from the
component that owns it, and when a mechanism changes grep the suite for the
arithmetic that assumed the old one.

<!-- L2734 -->
## A claim at a choke point must know the holder's own id

The compile-path batch of the machine description (2026-11-26, record
[`history/machine_description_compile_path1_2026_11_26.md`](../history/machine_description_compile_path1_2026_11_26.md),
unit U5) moved the stream-id claim to the flexible form `ElementSpec{kind}(params)`,
the one door every construction route passes, so a snapshot's explicit
`rng_id` is held after the reload and a reload onto another class's id warns.
The first version called `claim_rng_id!` there as the friendly constructor
does, and the registry's policy -- an explicit claim of an auto-assigned id
warns by name -- would have fired on every rebuild of every `LumpedRadSpec`
built with `rng_id = 0`: the constructor resolves the fresh stream, stores it,
and the knob resolve at compile, the numeric retyping and a derived lattice's
copy all hand the stored id back to the form, which now saw "an explicit claim
of an auto-assigned id" about the spec's own stream, loud and wrong on the
most common construction there is. The lesson: a check moved from a route to
the choke point behind every route sees the states the routes themselves
produced, so it must first answer "does the claimant already hold this?"
(`_rng_id_held_by`, explicit or auto-assigned, the forgotten window read as
the class's own) before applying a policy written for first claims. Found by
reading the friendly constructor before the testset ran, not by the gate,
which is the cheap place.

<!-- L3515 -->
## `@testset` starts its body from the task's seed, not from the RNG's state

The parallel gate's stage 2 (2026-12-05, record
[`history/parallel_gate_stage2_2026_12_05.md`](../history/parallel_gate_stage2_2026_12_05.md))
brackets every testset unit with a save and a restore of the process-wide RNG state (audit lead
U33-5). Its first version saved `copy(Random.default_rng())` alone, and its own red case showed
it was not enough: `@testset` copies the task's seed (`Random.get_tls_seed()`) into the default
RNG at entry and restores both at exit (Test.jl, Julia 1.12.4; measured: three testsets around a
`rand(10)` drew the same first number). So draws between testsets change nothing, and a
`Random.seed!` outside any testset reseeds every testset after it. **How to apply:** a guard
around test code that must leave the RNG as it found it saves and restores what `@testset` does,
the default RNG and the task's seed (with Octopus's global seed and method); and a red case for
such a guard draws or reseeds OUTSIDE a testset, since inside one the testset itself hides the
leak.

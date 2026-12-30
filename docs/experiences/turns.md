# Turn values, references and live inputs

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L2785 -->
## A step and its recompile fall on different sides of a window boundary

The reference ramp (batch C of the machine-description follow-ups,
2026-11-27, record `history/machine_description_reference_ramp_2026_11_27.md`)
steps the reference at the END of a turn and recompiles the line at the START
of the next. A window of 100 turns whose program steps at every boundary has
100 steps and 99 recompiles: the last step's recompile belongs to the next
window (or to nobody). The first pin expected both counts equal and read
`100 == 99`. **Why:** two events a sentence calls "the step" sit on
different sides of the window boundary, and a receipt that reports only one
of them cannot be checked against the other. **How to apply:** when an
action at the end of a turn has a consequence at the start of the next,
record both counts in the receipts (`steps` and `recompiles` here) and pin
them separately; and state in the docstring which side of the boundary each
belongs to.

<!-- L2815 -->
## A knob-independent line does not recompile when the knob moves

The compile cache (`_runtime_entries`) ignores the knob epoch for a line
with no knob-dependent element (`_has_knob_parameters`), so the ramp's
per-turn epoch check recompiles nothing on a line of numeric matrices and
recompiles once per step on a line whose cavity is built on the reference.
A pin that expected nine recompiles on the numeric line read zero. **Why:**
the recompile is a property of the line's dependence, not of the knob's
motion. **How to apply:** measure a recompile count on a line that depends
on the knob, and pin the zero on the one that does not, as the suite's
testsets now do; a cost claim about the recompile names the line it was
measured on (4.7 ms per step on 162 entries, 55 us on four).

<!-- L3256 -->
## A per-turn hook is priced per turn, and a route with nothing to do takes the plain path

The reference ramp's prepared route (API migration stage 6, 2026-12-02;
`docs/theory/reference_ramp.md`, status block) replaced a per-step recompile
of the whole line (63 us per step on the 4-entry F16 ring, 4.25 ms on the
162-entry FODO line, `validation/reference_ramp.jl`) by a per-turn rebuild of
the cavity's nominal from the program's record. The first measurement showed
the step overhead gone and the FLAT per-turn cost of the 4-entry ring
doubled, 2.5 to 5.2 us per turn: the record was built through
`_reference_derive`, whose operator table is a dynamic call per operation,
and it was built on every turn of every ramped line, the knob-independent
`boundary` line included. Writing the same formulas on numbers (the suite
pins the record against the outer constructor under the four energy keys,
field for field) and entering the fold only where a cavity was actually
rewrapped brought the ring to 1.7 us per turn stepping and flat alike. Two
rules came out of it: a hook that runs every turn is priced per turn, not per
step, so its inputs are built with the cheapest exact arithmetic and pinned
bitwise against the general one; and a route is entered only where it has
work -- a prepared route with zero prepared elements is the plain hook.

The same stage measured a prologue the recompile route pays: the window's
compile runs before the ramp's run check, and the check sets the companion
knobs to their first-turn values, so a companion knob that was elsewhere
costs that route one more recompile at turn 0 (`steps = 6, recompiles = 7`
against `6, 6` when the knob starts on the program; the prepared route reads
its epoch after the check and counts 0). Kept as it was and pinned
(`test/suite/reference_preparation.jl`, "a ramp whose only reference
consumers are prepared cavities ..."): what a compile reads should be set
before the compile, and a count that includes a prologue should say so.

<!-- L3980 -->
## A check at compile needs the compile cache to key on what it checks

Unit CV placed the beam-versus-cavity reference check where the line is compiled, the beam's reference in scope
on every route; the compiled line is cached across `execute!` calls and was keyed on the reference only for the
physical-input form, so a second beam of another energy would have reused the line unchecked. **How to apply:**
when a compile-time refusal reads scoped state, add that state to the cache key of every line the check
concerns, and pin the cached second call.

<!-- L4742 -->
## Small lessons of the turn-value note's session

- **A probe's closure over a non-const global measures boxing.** The note's cost probe first timed closures reading
  untyped globals: 64 to 112 B per call and up to 8 times the time (the RF cavity's typed rebuild 46.3 ns against 5.5)
  where the typed calls allocate nothing. Time inside a function, or over `const` bindings, before quoting a cost or an
  allocation.
- **A `.jl` file under `docs/` changes the session's gate class.** A design session whose evidence holds a script is no
  longer "markdown only" (`AGENTS.md`'s matrix: the full gate); this session kept its probe's source and output inside
  a markdown evidence file, so the tree it pushed stayed markdown-only and the owner's approval of a fast-lane push
  held.
- **A constructor that accepts a spelling may not keep it.** The note's draft put the ramp's program on the beam because
  `Beam(...; reference = ReferenceParticle(; E0 = @knob_expr(...)))` is accepted; the beam resolves the knob at
  construction and stores a number (`_numeric_reference`), so the program would have been lost (the review's
  Critical lead, RV5-1). A design that moves where a value lives reads what the object stores, not what its
  constructor takes.
- **A design's example code runs against the language's refusals.** The draft's `phi0 + WhiteNoise(...)` would have hit
  the deliberate refusal of eager arithmetic on knob expressions (audit U14-7, pinned): an example in a design note is
  checked against the refusals of the layer it extends, or marked as proposed syntax with the question it raises.
- **CI's per-file minutes move 20 to 40% between runs of the same code.** Runs 532 and 533 (2026-12-13) tracked the
  same `.jl` tree (the second commit was markdown only): `mpi.jl` 63.2 and 43.3 min, `elements_tracking.jl` 26.0 and
  18.4, `rounding_float64.jl` 20.6 and 25.3. A per-file change inside that spread says nothing about a commit; compare
  local timings on a pinned node, or several CI runs.
- **A per-kind list of what may vary is a hand-copied list.** The note's first draft declared turn-variable parameters
  kind by kind; the owner's "every field" showed the set was already in the metadata (`ParamMeta.type`), and the
  revision derives it with a tripwire, as the invariant on hand-copied knowledge asks.
- **A host cost you did not suspect can sit beside the one you measure.** Asked to measure the per-turn rebuild of
  turn-modulated elements, the end-to-end probe found a Float32 CUDA turn 4.7% slower with 50 of them, of which the
  rebuild was 15.6 us of 224; the rest was the launch converting the line into kernel arguments on the host, 104 us
  for the plain line and twice that with wrappers (probe A). Time the whole turn modulated against plain first, then
  attribute the difference part by part, before optimising the part you were asked about.

<!-- L4773 -->
## A knob declaration returns a live reference (2026-12-20)

The first arithmetic example in the [turn-value review](../history/turn_value_decisions_2026_12_20.md)
assumed a declaration bound a Julia variable. The macro returns a `KnobRef`
(`src/knobs/Knobs.jl`, `@knob`). Capture that result with
`V0 = @knob rf.voltage = 1.0e6`. A namespace read such as `rf.voltage`
gets a number for a static knob, so using that number in a deferred
expression would freeze the voltage. Test the distinction by moving the
knob after building the expression. Arithmetic on live references is
planned for stage 1a.

<!-- L4881 -->
## A turn's local reference belongs to one placement

The [stage 1a review](../history/audit_turn_values_stage1a_2026_12_20.md)
placed the same physical ring cavity on both sides of an accelerating
cavity. Looking up the spec by identity gave its first occurrence the
second one's energy. A downstream-only test missed the error. Bind local
references in chain order, and compare the repeated placement against
fresh numeric construction. A bare representation lacks a beam reference
but still has adjacent cavity declarations to compare on each turn.

<!-- L4907 -->
## File comparison must work before knob installation

The [stage 1a gate](../history/audit_turn_values_gate_followup_2026_12_20.md)
caught a snapshot change in a read-only tool. Normalizing aliases in
`machine_diff` decodes a value, folds the name and writes the value
again. Live lookup on that last step rejected two matching files with a
knob the Julia session had never installed. Test both directions with a
fresh name, including a structured expression and an invalid operator.
Verify that neither the registry nor its epoch changed.

<!-- L4917 -->
## A turn can change a magnet's runtime type without changing tuple length

In [turn values stage 1b](../history/turn_values_stage1b_2026_12_21.md) a
quadrupole with zero field lost its multipole tuple at compile. Other
inputs switched on a curved potential, a face or a different body design.
Derive the possible layouts from fixed settings and live slots, then test
the transitions with zero, nonzero and cancelling fields. Compare each
selected map against independent numeric construction. A kernel with
several layouts may round differently from a specialized kernel even
when the host fields match. Record that comparison separately and keep
the timed arms on the same layout.

<!-- L4929 -->
## A reference check belongs to an adjacent pair

The [stage 1b review](../history/audit_turn_values_stage1b_2026_12_21.md)
found that two declarations could each agree with the beam and still
disagree with each other. Comparing directly with the beam also rejected
a valid downstream declaration when the preceding link had lower precision.
Keep the beam at the entrance, compare each following link with the
previous exit using both input precisions, and check the same cases under
a program. An empty single-pass window has no exit kick. Check the
recorded row and the current beam after cleanup on both task types.

<!-- L4940 -->
## The realiser and the recorder must agree on which input survived

In [turn values stage 2](../history/audit_turn_values_stage2_2026_12_21.md)
one table supplied both a Gaussian beam size and its bunch length. A
placement override replaced the length. The table was still a live input
to the size, so checking the expression's identity alone let the recorder
describe the old length as live. Read the effective spec first. Consult
the original constructor only for inputs consumed by a derivation that
the effective spec no longer contains. Test a shared input with one use
overridden and retain the other use in the same test.

<!-- L4951 -->
## A turn plan is part of a numerical comparison point

The [stage 2 rounding check](../history/turn_values_stage2_2026_12_21.md)
found that a compiled nominal cavity lost the stream id from its printed
key when source ownership moved to the plan. Three pairs of different
calculations then compared equal, including a lane change and an
amplitude multiplier. Key the measured point on both the nominal line
and the plan's input registers, source definitions and operations.
Exclude working storage that changes each turn. Compare two independent
builds as well as a changed input on an unchanged nominal line.

<!-- L4962 -->
## Compare the calibrated line with the bound task

The [stage 2 gate](../history/turn_values_stage2_gate_2026_12_21.md)
caught two CUDA comparisons that lost their classification even though
independent builds of the line agreed. The measurement reads a task
after the beam has been checked. The calibration starts with bare
specs. A declared RF cavity can have the same physical inputs in both
forms and still have different local reference storage. Check the same
line before and after binding. Also check the opposite case with a
physical voltage that starts at zero. Two species with equal gamma can
have identical nominal strengths and respond differently on the first
nonzero turn.

<!-- L4975 -->
## Prepared turns, recorded turns and a committed position can differ

The [stage 3 review](../history/audit_turn_values_stage3_2026_12_21.md)
tested a generator that runs out during the first fill of a continued
window. Three additional turns had valid values. They belong in the
artifact after tracking, even though the task retains its earlier
position when the window fails. Keep a working copy of iterator state
and history. Validate the current turn before moving the beam, append
after tracking and commit the generator at the same point as the task
cursor. Retry with a copy of the entrance coordinates. An iterator with
mutable returned state exposes shallow copies that a scalar test misses.

<!-- L4987 -->
## The size of a replacement expression is not the size of its buffer

In the [same review](../history/audit_turn_values_stage3_2026_12_21.md)
a hook replaced `x` with `2*x` after the first turn. Source metadata
and field labels stayed the same. The new tape needed four registers
where the old one had two. Reporting its width against the earlier
chunk gave 96 bytes for a 48-byte allocation. Keep the admitted storage
layout with its data. A replacement plan reads the original source
columns, then evaluates the changed expression against the new settings.
Test an edit inside the first chunk and a later refill separately.

<!-- L4998 -->
## A design roll has two consumers

The [stage 4 placement review](../history/audit_turn_values_stage4_2026_12_21.md)
put a vertical bend inside a displaced girder. Tracking uses the roll
converted to the element type. The girder uses the stored roll in a
Float64 floor plan. A typed constructor has already rounded its number.
A direct assignment can retain the original Float64 value. Inferring
both from the element type gave an exit translation of −2.10×10⁻¹¹ m
where fresh numeric assignment gave +2.94×10⁻²⁰ m. Preserve the input
conversion through overrides and snapshots. Compare both faces and
the body after rebuilding with numbers through the same entry point.

<!-- L5030 -->
## An energy match near rest can hide a momentum mismatch

The [stage 5 control](../history/audit_turn_values_stage5_2026_12_22.md) decelerated and
reaccelerated a Float32 beam. Matching the adjacent Lorentz factors
left a product of momentum ratios of 0.96543646 instead of one.
Computing the exit beta from a rounded gamma had lost most of the
precision of gamma minus one. Share the physical station reference,
round each ratio once and verify closure in momentum as well as energy.
A corrector between the gains reveals a misplaced scaling even when
the total reference gain is exact.

<!-- L5050 -->
## A filled row can end before its last physical input

In [stage 6](../history/audit_turn_values_stage6_2026_12_22.md) turn 8
read entrance 9 to rescale momenta. A nine-row buffer ended at turn 8.
Check the next entrance with the turn that uses it. At a station,
changing the sign of the static phase preserved the design gain but
changed the kick for a delayed particle. Near rest two equal rounded
energies even hid different reference momenta. Check the local
momenta and the actual maps alongside the input rows. Keep the
comparison in the validation vote so a failed turn moves no shard.

<!-- L5070 -->
## A report can replace the state it describes

During the [stage 7 review](../history/audit_turn_values_stage7_2026_12_22.md)
a final-turn hook changed a program and requested a configuration
report. The report populated the compile cache with the new plan.
The tracked coordinates and turn receipt ended at 2.7 GeV, but the
executor read the replacement cache and committed 3.7 GeV. A report
inside a window now compiles privately. Retune a static knob in a
second check. A programmed line reads the change on the next turn,
while its fixed companion waits for the next window.

<!-- L5081 -->
## A collision replay needs the same station arithmetic

The [two-rank control](../history/turn_values_stage7_2026_12_22.md)
first compared a ring station with a transfer-line cavity. Zero arc
eliminated velocity slip, but the Float32 particles still disagreed.
The two maps form their ratios from different intermediate references.
Run each station separately using the same reference convention.
Then rebuild the collision on numeric beams, with explicit scales
calculated from the prescribed local energies. This tests the placement
and the actual kick independently of the receipt.

<!-- L5102 -->
## Validate cross-power in each channel's units

The [stage 8 review](../history/audit_turn_values_stage8_2026_12_22.md)
tried a spectral matrix with unit power in one channel, zero in the
other and a cross term of 1e−8. A tolerance relative to the largest
eigenvalue let the matrix through. Clipping its small negative
eigenvalue introduced power near 1e−16. Scaling the second channel
to its requested rms then produced full-strength motion. Check zero
rows explicitly and scale both axes to unit power before testing
positive semidefiniteness. Include a perfectly correlated band and
a complex phase in the positive controls.

<!-- L5114 -->
## A replacement can acquire state before its companion is admitted

In the [paired retry](../history/audit_turn_values_stage8_2026_12_22.md)
beam 1 acquired its old turn buffer before beam 2 rejected a program
change. The cleanup list still held both original plans. Retrying
from turn zero encountered a buffer starting at turn one. Register
each replacement for cleanup as soon as it can take state. When
restoring an earlier line after failed ownership checks, restore its
table cache too. Count synthesis calls to distinguish a cache hit
from a deterministic rebuild.

<!-- L5125 -->
## A table key must include every input to normalization

In the [closing review](../history/audit_turn_values_stage8_2026_12_22.md#further-check-after-independent-review)
two matrices had adjacent Float64 diagonal powers starting at 1.04.
Their square roots rounded to the same number. Hashing the factors
therefore gave one cache key, even though the normalization sums
used the original diagonals and gave two different tables. Compare
a cached result to a separate build of each input. A test using
only an unchanged key cannot reveal a missing dependency.

<!-- L5135 -->
## A particle at the fixed point cannot tell stable from unstable

The [turn-value audit](../history/audit_turn_values_2026_12_22.md) found a
documented cavity phase that gave the right energy gain and defocused the
bunch. Every earlier check launched the design particle, which stays at
zero for both phases. Launch a second particle off the fixed point, for
many periods, and run the other phase as a control.

<!-- L5220 -->
## A precise ratio can still lose the entire damping step (2026-12-25)

At a relative momentum step of 7e−8, three initial momenta multiplied by
the same Float32 scale gave 0.88 to 1.66 times the expected damping.
The [slow-ramp study](../history/audit_float32_ramps_2026_12_25.md) tracks
the product's rounding error per particle as well as forming the small
change of scale before conversion. Test several mantissas and split the
run across windows. A preview must copy each particle's history, while
an in-place replacement starts a fresh one.

<!-- L5308 -->
## A static analysis still has to recognize dynamic wrappers (2026-12-27)

The [ring analysis review](../history/audit_ring_wrapper_2026_12_27.md)
found that a line with a programmed cavity reached the compiled
reference walk, where the generic fallback refused it. A neighbouring
RF detector returned false on the same object. Exercise each walk
directly, including both frame wrappers around the programmed element.
Keep numeric admission inside the wrapper method so the ownership
census can see the full wrapper family.

<!-- L5420 -->
## Check the derived coefficient on each turn (2026-12-28)

The first [chromaticity correction](../history/audit_correctness_2026_12_28.md)
rechecked every field of two dispersion maps after each update. Each
field walk cost 192 bytes in Float32 and 256 in Float64. Checking the
static and nominal inputs at construction and each live value when read
restored the zero-allocation refresh. Keep the gamma check where the
updated values meet, since finite factors can still overflow.

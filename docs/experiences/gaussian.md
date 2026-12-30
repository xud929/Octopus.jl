# Gaussian beam–beam tracking

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L2877 -->
## A derived number typed into a spec puts the object it came from into the spec's snapshot

`GaussianStrongBeamSpec` takes `kbb` and `klum` as inputs, and both are
derived from the TRACKED beam -- its charge, reference and population, and
for `klum` its macroparticle count -- with the strong bunch. In a script
that is invisible: two lines beside the constructor compute them from the
same `input` block. Written to a machine snapshot (2026-11-27, the
weak-strong example from a machine description), the element carries a weak
beam and a run size into a file whose rule is that it holds the machine
alone (R1 of `design/machine_description_followups.md`). The first draft
worked around it by rebuilding the kernel through the flexible spec form,
which also revived the retired thin-kernel spelling, and the owner refused
both the same day (`history/weak_strong_machine_description_example_2026_11_27.md`,
"Revisions"). **Why:** a spec parameter is whatever its constructor accepts;
a number that depends on another object is a dependency the file cannot
express, so it either binds the file to that object or is retyped by every
reader and checked. **How to apply:** when a spec takes a parameter that a
run object determines, derive it at compile from that object (the
strong-strong kick scale, R5, is the precedent) and keep the explicit
spelling as a deprecate-and-keep override; until then a reader holds the
run to the file by a refusal that names the remedy, never by scaling
silently; and a workaround that needs the flexible spec form to reconstruct
a kind no constructor offers is the signal that the kind is retired or the
parameter is misplaced. (The strong beam's derivation landed the same
night as S8 of `design/strong_beam_element.md`: the physics form `charge`,
`npart`, the compile keyed on the tracked beam, the `:strong_beam_scale`
receipt; the stopgap refusal lived for one commit.)

<!-- L2905 -->
## A parameter exclusive with the example's spelling is undecidable to the effectiveness contract until it gets a move of its own

The strong beam's physics form (`charge`, `npart`; S8, 2026-11-27) is
exclusive with the explicit `kbb`/`klum` its registry examples spell, so
the element parameter effectiveness contract's generic move -- one key added
beside the example's -- was refused by the constructor for all four new
parameters, and they landed in the contract's rejected bucket. The first
gate caught it at the ratchet (36 against the bound of 32), after every
targeted check had passed: the contract itself had reported "passed" with
the four under "undecided and NOT verified", a line in a long message.
**Why:** the contract decides a parameter by perturbing the example; a
parameter the example cannot hold beside its own spelling needs the probe
re-spelled, and the contract has a table for exactly that
(`_perturb_coupled_overrides`: the thin beam's inert third components, form
2 of the optics point), which a new exclusive spelling must join. **How to
apply:** when a kind gains a parameter that is an alternative spelling of
something its example already has, add the coupled move in the same batch
(withdraw the example's spelling with `nothing`, give the new one, move it),
give the probe whatever the new spelling needs to compile
(`_STRONG_BEAM_PROBE_FACTORS` for a scale derived from a beam), and read the
contract's `rejected` metric against the suite's ratchet BEFORE the gate: the
ratchet is the tripwire, and it fires in the gate's second hour.

<!-- L2928 -->
## Two families each consistent with themselves are one decision not taken

The 2026-10-18 audit found the soft-Gaussian's luminosity dividing by the
full macroparticle count while its kick renormalized to the survivors (F-8)
and made the luminosity follow the kick; PIC followed the other rule, a dead
particle taking its charge with it, and the suite pinned the two families
apart ("the two semantics must stay distinguishable"). Each family was
consistent with itself, and the framework held two meanings of a lost
macroparticle for six weeks without anyone asking which one it meant. The
weak-strong element's derived luminosity scale (S8, 2026-11-27) had to pick
one, the question reached the owner as a todo row, and the ruling of
2026-11-28 made the physical one the framework's
(`history/strong_strong_loss_convention_2026_11_28.md`). **Why:** aligning a
quantity with its neighbour inside one family is a local repair; a physical
convention is a framework-wide decision, and a pin that keeps two
conventions distinguishable records the absence of that decision as if it
were one. **How to apply:** when a fix aligns one quantity with another
inside a family, grep every other family for the same quantity; if the
conventions differ, open a todo row for the owner's decision instead of
pinning the difference, and until the ruling state at both sites which
convention each follows and why.

<!-- L4403 -->
## A B lives in a parameter range, not in a branch

The note's first instance rule kept one row per kernel branch an instance activates. Its review found the near-round
strong beams in Float64 beyond the exact bound from eta 4.4e-4 to about 0.1 (the plain Faddeeva difference's
cancellation, the host arm 9.05 to 0.92 of the bound, both Faddeeva algorithms alike), inside one branch, where no
regime row lay between eta 0.01 and 0.98, and the generic CPU-CUDA rule holding there (at most 9.0 x envT): only the
exact check sees it, and only at parameters a row reaches. **How to apply:** an instance set the exact check judges is
chosen by the parameters a formula's conditioning depends on (a scan across them, rows kept within a factor of two of
their bound), not by the branches alone; a branch-based row rule is a coverage floor, not the set.

<!-- L4569 -->
## A calibration measured through an approximate function calibrates the approximation

The near-round switch's Float64 conditioning factor (nominal 64, observed 40.53) was meant to measure the Faddeeva
difference's cancellation; the second review pass found it measures the truncation of Johnson's continued fraction with
his fitted term count (up to 23.5 eps at 20 <= |z| < 160, where the switch evaluates): one more term and the observed
factor falls to 3.84 and the calibration script's floor goes red. **How to apply:** before a measured constant is read as
a property of the physics, check that the functions it is measured through are accurate in the region it samples (a
denser grid there than the function's own validation used).

<!-- L4578 -->
## A Float32-accurate function in Float32 arithmetic: find where the rounding is made, then compensate only there

Unit F6 replaced the Float32 strong beam's w(z), evaluated in Float64 at a 4.3 times slower GPU turn, by an algorithm in
Float32 arithmetic. Step 1 separated the error's sources on the failing rows: w's own Float32 rounding (3.4 to 4.7 eps),
amplified about 1/eta by the near-round difference, was the whole of it; the switch needed no change. A shorter Weideman
form (N = 22, its coefficients for its own L computed in 512 bits) with error-free pairs only at the last 8 Horner steps,
the reciprocal and the final combination reads 0.4989 eps (the Float64 evaluation 0.4954) and is cheaper on the GPU than
the plain N = 40 form (0.20 against 0.35 ns per kick). The GPU compiler contracted a plain product feeding an add into an
`fma` even inside the error-free transformation (28 of 236,683 points one ulp off the host): written `fma(a, b, 0)` it
cannot. **How to apply:** locate the dominant rounding before choosing a precision; compensate there; on the device write
every product of an error-free transformation as an `fma` with a zero addend; and test host-device agreement bitwise on a
dense grid.

<!-- L4629 -->
## A limit is the formula's only once every approximate function in it reads exact

The third session documented a wide Float64 strong beam reading B at every eta as the Faddeeva difference's cancellation
near the axis, and unit W of the fourth session first kept it as a documented limit beyond the near-round range. The
third review pass read the same beams with the 256-bit w correctly rounded in place of the Float64 one: 3.05 to 31.9 of
the bound fell to 0.49 to 4.14, the witness at eta 0.3 to 0.956. Weideman's form, accurate to 4 to 6 eps everywhere,
was the cause where |z| < 1, and the difference only amplified it. A Maclaurin series there removed the limit outside
the near-round range. **How to apply:** before a B is documented as a limit of the formula, read it once with every
approximate function the formula calls replaced by its exact value (an `@eval` in a probe process); what remains is the
formula's, what goes is the function's, and a function's fix is usually cheaper than the formula's rewrite.

<!-- L4703 -->
## A fix for divergent warps is paid by the warps that never diverged

Unit H measured one Horner loop over per-lane coefficients for the Float64 w(z), meant to remove the 40% the near-origin
series costs an elliptic beam whose warps straddle |z| = 1. Every variant removed it (-27 to -28%, near round up to
-20%), and every variant was slower, beyond the spread, on the wide beam whose particles all take the series (+0.7 to
+1.5%): those warps had nothing to remove, and a per-lane selection adds work to each of their steps. The owner's rule,
faster on every fixture, kept the code. **How to apply:** time a branch-free or unified rewrite on the inputs where
every lane takes one side, as well as the mixed ones, and on the device clock (CUDA events): the wall clock of a long
probe process carried a host-side state of about 3 ms per call that came and went between blocks.

<!-- L4891 -->
## Host identity and device arithmetic need separate checks

The [Gaussian launch probe](../history/turn_values_stage1a_2026_12_20_evidence/covariance_launch.jl)
held the beam, workspace, covariances, slice vectors and initial particles
fixed. A device branch covering both zero and nonzero coupling rounded
some positions differently from the corresponding specialized kernels.
Vary the argument type separately from its numbers. When one host type
can select multiple kernels, preflight all of them before the first launch.

The same stage's [allocation probes](../history/turn_values_stage1a_2026_12_20.md)
also found that writing a wrapper with host references into a mutable slot
can allocate on every assignment. Keep the wrapper as the input and store
the bare realized element inline. Measure the row, the segment update and
the launch conversion as well as complete turns. A timer stopping after
the row omits the last two costs.

<!-- L5489 -->
## Widen constants before cancellation (2026-12-28)

In the [Gaussian comparison](../history/audit_gaussian_2026_12_28.md)
256 and 512 bits reproduced the same error of 0.065 in a covariance
derivative. Both runs widened the same rounded factors before dividing
by a difference of variances. Form the roots at the working precision
and select that precision from the primal. Check the scalar, the dual
and an independent integral on the same rounded inputs.

<!-- L5498 -->
## Measure the worker and both sides of a switch (2026-12-28)

The [fused luminosity worker](../history/audit_gaussian_2026_12_28.md)
allocated 64 bytes per particle while the outer method looked clean.
Its closure call was missing from the module-binding scan. Eliminating
the box still left 16 bytes per particle until the accumulator's length
was carried by its type. Compare at two particle counts on the same
chunk grid. On the device, sort by both field arguments and time
homogeneous inputs too. A change to the Horner code moved the cost of
the unchanged continued fraction.

<!-- L5509 -->
## Differentiate the change of panel as well as its contents (2026-12-28)

In the [Gaussian selection study](../history/audit_gaussian_selection_2026_12_28.md)
the difference between two accurate potentials was so small that dropping
a weight derivative was hard to detect. The same code with two nodes per
panel made the radial and anisotropy omissions visible at 0.095 and 0.324.
Compare to AD of a separately written scalar potential. Keep a physical
accuracy check on the actual rule as well.

<!-- L5518 -->
## A branch can have two entrances (2026-12-28)

In the [continued-fraction experiment](../history/audit_gaussian_selection_2026_12_28.md)
all lanes took nine iterations of the same fraction. Half entered through
the first predicate, half through the second. A change to a different
polynomial moved a reconvergence instruction and changed the cost from
4.25 to 2.94 ns. Grouping those same particles by entrance gave 2.91 and
2.90 ns. Sort by the predicates that split lanes before attributing time
to arithmetic inside a branch.

<!-- L5528 -->
## A captured worker has its own call method (2026-12-28)

The [closure census](../history/audit_gaussian_selection_2026_12_28.md)
found 2,288 additional call methods in the local module. Looking at a
closure type's constructors had missed both luminous workers and a box
in the moment reader. Check the signature in the current world and include
a known worker the old scan missed. The serial reader now captures the
input rows separately from the selected result.

<!-- L5537 -->
## Check artifact contents on both sides of a new binding (2026-12-29)

The [Gaussian field gate](../history/audit_gaussian_selection_2026_12_28.md#first-gate-attempt-and-correction)
caught a stale HDF5 group list in a loss-accounting test. A zero-strength
collision still bound a field for each beam. The aperture-only control
had no binding. When changing which objects a window records, check the
exact group lists in neighboring fixtures, including zero-strength sources,
and verify the absence of the group when the source is absent.

<!-- L5546 -->
## Recheck what an accuracy witness measures after a repair (2026-12-29)

In the [Gaussian study](../history/audit_gaussian_standard_2026_12_29.md)
the old conditioning probe read 0.02468 at the Float64 transition.
Following the calls showed that the new core had bypassed the
subtraction the probe calibrated. Reading the elliptic formula directly
gave 3.31563. Keep both the calibration and the production upper bound.
A second check had relied on different methods rounding to different
momenta at one radius. Six comparisons became equal after the repair.
At 16 radii with the same rms widths the tests saw every deliberately
misdirected live kick on CPU. Compare the impulse before adding it to
the incoming momentum too.

<!-- L5559 -->
## Bind observer handles separately from window initialization (2026-12-29)

A [programmed recompile](../history/audit_gaussian_standard_2026_12_29.md#ownership-and-observer-binding)
can replace the source of a measurement during an observer's lifetime.
Compare the observer with the rows the task actually wrote, and count
both bindings and initializations. Test a first-turn change separately
from a later change. The first can still affect the admission receipt.
The second would need another binding in an already admitted window.
A compiled kernel supplied by the caller also has its own lifetime.
Restore only the fields the task owns and check a second caller's view
on both success and failure.

<!-- L5571 -->
## Confirm a compiler experiment on the full tracking window (2026-12-29)

The [Gaussian inlining controls](../history/audit_gaussian_standard_2026_12_29.md#inlining-controls)
took a one-turn Float64 flat case from 927.45 to 566.13 ns per particle-turn.
The separate device method then took 974.86 versus 932.48 inline in the
three-turn production comparison. Recheck the candidate from a fresh
process on the full workload. Keep the unchanged input digest, generated
kernel resources and timing ranges together.

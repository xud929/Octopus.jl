# External codes and lattice translation

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0273 -->
## External codes: measure their conventions, never read them

- MAD-X RBEND `L` is the CHORD by default (`rbarc`); MAD-X `sbend, tilt=` is
  Octopus `ref_tilt`, NOT `tilt` — the keyword trap the whole ref_tilt feature
  exists for; PTC's `T` is conjugate to delta with opposite orientation; MAD-X
  TFS output truncates to 10 digits unless `set, format="22.16e"` — which once
  masqueraded as a 3.9e-10 physics deviation.
- MAD-X 5.03.06 IGNORES `k0` on SBEND for PTC (measured bit-identical with k0
  absent, 0, 0.12, 1e-6), so `h != b0` has no spelling there; EFCOMP field
  errors DO transfer, take INTEGRATED strengths, and are the only door to
  orders above K3 on a thick element — the k3 ceiling is MAD-X's attribute
  surface, not PTC's.
- PTC's wedge branch reads a module variable left with no initializer; its
  MAD8_WEDGE branch hardcodes (1,2). Both are now declared behavior in
  `wedge_coeff`'s metadata because they were measured, not because any manual
  says so.
- PTC ptc_twiss carries its own proton mass (0.938272081358 GeV, measured
  2026-09-15 from a thin-cavity M65 that missed the header-beta0 formula by
  3.4670291637617368e-10 and closed to 1.1102230246251565e-16 at the
  effective beam); MAD-X twiss scales its (T, PT) by beta0 and omits the
  slip; xtrack's (zeta, delta) needs only the slip shear Sh(-C/gamma0^2).
  The conversion law per code is now a table header line, not prose.
- BBSCL (2026-11-22, `history/bbscl_comparison_2026_11_22.md`) scales both
  strong-strong kicks with the ELECTRON classical radius and no charge sign
  (`bbcol3d.cu:284-285`), prints its luminosity per particle pair in cm^-2,
  takes the half crossing angle, rotates its longitudinal plane by `-nu_z`,
  and reads SAD integrated strengths where Octopus reads per-metre ones. None
  of this is written anywhere in its tree; each was read from the source and
  then confirmed by a small matched run before the production runs (the
  first-turn luminosity agreeing to 0.1% was the receipt that the
  `N_e m_e/m_p` workaround did what the reading said). An external code with
  no sample input and no manual is compared by reading its parser, writing
  the smallest input that runs, and matching one observable before trusting
  a timing. Its clock bit too (record section 9.1): `gpu_time` closes after
  a 147 MB text dump of the beam, so the per-turn numbers first recorded
  were a total divided by a turn count; a foreign clock is read as a slope,
  the same input at two run lengths. And the attribution written from
  reading both codes (the integrator order) was wrong: a per-element
  decomposition, one kind per arm against a baseline and summed back to the
  full turn (2%), put half the lattice gap in the dipole fringe model and a
  third in a branch the physics never takes, settled by `@eval` variants of
  the one method with bit-identical physics. Measure before attributing.

<!-- L3088 -->
## A source translator needs an independent instrument at each boundary

The MAD-X campaign of 2026-11-29 found differences that an element-name
table cannot express. MAD-X powers associate left (`2^3^2 = 64`), its
`DEGRAD` is 180/pi, and BEAM commands snapshot a reference with their own
species and energy-key precedence. The source evaluator, native field
consumer and emitted Julia each need a witness. A parsed expression that
prints plausibly is not evidence that the exported lattice has the same
live relationship. The expression oracle is regenerated independently from
MAD-X; the native round trip checks both the original and retuned value.

The validation instrument also has a state boundary. A fresh Julia module
still shares Octopus's global knobs, so a generated file with missing knob
declarations can appear self-contained while the source translator's knobs
remain registered. Remove its private knobs and hide the copied source
inputs before loading the emitted script. Survey coverage comes from the
independent engine's explicit occurrences, not the converter's element
dictionary; otherwise a completely dropped element can disappear from both
sides of the check. Keep deliberate sign and normalization defects beside
the green comparisons.

Two supplied pre-match HSR scenarios have hyperbolic transverse spectra.
PTC can print finite beta columns there; those columns are not stable
periodic optics. Octopus's `physical.tunes` requires a complete normal-mode
frame and is empty on those inputs, while its mode clusters retain the
surviving stable pair. The first classifier incorrectly used the former as
an inventory of the latter. The corrected check compares the spectrum and
resolved cluster modes and requires the whole-frame optics to be
unavailable. A third HSR case has only an initial-value Twiss reference;
transport agreement must not be called a periodic-orbit result.

<!-- L3119 -->
## Exercise the public API at the machine's actual size

The same campaign's explicit per-element validation loop ran a full ESR
map, while the public `TrackingTask` probe did not return before a 420 s
timeout and allocated about 1.18 billion objects. Generated bookkeeping
walkers and captured machine-sized tuples caused compiler work before the
particle kernel was reached. A branch returning a host loop from inside a
generated method still instantiates the giant tuple expression. The large
tuple must dispatch around that generated method, and inference barriers
must also cover the closures that admit it. The bounded execution route
keeps the small-line fused route and verifies particle contexts, stochastic
streams, intermediate precision, loss attribution and physical assembly
entrance/exit maps. The design is
[`large_lattice_execution.md`](../design/large_lattice_execution.md).

Device availability has an execution boundary too. The filesystem sandbox
hid the host's NVIDIA device nodes; an approved host process saw the RTX
4500 Ada and ran the required CPU/CUDA checks. Report `CUDA.functional()`
and the device from the process that ran the check. A negative sandbox
probe does not establish that a GPU is absent from the machine.

The follow-up on 2026-11-30 found that homogeneous drift probes were too
kind to the compiler. An eight-runtime tuple cycle exposed quadratic
boxing in ordinary guard, constructor and common-type scans: each allocated
94.45 MB at 1,024 entries, and compiling the line paid three scans.
Indexed inference-erased walks reduced each to 196,672 B, but the constructor
needed an explicit noinline boundary too: the optimizer otherwise
inlined the erased walk back into its concrete tuple. Allocation scaling,
not a short wall-clock sample, was the discriminating check. Initial bind
maps and their source-side tuple walk needed the same treatment; a zero
source-cavity count could not justify skipping the runtime census, which
exists to reject a runtime-only cavity. The final public input paths and
remaining initial preparation cost are in
[`audit_madx_runtime_2026_11_30.md`](../history/audit_madx_runtime_2026_11_30.md).

Batching also changes when coordinates are stored. A return-type proof
prevents narrowing but says nothing about shared callable state or aliased
storage. The runtime review's counter callable changed its serial results
under element-major execution; shared x/px arrays and repeated-index views
did too. Positive native eligibility, checked through actual wrapper values,
injective strided storage and pairwise nonaliasing admit batching. Other
accepted inputs keep the original scalar fold. Cache the return-type proof
by type; a wrapper's eligibility can depend on its actual inner value.
Keep the failing controls and the rejected finite-Union witness together.

### A registry addition changes the existing sweep's outer tests

The MAD-X campaign's 2026-11-30 gate passed the parameter-effectiveness
contract with 608 checked parameters and zero ignored fields, then failed
its suite wrapper's old unperturbable ceiling: 38 instead of 35. The three
additions were single-method declarations; the same five nonmethod holes
remained. A second unchanged wrapper required 29 derivative successes while
the new examples produced 43, with no disagreements and the same five
documented exceptions. Both failures were reproduced before correction.

Read the global registry consumers and their outer test assertions when
adding a kind. Derive declaration names from registry schemas and pin
nonmethod holes by name and reason. Derive the expected derivative population
from examples, then compare actual verified names and exercise lost-name and
equal-count wrong-name controls. This preserves old coverage as kinds grow.
The corrected blocks passed 106 and 33 assertions; the ten-block neighbour
checkpoint passed 1815 assertions with one existing explicit line-construction
skip. No physics tolerance, contract acceptance or exception bucket changed.
The indexed U8 registry-tripwire report records the executing evidence.

### Struct-like reflection includes indefinite structural aliases

The 2026-11-30 MAD-X gate completed its legacy checks and all 22 CUDA
validation scripts, then the observer suite's module-wide hook discovery
errored on the private long-tuple dispatch alias. Julia reports such a
Tuple type as struct-like, while fieldnames requires a definite field count.
The runtime was not the failing consumer. A local test predicate now
distinguishes Tuple/NamedTuple aliases from nominal hook-entry structs and
uses hasfield only on the latter. Concreteness is not the distinction:
LineObserverEntry and LineActionEntry are valid UnionAll declarations.

Five structural-alias counterexamples and registry-derived parametric
positives preserve that boundary. The corrected scheduled-hook block
passed 41 assertions and its strong-strong sibling passed 5. The independent
source/test census found no second arbitrary module-binding fieldnames scan;
the other field sweeps start from AbstractTrackOp descendants. Run the
unchanged reflection consumers when introducing a private type alias:
area-only checkpoints and a passing core do not execute them. U9 preserves
the red exception and scoped green evidence; the combined full gate retains
its separate authority.

<!-- L5267 -->
## A whole-ring check needs two different controls (2026-12-26)

In the [integration study](../history/audit_numerical_2026_12_27.md)
the order-2 reference's vertical half-trace moved from 0.048 to
0.938 between one and two steps. An exact dipole still splits a
gradient. Match order and step count to isolate the dipole split,
then refine both for convergence. A stable orbit can also lie far
from the beam. Check the fate of off-axis particles before quoting
a tune shift. A 45° roll needs a label-tie check even when the two
frequencies are distinct.

# MAD-X reference-particle translation

This subtask closes the reference-particle defects found by the MAD-X
translation neighbour audit. The reference is MAD-X 5.09.03
`src/mad_dict.c` (`beam`) and `src/mad_beam.c` (`update_beam`), checked with
cpymad 1.18.1. It adds no ElementSpec or tracking map.

Each supported, unqualified BEAM command is evaluated when read, as MAD-X
updates its current beam. The default is a positron with total energy 1 GeV.
Within one command, ENERGY takes precedence over PC, GAMMA, BETA and BRHO;
a later command can select a different spelling. A species or mass update
without an energy input retains the preceding total energy. Named particle
presets supply their MAD-X mass and charge; an explicit MASS without
PARTICLE creates a user particle. Magnetic rigidity uses the absolute
charge, so negative species retain positive momentum and rigidity.

The parser stores the resulting beam values, allowing subsequent
`beam->...` expressions to read the same consistent reference. Emitted
Julia uses a native ReferenceParticle and preserves the selected native
energy spelling where one exists. Source beam expressions are snapshots,
not lattice field knobs. Distribution and intensity settings are diagnosed
as untranslated because this translator produces a lattice.

Sequence-qualified BEAM commands, radiation and reverse-beam BV are
explicit refusals in this stage. A single global beam dictionary cannot
represent several sequence-associated references safely. Unknown particle
names require explicit mass and charge. Unsupported attributes are refused
by name.

Regression checks live in `test/suite/madx_reference.jl`. The audit unit
report records the red and green runs, exact oracle values, scope and any
remaining limitations. The root campaign owns the full final-tree gate.

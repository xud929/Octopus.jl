# Study and identity review

The independent reader covered every line of the initial 355-line
study script and all new identity-contract hunks against sections
10.4 and 13.6 of the Twiss theory and the velocity-slip formula.
The [audit](../audit_coupled_6d_2026_12_25.md) records the coordinator's
measurements and fixes. The draft line numbers below predate those fixes.

### LEAD S-1 [Moderate, high] validation/twiss_coupled_study.jl:170

Differentiating the slip function in `src/elements/rf_cavity.jl:82–93`
gives 1/γ². The draft shear used C/(γ²−1). At 59.2 m and γ = 6000
the difference is 4.568e−14 m. Apply the shift at the RF cavity and
state the order relative to the crab.

### LEAD S-2 [Moderate, high] src/contracts/twiss_dispersion_identity.jl:598

D15 to D18 checked the result type under `strict=false`. A result with
a failed verdict and unchanged physics could pass these predicates.
Require a nonfailed verdict and check certification on the repeated group.

### LEAD S-3 [Minor, high] validation/twiss_coupled_study.jl:207

The passage draft derived availability from row numbers. Inserting a
new point before the group would move availability to the wrong physical
setting. Use measured group size and matching ambiguity for the history,
keeping the expected positions only as test assertions.

The cofactor normalization, sign conventions, path limits and Pauli
expansion agreed with the theory. The reviewer derived a rank lower
bound of two for a two-mode frame with a nonzero z row, identified the
north pole in the singular limit, and suggested the real-basis Gram
projector for close eigenplanes. No Julia execution or edits were
assigned to this reader.

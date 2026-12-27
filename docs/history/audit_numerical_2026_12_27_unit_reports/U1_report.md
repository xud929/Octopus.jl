# U1. Misaligned lines and extraction

The first independent review read the declaration walk and the coordinate
checks in `src/contracts/rounding_reader.jl` (90–150, 534–728, 836–915),
`src/elements/misalignment.jl` (455–550), `test/suite/rounding_float64.jl`
(490–608) and `test/suite/common.jl` (512–725) at ae4ecf99. The second
review examined the changes to those files and the runner and scale tests.
Both were static. The coordinator ran the controls in the evidence directory.

### LEAD U1-1 [Moderate, confidence high] src/contracts/rounding_reader.jl:146

Expanding the spec count while retaining one compiled wrapper sends a
wrapper-only declaration to the member branch. It suppresses the exact and
unchanged checks even for coordinates outside the declared class.
Run `frames.jl` on the starting tree. Expect three named exclusions in
each precision. Run the regression with synthetic x, y and pz defects
and check which judge caught each defect. A CPU/CUDA violation alone
does not establish that the 256-bit reference caught the error.

### LEAD U1-2 [Moderate, confidence medium] src/contracts/rounding_reader.jl:124

Both the production and test walks descend only one level. A design roll
around a misalignment can hide the composite line's declarations.
Run `frames.jl` with the 2.5 rad bend and compare the reported member
count with and without the roll. The first review left reachability open.
The coordinator reproduced two members without the roll and one with it
on ae4ecf99. The second review checked the independent assertion that
one of the two declarations belongs to the magnet itself.

### LEAD U1-3 [Moderate, confidence high] src/contracts/rounding_reader.jl:890

On the first repair a pitched multi-spec girder above three turns
lost the line's CPU/CUDA comparison. The direct declaration had expired
and the previous line floor no longer applied. Run `above.jl` with its
fourth-turn pz perturbation. Compare the direct bound, the line floor
and the exact-reference exclusion individually.

### LEAD U1-4 [Unconfirmed, confidence medium] src/contracts/rounding_reader.jl:1058

The survival walker reads the current inner map while the declaration
walker reads the nominal base of a turn wrapper. The reviewer questioned
whether the former field exists. Check `src/elements/turn_modulated.jl`
at the TurnModulated declaration. Both fields exist, and the declaration
method uses the nominal base. No failing case was established.

The reference-loss comparison precedes the exact check's exclusions.
The spec count still enters the generic bound. In the runner the source
file and unit index identify definitions, and the selected scale block
calls the task overload and the runtime overload. Review found no further
selection issue in that block. No independent Julia or GPU run was made.

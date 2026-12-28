# U3. Task schemas and placement tags

Independent source review of items 10 and 11 during implementation.
The reviewer checked whether forwarding could hide an option or composition
could lose tags. No Julia execution or file changes by this unit. Live method
redefinition and tests in development were outside the review.

The changed metadata and construction code in
`src/tasks/strongstrong/interface.jl:2764–2783,2900–2908,2942–2955,3139–3142,3253–3264,3877–3914`
was compared with its builder at 3751–3875 and with
`src/tasks/Tasks.jl:346–411,450–468`. Placement checks covered
`src/lattice/tools.jl:130–253`, `src/elements/beam_line.jl:183–191,610–695,880–889,1145–1151,1454`,
`src/lattice/Lattice.jl:235,280–313,359–409` and
`src/lattice/composition.jl:15–31,113–148`. Lines refer to the interim diff.

### LEAD U3-1 [minor, confidence high] src/elements/beam_line.jl:186

The override diagnostic repeats its path. The guard starts with uppercase
`Placement`, while `src/lattice/overrides.jl:270,284–286` strips a lowercase
prefix. Call `with_overrides` on a retained child line with
`"R/S" => (template="Q",)` and count occurrences of the path. Expect two.

### LEAD U3-2 [minor, confidence high] src/lattice/tools.jl:135

The schema docstring still described only expansion. Search lines 132–142
for `tags`. Expect no match on the reviewed revision.

## Checks without leads

The tracking builder had 15 named keywords and nine exceptions. The paired
builder had 13 and nine. The paired wrapper used the same builder roster
that supplied metadata coverage. The reviewer recommended checking the
current builder at validation too. Placement probes used selected tag sets
after expansion. Adoption refused construction keywords. Recursive inspection
and task admission each combined inherited tags. The earlier override and
hidden-marker fixtures also needed migration.

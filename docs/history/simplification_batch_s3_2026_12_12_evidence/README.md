# The rounding simplification batch, third session (2026-12-12): the units' probes, outputs, reports and briefs

The design note is `../../design/rounding_simplification.md` (approved 2026-12-11; its "as landed" line names the
units); the session's approval is `../../HANDOFF.md` of the session's first commit (section 8), and its record is written
at the session's end. Julia 1.12.4 on the development host (Xeon Gold 6430, RTX 4500 Ada), each unit in an agent
worktree and a depot of its own, the GPU shared (each output names its co-tenants where it timed anything). Paths inside
the probes point at the scratch directory they ran from (`/tmp/claude-octopus-sb3/<unit>/`) or at the unit's agent
worktree (removed after integration), so read them as the method and rerun from the repository root with the paths
adjusted. A long log is kept as an `.excerpt.out` (its head, its tail and the lines naming a verdict); bulk data stays
in `result/simplification_batch_s3_2026_12_12/<unit>/`, regenerable from the probes.

The coordinator writes the table of directories below when the units have landed; a unit adds its directory, never
this file.

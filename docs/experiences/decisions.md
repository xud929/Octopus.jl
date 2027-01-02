# Standing decisions and reopening conditions

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

## TODO selection by significance (2027-01-01)

The owner adopted [Stage 1](../history/todo_prioritization_2027_01_01.md)
after all three tasks in the fourth batch came from that campaign’s
discoveries. Use the [priority guide](../guides/todo_prioritization.md)
for the TODO closure loop. Keep the ordinary handoff plan-driven.
Classify consequences independently of effort. Continue to audit and
record findings. Review their priority against the full backlog.
The owner can adjust time shares and limits at startup. Revisit the
policy when measured outcomes show neglected major work or a client
cannot carry the same decision across sessions. No standing execution
or delivery authority follows.

## The cavity chain refuses a derivative that is only roundoff (2027-01-02)

The coordinator of the January 1 campaign chose the
[strict rule](../history/audit_todo_chain_rule_2027_01_02.md) under the
owner's approval of the campaign. A cavity whose energy does not follow
the exit before it is refused when that exit has a derivative, even one
left by terms that cancel. The message gives a spelling that works.
Three rules that forgave roundoff each accepted a wrong derivative.
Reopen only with a rule that refuses every line of the three reviews.

<!-- L4784 -->
## Standing decisions, deliberately not being done

Closed with reasons; reopen only if the stated condition changes.

- **Named turn-value outputs** — indexed selection (`v[i]`) is sufficient
  for shared sources. The [owner's decision](../history/turn_value_outputs_2026_12_25.md)
  closes the proposal for `v.x` in D13.

- **Soft-fringe solenoid** — only Elegant has one and it is a field-map
  integrator, not a portable analytic model. Revisit if a fringe-region study
  appears.
- **`pz` fail-fast gap** — accepted because production runs use
  `allow_lost_particles`; the conditions that would reverse it are recorded in
  the archive.
- **Node-solve caching / the ~1e-4 interpolation floor** — closed negative,
  twice: it introduces more error than it removes.
- **Deriving the beam-beam-mediated vertical response ratio** (0.205 of the
  horizontal emittance growth rate under horizontal crab phase noise; the
  crab-cavity noise theory note, section 4.5) — owner decision 2026-10-18: a
  physics research problem, not Octopus development. The validation keeps the
  measured ratio as an explicit input; the row is in the archive.
- **Nightly scheduled jobs on the shared 128-thread box** — the 2026-08-07
  system-manager directive stands; benchmark and nightly scripts ship inert
  and opt-in per machine, and nothing unattended writes to shared history.
- **`AGENTS.md` carries stable invariants and routing only** (2026-09-03
  restructure, owner decision). Dates, campaign identifiers, directory
  counts, and incident narratives live in generated registries, this file,
  the Measured Lessons, and `docs/history/`; procedures live in
  `docs/guides/`, one guide per routing row. A fact that will age does not
  go in the entry point; a tripwire test replaces any hand-maintained count.
  Reaffirmed 2026-12-08: the owner declined the rounding policy's proposed
  invariant and routing row, `AGENTS.md` serving as the entry point; a
  policy is reached from the guide its work already routes to and from
  `docs/README.md`.
- **Automatic beam definitions and machine-level reference particles on the
  `Machine`** (owner decision 2026-11-26, R1 of
  `design/machine_description_followups.md`). The machine holds lattices
  and shared knob roots; a beam is a run object built on a
  `ReferenceParticle`, and each lattice carries its entrance reference.
  Reopen when a consumer needs a beam described by the machine; the beam
  receipt in the run artifact comes with it (the deferred row of
  `todo.md`, 2026-11-27). Superseded in part on 2026-11-29: user-selected
  saved data, including beam keyword definitions, is authorised by
  `design/machine_description_composition.md`. Tracking still constructs
  the live beam, and the reference remains the lattice's. Planned revision
  agreed 2026-11-30: [the API design](../design/api_reference_and_task_interfaces.md)
  moves the authoritative live reference to Beam and adds an optional live
  lattice beam attachment, with explicit analysis/export context. This is not
  implemented; the current lattice reference remains until that migration's
  stages land. Landed in part 2026-12-02 (stage 4 of that design): the beam
  carries the live reference as its one physical record and a `Lattice`
  carries none (`Lattice(...; reference = ...)` is refused by name with both
  remedies); a design reference is saved data of the machine,
  `data[:design_references][:NAME]`, and the snapshot is written in format 3,
  an older file's lattice reference reading only through
  `migrate_references = true`. The optional live lattice beam attachment and
  the explicit analysis context remain stages 5 and 6.
- **Element templates and libraries inside TOML** remain Julia abstractions,
  through `include`, `using` a library module and the class form on friendly
  constructors (`design/machine_description_followups.md`, R10 to R12,
  owner decision 2026-11-26). That decision's separate prohibition on source
  includes was reopened by the owner on 2026-11-29 for hand-authored files:
  source includes and split export are implemented under
  `design/machine_description_composition.md`. Resolved run snapshots stay
  self-contained and preserve the selected line hierarchy; the TOML stores
  explicit definitions and references, without a template language.
- **A deprecation period for replaced spellings** (owner decision 2026-12-05,
  [`history/owner_decisions_2026_12_05.md`](../history/owner_decisions_2026_12_05.md),
  decision 6). While Octopus is small, a replaced spelling is removed in the batch that
  replaces it and refused by name with its replacement; existing scripts are migrated, not
  kept running. Supersedes the deprecate-and-keep condition of 2026-11-22 (the lesson "A
  deprecation keeps the code" above). Reopen if Octopus gains users whose scripts the
  owner does not migrate.
- **A removal verb for collision markers, collision-owned IP geometry and boosts, a JSON projection of the machine
  snapshot** (owner decision 13 of 2026-12-05, closed with their reasons 2026-12-09:
  [`design/machine_description.md`](../design/machine_description.md), the addendum after D18, (c)). A marker outside a
  strong-strong task is inert and counted, and the keyword line form removes one; the boost-element pair placed in
  each beam's line is good enough; the TOML snapshot is the one machine-readable format. Reopen: a second use for a
  `without_entries`; a tilted ring whose beams need a roll before the half-angle boost (a theory note first); a
  consumer that needs JSON and cannot convert the TOML.
- **Physics studies in the Octopus ledger** (owner decision 2026-12-05, same record, section
  4). A study that uses Octopus (the crab-noise production study is the first instance) is
  the owner's research, not Octopus development: it gets no `todo.md` row, and the ledger
  tracks only the tooling it needs. Same footing as the 2026-10-18 ruling on the
  beam-beam-mediated vertical response ratio above.

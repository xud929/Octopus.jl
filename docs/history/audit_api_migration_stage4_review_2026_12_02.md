# Independent review of API migration stage 4 (2026-12-02)

## Provenance

Reviewer: `octopus-api-review` (claude-fable-5-1, effort max), a distinct agent
from the stage's implementation worker (`octopus-api-early`) and from the
coordinator. Protocol: `docs/comprehensive_audit.md`, the targeted neighbour
audit and the Sub-Agents reading-unit rules (every claim a LEAD with a
severity guess, a confidence, a `file:line` on the tree reviewed and a
reproduction; clean is a result; the coverage ledger carries who inspected
what and whether it was executed). Brief: `result/api_migration_2026_12_01/stage3_4_reviewer_briefs.md`,
"Common text" and "Reviewer 2 (stage 4) scope".

Tree reviewed: `b3d8aa5` (HEAD; the 3+4 pair tree: stage 3 = `893ec87`,
stage 4 = `40f3ed7` (4A), `ad539e9` (4B), `3091107` (4C-1), `b3d8aa5` (4C)).
Every `file:line` below is on `b3d8aa5` unless a commit is named.

Phase 1 was SOURCE-ONLY by the coordinator's instruction: the pair's fast
lane was live on this tree throughout (`ps -eo pid,stat,etime,cmd | grep -E
"[j]ulia|[m]piexec"` at the start of the review: pid 2749140 `julia
--project=. --threads=4 -e using Pkg; Pkg.test(test_args=["lane=fast"], ...)`
and its test child, 14 defunct `Z` entries beside them). No Julia process
that loads Octopus was launched by this review in phase 1; the one bare
Julia or Python probe, where one was run, is named with its command. Every
"Repro" line below is therefore QUEUED, not run, unless its row in the phase-2
table says otherwise; its expected value is what the source predicts, and
phase 2 (after "Julia is free") measures it.

The worker's claims (`result/api_migration_2026_12_01/stage4_record_section.md`,
the four commit messages) were read as claims and re-derived from the source
where this report cites them; nothing from them is repeated here as verified
unless this review inspected the lines.

## Executive summary

Stage 4 is sound where its acceptance list points: every `BeamParams`
consumer in `src/` reads one derivation with its arithmetic unchanged on both
trees (18 clean items below, each with what was compared), the admission rule
reads the spelling on both task families, every constructor refuses a partial
or invalid flat set before any effect, the saved-data codec re-checks root
provenance on reading, the snapshot moves to format 3 with an explicit and
loud migration, MAD-X returns `t.reference`, and nothing in stage 4 depends on
stage 6. Four leads, none Critical or Major:

- S4-1 (Moderate): the amendment-26 ramp guard is silently skipped for a
  lattice selected from a saved machine (`machine[:NAME]`, `read_lattice`),
  because the selection returns a bare `Lattice` and `_task_machine` builds an
  empty-data machine; the pre-4C guard ran on that spelling, and the
  two-lattice refusal's remedy steers users into it.
- S4-2 (Minor): the field-by-field snapshot comparison ruling 13 requires, and
  the stage-3 leftover scans, are reproducible only from `/tmp` scripts (the
  1+2 pair's W8-1 class).
- S4-3 (Minor): seven live docstring and `element_help` strings still name
  `BeamParams` as the owner of `E0`; a followups-note code block still spells
  `reference = lattice.reference`.
- S4-4 (Minor, pre-existing): `_strong_beam_factors`' docstring calls a tuple
  holding a `Symbol` and a `Type` "isbits".

Nothing was executed in Julia in phase 1; the phase-2 queue has eight
reproductions, two of which (Q1, the migration on two real pre-4C artifacts
found under `result/`; Q2, lead S4-1) close gaps the worker's record names.

## Declared scope and depth

In scope (the design's stage-4 acceptance list, lines 363-369 of
`docs/design/api_reference_and_task_interfaces.md`, as the brief itemises it):

1. Every `BeamParams` and lattice-reference consumer, by this review's own
   `src/` (and `ext/`) grep, compared with the worker's plan tables 1.3 and
   1.4. Depth: full read of every hit.
2. The bounded, grid, sharded and copy constructors, `ext/` MPI included;
   the shard copy's count and flags; the moved read in
   `test/mpi_seam_check.jl`. Depth: full read of `src/beam/Beam.jl`'s
   construction funnel and of the MPI extension's beam-touching lines.
3. Every solver scale and loss formula reading the derived scalars; the
   arithmetic compared verbatim against the stage-3 tree (`893ec87`); the
   Float32 witness's anti-vacuity arm. Depth: line-by-line on each formula.
4. The admission rule per spelling on both task families; the kicked beam's
   unreachable branch. Depth: full read of both admission sites.
5. The partial-flat refusal before any effect (counter, registry, policy) on
   every constructor. Depth: full read of each constructor's order of
   operations.
6. The `.params` view (allocation-free, warned once, the strict log pins).
7. The saved-data codec round trips (knob expressions, root provenance
   re-checked on read). Depth: full read of the codec.
8. The removal of `Lattice.reference` and its consumers (`with_overrides`,
   equality/hash/show, includes, split export, generated Julia).
9. Snapshot format 3 and `migrate_references = true`; the remedy's validity;
   whether the migration ever ran on a real pre-4C artifact.
10. The MAD-X output and `t.reference`.
11. The ramp's guard under amendment 26 (records compared, continuation,
    skip when none saved; executed by a test; a two-lattice machine with one
    saved reference).
12. `_same_reference`'s derived bound (derivation re-done here; no runtime
    caller).
13. The include order and serialized type names.
14. The Beam docstring's four parts; the "superseded in part" markers.
15. Float32/Float64 numbers and allocations against stage 0: the instruments'
    both-tree helpers (runtime fields, never versions; does each reproduce
    its record).
16. What stage 4 leaves to stage 6 and whether stage-4 code depends on it.

Out of scope, with the reason: stage 3's own surface (the other reviewer's);
the suite files 4C did not touch except where a lead reaches them; timing
(stage 7's); the CUDA and MPI instrument arms (not runnable in phase 1, and
ruling 23 records rather than judges the CUDA arm until stage 7).

Depth statement: the files in the coverage ledger marked "full" were read
line by line by this reviewer directly (no sub-agents were used; every ledger
row is the reviewer's own reading); "targeted" means the hits of a grep and
their surrounding function were read; "inventory" means listed, not read.

## Coverage ledger

Every row is the reviewer's own reading (no sub-agents). "Inspected" means
read; "executed" names the command. Line numbers are on `b3d8aa5`; "old" is
`893ec87` (the stage-3 tree, before 4A).

| Region | Depth | Inspected / executed |
|---|---|---|
| `src/beam/Beam.jl` 590-770 (token, record, funnel `_beam_record`, `getproperty`/`propertynames`/`setproperty!`, `_beam_params_view`, `_beam_scalars`, `_check_rep_backend`, `_beam_with_rep`, the adopting constructor and its policy methods) | full | inspected |
| `src/beam/Beam.jl` 980-1035 (the policy and multi-process constructors, `_prepare_beam_initialization`, `_shard_initialized_beam`), 1085-1195 (`_initialize_beam`, the Gaussian path), 1370-1430 (`_bounded_beam`, uniform and grid), 1500-1612 (`_BEAM_PHYSICS_REMEDIES`, `_beam_physics`, `_flat_reference`, `_numeric_reference`), 811-990 (the constructor docstring's five parts) | full | inspected |
| old `src/beam/Beam.jl` 597-640 (the three-parameter record and positional forms), 850-865 (the old shard copy), 1338-1400 (`_beam_params`) | full | `git show 893ec87:src/beam/Beam.jl` |
| `src/beam/reference.jl` | full (240 lines) | inspected |
| `src/lattice/saved_data.jl` | full (397 lines) | inspected |
| `src/lattice/toml.jl` 425-491 (`_parse_machine_document`), 1625-1730 (`_toml_decode_reference`, `_toml_lattice_reference`, `_toml_migrated_reference_roots`), the `read_lattice` docstring; every `format` mention and the readers' signatures by grep (260-420, 1988) | full on the ranges, targeted elsewhere | inspected; `grep -nE format src/lattice/toml.jl` |
| `src/lattice/files.jl` 85-150 (fragment loader), 200-236 (split writer) | full | inspected |
| `src/lattice/Lattice.jl` 1-60, 148, 215-250 (the builder's steps 4-5 and `_lattice_build_options`), 668-695 (`==`, `hash`); old 244-282 (`_lattice_check_reference_knob_roots`) | full on the ranges | inspected |
| `src/lattice/overrides.jl` 50-90; old 70, 85 | full | inspected |
| `src/lattice/Machine.jl` 250-270 (`_machine_only_lattice`), 300-322 (`getindex`, `keys`) | targeted | inspected |
| `src/lattice/madx_translate.jl` 615-640, 688-730, 800-820 | full on the ranges | inspected |
| `src/tasks/ReferenceRamp.jl` 80-100, 145-160, 380-445; old 385-415 | full on the ranges | inspected |
| `src/tasks/RunArtifact.jl` 3340-3376; the `machine_toml` sites by grep | targeted | inspected |
| `src/tasks/Tasks.jl` 985-1010, 1149-1180, 1668-1682, 2316; old 1155-1180, 1673, 2311 | targeted | inspected |
| `src/tasks/strongstrong/interface.jl` 2810-2850, 3494-3499, 3505-3563; old 3505-3560 | full on the ranges | inspected |
| `src/tasks/strongstrong/slicing.jl` 118-172, `pic_cpu.jl` 965-982, `spectral.jl` 315-326, `src/elements/strong_beam.jl` 355-410, `src/contracts/Contracts.jl` 690-698, 2108-2126, 2914-2923, each on both trees | full on the ranges | `sed` on HEAD beside `git show 893ec87:...` |
| `src/knowledge/Knowledge.jl` 1878-1896 (`_DEPRECATIONS.Beam_params`, `_deprecated`) | targeted | inspected |
| `src/Octopus.jl` include list | full (grep) | `grep -n "include(" src/Octopus.jl` |
| `src/` and `ext/` greps: `BeamParams` (28 lines), `\.params\b` (13), the beam internals, `reference_spelling|npart_given|n_global` (47), `\.reference\b|:reference\b|design_references|migrate_references|_same_reference|_numeric_reference` (112), `Beam{` | full (grep) | outputs in `/tmp/claude-320114/api_migration/stage4_review/grep_*.txt` |
| `ext/OctopusMPIExt.jl` | inventory | `grep -nE "Beam|\.rep|npart|n_global|reference|shard"`: 0 hits |
| `test/suite/beam_reference.jl` | full (611 lines) | inspected |
| `test/suite/common.jl` 55-104 (`_same_reference`, its bound) | full | inspected; the bound re-derived below |
| `test/suite/legacy.jl` 40648-40812 (the ramp refusal and snapshot testsets); the `design_references` sites by grep | full on the ranges | inspected |
| `test/mpi_seam_check.jl` 1-25, 313 | targeted | inspected |
| `validation/api_migration_{preservation,ramp_preservation,acceleration_baseline,existing_driver}.jl`, `profiling/machine_description_parity.jl`: the both-tree helpers (`hasfield`, `fieldnames`, `structdiff`) and the ramp instrument's `setup` (25-82) | targeted | inspected |
| `src/elements/rf_cavity.jl` 44-50, 314-320, 821, 1328 and `interface.jl` 34-40, 990-996, 1436-1440 (the `BeamParams` prose) | targeted | inspected |
| Design note 276-370 and 609-843; `stage4_plan.md` headings and 108-255; `stage4_record_section.md` whole; `api_migration_stages1_2_2026_12_02.md` 804-1072; `docs/experiences.md` 1085-1123, 3135-3223; `docs/public_api.md` by grep and 84-92; `AGENTS.md` bullets; `docs/design/machine_description_followups.md` 140-160; the "superseded in part" markers by grep; `docs/todo.md` rows 23-25, 30, 31, 40 | full / targeted as named | inspected |
| Worker evidence under `result/api_migration_2026_12_01/stage4/`: `compare_4c_vs_4b3.json` (head, status counts), `ramp_4c_end_cmp.txt`, `accel_4c_cmp.txt`, `only_4c_end_b.log` (summary count, pass sum, NOT RUN banner), `inject_e0.log`, `inject_alloc.log`, `inject_admission.log`, `inject_4c4_s5.log`, `v2_values_4b2.log`, `snapshot_compare_weak_strong.txt`; the embedded snapshot text of two pre-4C run artifacts | inspected | `grep`, `head`, `strings -n 6 <h5>` |
| The four commits | stat and messages | `git show --stat=200` |

Executed by this review: `git`, `grep`, `sed`, `strings`, `ls`, `wc` only.
No Julia process was launched: the pair's fast lane held the host, and the one
bare-Julia probe this review attempted (no `--project`, no `using Octopus`; the
`isbits` claim of lead S4-4) was denied by the session's permission
classifier, so it is queued for phase 2 and not reported as run.

Not read (inventory only, by `git show --stat`): the bodies of
`test/suite/legacy.jl`, `machine_composition.jl`, `lattice_identity.jl`,
`madx_reference.jl`, `madx_translator.jl`, `artifact_observers.jl`,
`strong_beam_scales.jl`, `emittance_interface.jl` beyond the ranges above; the
examples' bodies; the remaining ~1,300 lines of `Beam.jl`, the TOML codec's
value and element rules, the bulk of `interface.jl`, `Contracts.jl` and
`RunArtifact.jl`; `docs/design/machine_description.md`,
`survey_and_reference_channel.md`, the two theory notes beyond their marker
lines.

## Leads

Every lead is a claim with a reproduction, not a finding; the coordinator
verifies and disposes. Severity guesses follow the protocol's scale. Line
numbers are on `b3d8aa5`.

### LEAD S4-1 [Moderate, confidence high on the mechanism, med on the exposure] src/tasks/Tasks.jl:1006
Claim: The amendment-26 ramp guard is skipped, without a word, for a lattice
selected from a machine that saved its design reference (`machine[:NAME]`,
`read_lattice(path)`), a spelling on which the pre-4C guard ran.
Mechanism: `_check_reference_ramp_run` reads the design references from
`task.machine.data` (`src/tasks/ReferenceRamp.jl:410-422`) and skips when the
machine saves none (amendment 26). `TrackingTask(machine)` with two lattices is
refused by `_machine_only_lattice` (`src/lattice/Machine.jl:258-268`) with the
remedy `machine[:NAME]`; `Base.getindex(machine, name)` returns the bare
`Lattice` (`Machine.jl:308-313`), which since 4C-5 carries no reference and
no data; `_task_machine(lattice::Lattice) = Machine(lattice)`
(`Tasks.jl:1006`) builds an empty-data machine; so the check's `haskey(
machine.data, :design_references)` is false and the ramp on a line whose
cavities are expressed over another knob runs unguarded. `read_lattice`
(`src/lattice/toml.jl`, the function after the `read_machine` methods) returns
`machine[first(names)]` the same way (its docstring says the saved data stays
behind, so that route is documented; the guard's loss is not). Before 4C the
selected lattice carried its own reference and the old guard
(`893ec87:src/tasks/ReferenceRamp.jl:399-410`) compared it. The design's stage-4
text keeps "the existing task admission guards" (design note line 300) and
forbids removing "a storage path before its consumers move" (line 358); the
remedy text of the two-lattice refusal now steers a user into the unguarded
path, and the stage-6 row (`docs/todo.md:25`) names only the stronger
cavity-dependence guard, not this gap.
Repro (phase 2, one Julia session; `A` is the executed control from
`test/suite/legacy.jl:40704-40708`, `B` and `C` the lead):
```julia
using Octopus
cpu = CPUThreadsExecutionPolicy(threads=1); @knob q1.E0 = 2.5e9; @knob q1o.E0 = 2.5e9
ref = ReferenceParticle(:proton; E0=@knob_expr(q1.E0)); other = ReferenceParticle(:proton; E0=@knob_expr(q1o.E0))
C = 100.0; ring = Linear6DSpec(matrix=[1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0; 0 0 0 0 1.0 -0.2*C; 0 0 0 0 0 1.0])
cav = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=other)   # the cavity on the OTHER knob
ramp = ReferenceRamp([2.5e9, 2.6e9, 2.7e9]; reference=ref)
lat = Lattice(BeamLine("q1m", DriftSpec(L=C), ring, cav, ramp); knob_root=(:q1, :q1o))
m1 = Machine(lat; data=Dict(:design_references => Dict{Symbol,Any}(:q1m => other)))
one() = Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0]); msg(f) = try; f(); "ACCEPTED"; catch e; sprint(showerror, e); end
set_knob!("q1.E0", 2.5e9); println("A ", msg(() -> execute!(TrackingTask(m1; policy=cpu), one(); turns=1)))
set_knob!("q1.E0", 2.5e9); println("B ", msg(() -> execute!(TrackingTask(m1[:q1m]; policy=cpu), one(); turns=1)))
set_knob!("q1.E0", 2.5e9); mktempdir() do d; p = joinpath(d, "q1m.toml"); write_machine(p, m1)
    println("C ", msg(() -> execute!(TrackingTask(read_lattice(p); policy=cpu), one(); turns=1))) end
```
Expected on `b3d8aa5`: `A` contains `is not the design reference saved for
lattice "q1m"`; `B` and `C` print `ACCEPTED` (the lead). On `893ec87` the same
scenario spelled `Lattice(...; reference=other)` refuses `B` with `is not the
lattice "q1m"'s`.

### LEAD S4-2 [Minor, confidence high] result/api_migration_2026_12_01/stage4_record_section.md:623
Claim: The field-by-field comparison of the regenerated example snapshots that
ruling 13 makes part of the stage's acceptance, and the AST scan that ordered
the stage-3 leftover search, are reproducible only from scripts in `/tmp`.
Mechanism: The record cites `/tmp/claude-320114/api_migration/snap4c4/regenerate.jl`
and `compare.jl` for the three `snapshot_compare_*.txt` outputs, and
`/tmp/claude-320114/api_migration/sigma_scan2.jl`, `compare_toml_dirs.py`,
`compare_probe_4b2.py` for the TOML and probe comparisons; the outputs are under
`result/api_migration_2026_12_01/stage4/`, the generators are not, and a `/tmp`
cleanup removes the only way to re-derive the "491 of 495 / 227 of 234 paths
unchanged" numbers. The 1+2 pair's W8-1 (census numbers traced only to `/tmp`)
was dispositioned FIX for the same reason.
Repro: `ls result/api_migration_2026_12_01/stage4 | grep -E "regenerate|compare\.jl|sigma_scan|compare_toml|compare_probe"`
prints only `regenerate_4c4.log`; `ls -la /tmp/claude-320114/api_migration/snap4c4/compare.jl
/tmp/claude-320114/api_migration/sigma_scan2.jl /tmp/claude-320114/api_migration/compare_toml_dirs.py`
lists three files (1396, 3254 and 2469 bytes on 2026-12-02).

### LEAD S4-3 [Minor, confidence high] src/elements/rf_cavity.jl:48
Claim: Live docstrings and user-facing help strings still present `BeamParams`
as the owner of the beam's energy and the source of the derived kick, the record
stage 4 retired to a deprecated view.
Mechanism: `src/elements/rf_cavity.jl:48` ("`BeamParams` owns `E0`"), `:318`
("nothing here can drift out of step with `BeamParams.E0`"), and the two
`construction_help` strings at `:821` and `:1328` ("nothing can disagree with
BeamParams.E0", printed by `element_help`); `src/tasks/strongstrong/interface.jl:38`
("`nothing` derives them from `BeamParams`"), `:993` ("derived from `BeamParams`
as:"), `:1438`. The design note (line 285-287) retires the stored record, and the
worker's documentation pass moved the `docs/` statements (the design and theory
notes carry dated "superseded in part" markers, `docs/design/survey_and_reference_channel.md:20-26`
says "where the text says `BeamParams.E0`, read the beam's reference energy")
but not these source strings, which a reader of `?ThinRFCavitySpec` or
`element_help(:thin_rf_cavity)` meets first. The statements are stale rather than
false (`beam.params.E0` still returns the value), so Minor. Beside them,
`docs/design/machine_description_followups.md:152` keeps a code block spelling
`Lattice(...; reference = lattice.reference, ...)` with only the stage-2 note
beneath it (`:155-158`), both halves of which are refused on this tree; the
file-level marker at `:19` is the only notice.
Repro: `grep -nE "BeamParams" src/elements/rf_cavity.jl src/tasks/strongstrong/interface.jl`
prints exactly the seven lines above; `sed -n '152p' docs/design/machine_description_followups.md`
prints the `reference = lattice.reference` spelling.

### LEAD S4-4 [Minor, confidence med (unmeasured), pre-existing and out of hypothesis] src/tasks/Tasks.jl:1165
Claim: The `_strong_beam_factors` docstring says the factors are "an isbits
named tuple", which they are not.
Mechanism: The tuple holds `backend=BTAG` (a `DataType`) on both trees and,
since 4B-3, `reference_spelling::Symbol` (`Tasks.jl:1169-1172`); neither
`Symbol` nor `DataType` is a bits type, so `isbits` of the tuple is `false`.
The claim is not load-bearing (the compile cache compares the tuple with
`isequal`, which the docstring also says), and the old tuple's `backend` field
already broke it; stage 4 rewrote the sentence and added the second non-bits
field without noticing.
Repro (bare Julia, no project, no Octopus; the launch was denied in phase 1 and
is queued): `julia --startup-file=no -e 'println(isbits((reference_spelling=:flat, backend=Float64)))'`
prints `false`.

## Areas checked and found sound

Each item names what was compared or read; none is an absence of complaints.

1. **Every solver scale and loss formula reads the derived scalars with its
   arithmetic verbatim.** Compared on `b3d8aa5` against `893ec87` by `sed`
   beside `git show`: `_strong_strong_kbb1`/`_kbb2` (`slicing.jl:125-139`:
   `p1.charge * p2.charge * p1.r0 * p2.npart * p1.mc2 / p1.E0` and its mirror,
   the `E0` refusal text unchanged), `_strong_strong_luminosity_scales`
   (`:159-168`, `p1.npart * p2.npart / slices1.total`), `_pic_luminosity_scale`
   (`pic_cpu.jl:973-980`), `_spectral_luminosity_scale` (`spectral.jl:321-324`),
   `_strong_beam_factors` (`Tasks.jl:1168-1173`, `Float64(T(x))` kept),
   `_check_derived_kick` (`interface.jl:3520-3552`), the initialization
   observation (`Contracts.jl:695`), `_derived_strong_beam_scales`
   (`strong_beam.jl:360-382`). The only textual change in each is `beam.params`
   to `_beam_scalars(beam)` and `reference !== nothing`/`has_reference` to the
   spelling; the `kbb`/`klum` products in `T` are byte-identical.
2. **The derived scalars equal the old stored record for every input class
   the old funnel accepted.** Old `_beam_params` (`893ec87` `Beam.jl:1348-1396`)
   stored `T(charge), T(mc2), T(E0), T(_reference_r0(Float64(mc2))), T(npart)`;
   new `_beam_scalars` (`Beam.jl:696-701`) returns `T(r.charge), T(r.mc2),
   T(r.E0), T(r.r0), T(npart)` with `r` built by `ReferenceParticle(; charge,
   mc2, E0)` (`reference.jl:132-155`: `Float64(charge)`, `Float64(mc2)`,
   `Float64(E0)`, `r0 = _reference_r0(m)`). For `Float64`, `Float32` and
   integer inputs below 2^53 the extra `Float64` step is exact, so the two agree
   bit for bit; the flat `r0` passed through `Float64(mc2)` on both trees. The
   one class that could differ (a `BigFloat` or other wider input, double
   rounded) is outside every census record (amendment 24) and every fixture.
3. **The Float32 witness's anti-vacuity arm is real.** V2 (`beam_reference.jl:260-288`)
   pins `k1 === -9.0078944f-10`, re-forms the product in `Float32` in the
   consumer's operand order, and asserts that the same product over
   `ref_p.E0` is a `Float64` unequal to `k1`; the worker's injected run
   (`stage4/inject_e0.log`, lines 5-43) shows all four assertions red with
   `-9.007894620028409e-10 === -9.0078944f-10` evaluated, and
   `stage4/v2_values_4b2.log` carries the pinned bits (`0xb0779b6c`,
   `0xb22a3995`, `0x61206d2d`) measured on the 4B-2 tree. The allocation pin V3
   (`:290-303`) measures behind a function barrier after a warm call; the
   injected boxed copy read `192 == 0` and `32 == 0` (`inject_alloc.log`).
4. **The admission rule per spelling, both families.** Strong-strong:
   `_check_derived_kick` (`interface.jl:3520-3552`) refuses a defaulted `npart`
   for `source.reference_spelling === :reference` and warns (`maxlog = 1`, keyed
   on task and beam) otherwise; a coordinate-only source never reaches that
   branch because the loop at `:3524-3533` refuses its zero `charge` first.
   Weak-strong: `_derived_strong_beam_scales` (`strong_beam.jl:367-379`) reads
   `factors.reference_spelling`, and a coordinate-only tracked beam is refused at
   `factors.charge` (`:360-365`). The kicked beam's `mc2`/`r0`/`charge` branch
   (`:3524-3526`) is unreachable: the preflight calls `_strong_strong_kbb1`/`_kbb2`
   before `_check_derived_kick` (`interface.jl:3494-3499`), so a coordinate-only
   kicked beam dies at `E0` ("beam1 E0 must be finite and nonzero"), and a
   reference-built one has `mc2 > 0`, `r0 > 0`, `charge != 0` by the record's
   constructor; amendment 25 keeps it as a defensive branch. R7
   (`beam_reference.jl:220-258`) executes flat-warned, reference-refused and
   none-refused on both families; the worker's injected admission run
   (`inject_admission.log`) shows the two flat cases red.
5. **A partial or invalid flat set is refused before any effect on every
   constructor.** `_beam_physics` runs at `Beam.jl:1148` (Gaussian) before
   `_prepare_beam_initialization` at `:1164` (the policy activation and the
   multi-process context) and before `_standard_gaussian_rep` claims a stream
   (`:1172`); at `:1397` before `:1398` (uniform) and `:1412` before `:1413`
   (grid); the adopting constructor (`:747-757`) has no effect to precede. Every
   line before `:1148` in `_initialize_beam` (`:1086-1147`) is a check or a
   default. The test (`beam_reference.jl:183-218`) pins the counter, the claim
   registry and a counting policy on all four constructors.
6. **The `.params` view.** `Base.getproperty` routes only `:params`
   (`Beam.jl:664`), `propertynames` omits it (`:665`), `_deprecated(:Beam_params)`
   warns once per process under `_id = :deprecated_Beam_params` and returns
   silently under `_SILENCE_DEPRECATIONS` (`Knowledge.jl:1888-1894`); the 13
   `\.params\b` lines in `src/` are eight element-spec reads in `Knowledge.jl`
   and five docstring or comment mentions in `Beam.jl`, so no runtime path meets
   the warning, and no strict log capture in `test/` can meet it from `src/`.
7. **The bounded, grid, sharded and copy constructors; MPI.** Every path ends
   in `_beam_record` with `n_global = length(rep)` of the whole beam before
   `_shard_initialized_beam` cuts this rank's range through `_beam_with_rep`
   (`Beam.jl:1029-1031`), which carries `reference`, `npart`, `npart_given`,
   `n_global` and `reference_spelling` (`:720-724`); the contracts' CPU and CUDA
   copies and `_wsl_clone_cpu_beam` go through the same function
   (`Contracts.jl:2116-2123, 2919-2922`), where the old positional copy dropped
   the reference and set `npart_given = true`. The MPI extension reads no beam
   field (grep: 0 hits). The contracts' beams all give `npart` with the flat
   triple (`Contracts.jl:2093, 2097, 2975, 2979, 3142, 3146`), so the carried
   `npart_given` cannot change their admission.
8. **The saved-data codec.** `_encode_saved_reference` writes `charge`, `mc2`,
   the typed key, the energy by the lattice codec's value rules and the roots the
   knobs sit under, refusing a knob under no declared root
   (`saved_data.jl:258-298`); `_decode_saved_reference` checks the required keys
   and refuses extras (`:172-175`), the key set, the energy class, the recorded
   roots against the expression and against the machine's declared roots
   (`:300-345`), then rebuilds through `ReferenceParticle(; ...)` so the record's
   own refusals run; the roots reach both sides through the scoped
   `_SAVED_DATA_KNOB_ROOTS` set by `_encode_machine_data` and
   `_decode_machine_data(doc, tables, roots)` (`:356-371`), whose one caller passes
   the machine's and the decoded lattices' roots (`toml.jl:477`) after the file's
   knobs are declared (`:455`). The two concrete record types are named literally
   (`:23-27`); a `Dict{Symbol,ReferenceParticle{Float64}}` round-trips
   (`beam_reference.jl:347`). `register_machine_data_type!` refuses a codec over
   the record (`:52-54`).
9. **Snapshot format 3 and the migration.** The writer emits `format = 3`
   (`toml.jl:1988`, `files.jl:226`) and a lattice table without `reference`
   (`:1710-1730`); the readers take 1, 2 and 3 (`:423`), `[data]` needs 2 or 3
   (`:434`), includes need an entry file of 2 or 3 (`files.jl:94`). A lattice
   table's `reference` is handled before the lattice decoder sees it
   (`:464-474`): format 3 refused by name pointing at `[data] design_references`
   (`:1672-1677`); formats 1 and 2 refused unless `migrate_references = true`,
   the refusal naming the keyword and the three readers that take it
   (`:1678-1685`, each a valid call); migrated, decoded by `_toml_decode_reference`
   with every refusal of the record, its knobs checked under the carrying
   lattice's roots (`:1696-1707`), placed at `data[:design_references][:NAME]`,
   a file already saving `design_references` refused rather than merged
   (`:480-486`); the receipt gains `migrated_references` (`:493`). The keyword
   reaches `read_machine(path)` through the merged document (`files.jl:137-143`),
   `parse_machine`, `read_machine(out::TaskOutput)` (`RunArtifact.jl:3367-3373`)
   and the multi-file reader (`toml.jl:338-402`). The tracked example snapshots
   are format 3 with `design_references` in `[data]` and no lattice reference
   (grep of every tracked `.toml`); the bundle's eleven parts are tracked under
   the new content-addressed directory.
10. **The removal of `Lattice.reference`.** `_lattice_build_options`
    (`Lattice.jl:229-237`) refuses `reference` by name with both remedies before
    the builder adopts or composes the top line (step 4, `:219-221`); `==`,
    `hash` (`:672-690`), `propertynames` (`:148`) and `show` carry no reference;
    `with_overrides` copies the roots and the numeric type only
    (`overrides.jl:69-70`) and the machine form carries the data (`:85`); the
    `src/` and `ext/` grep for `\.reference\b|:reference\b` finds only the beam's,
    the ramp's, the MAD-X conversion's own `c.reference`/`t.reference`, the
    refusal and docstrings (112 lines read); no lattice-reference read remains in
    `test/`, `examples/`, `validation/` or `profiling/` either (the two `.md`
    mentions are lead S4-3's). The test at `beam_reference.jl:585-611` covers the
    five spellings, `fieldnames`, `propertynames`, `show`, the derived copy,
    equality and hash.
11. **MAD-X.** `MADXTranslation.reference::ReferenceParticle{Float64}`
    (`madx_translate.jl:632-636`); `translate_madx` builds `Lattice(line;
    knob_root)` and `Machine(lattice; data = Dict(:design_references =>
    Dict{Symbol,Any}(Symbol(lattice.name) => reference)))` (`:812-813`); the
    emitted Julia prints the reference, the lattice without the option and the
    machine with `repr(Symbol(lattice.name))` (`:696-723`), which stays valid
    Julia for a sequence name that is not an identifier; the cavities keep
    reading `c.reference` (`:418-428`).
12. **The ramp's guard under amendment 26.** `_check_reference_ramp_run`
    (`ReferenceRamp.jl:410-422`) compares every saved design reference with
    `ramp.reference` by the record's structural `==`, skips a machine that saves
    none, never reads the beam, and leaves the two other run checks untouched
    (`:424-440`). The testset `legacy.jl:40648-40743` executes the refused case
    (another knob under the same species, with the remedy text), the numeric
    saved case, the skip case and the continuation control (a first window
    passes, `knob_value == program[2]`, `task.next_turn[] == 1`, a second window
    passes); a numeric saved reference against the knob-built ramp's is unequal,
    as a numeric lattice reference was. The guard's reach on a selected lattice is
    lead S4-1; a two-lattice machine given whole to a `TrackingTask` is refused
    for its count before the guard (`Machine.jl:258-268`), as before.
13. **`_same_reference`'s bound, re-derived.** With u = eps/2 and exact inputs:
    gamma0 = fl(E0/mc2) carries u; p0c = fl(sqrt(fl(fl(E0-mc2) fl(E0+mc2))))
    carries (u+u+u)/2 + u = 2.5u; brho = fl(p0c / fl(c |q|)) carries 2.5u + u + u
    = 4.5u (u less when |q| is a power of two). Rebuilding E0: from gamma0,
    fl(gamma0 mc2) = u + u = 2u; from p0c, sqrt(p0c^2 + mc2^2) with the input
    error weighted by beta0^2 <= 1 gives (2 x 2.5u + u + u)/2 + u = 4.5u; from
    brho, p = fl(brho c|q|) carries 4.5u + 2u = 6.5u and the p0c rule gives
    (2 x 6.5u + 2u)/2 + u = 8.5u. Two spellings differ by at most 17u. The
    derivation in `test/suite/common.jl:62-84` reaches the same numbers; the test
    `beam_reference.jl:549-579` measures 1.8757u worst and pins the 17u constant;
    `grep -rn _same_reference src/ ext/` is empty, so no runtime path calls it.
14. **Include order and serialized names.** `src/Octopus.jl` includes
    `beam/reference.jl` (line 99), `beam/Beam.jl` (101), then `lattice/Lattice.jl`
    (109) through `lattice/saved_data.jl` (114) after `lattice/toml.jl` (113),
    whose `_TomlContext`, `_toml_encode_value` and `_toml_construct` the codec
    names; `Beam.jl` names `_resolve_knob_param` (`knobs/`, 53) and `_deprecated`
    (`knowledge/`, 39), both earlier. The saved-data type names are the literal
    `ReferenceParticle{Float64}` and `ReferenceParticle{AbstractKnobExpression}`,
    independent of `Main`'s view of the module.
15. **The Beam docstring and the markers.** The constructor docstring has the
    five headings of amendment 22 at `Beam.jl:811, 863, 895, 940, 962`
    ("Reference and population", "Distribution", "Optics and emittance",
    "Policy", "Compatibility"), the record type its own (`:604-633`). Dated
    "superseded in part" markers stand in `docs/design/machine_description.md`
    (19, 182, 399, 477), `machine_description_followups.md` (19, 94, 259, 295),
    `survey_and_reference_channel.md` (20), `docs/theory/reference_ramp.md` (29),
    `rf_cavity_and_reference_energy.md` (16) and `docs/experiences.md` (3207);
    the `AGENTS.md` `src/beam/` and `src/lattice/` bullets (79, 83-91) state the
    new ownership.
16. **The instruments test runtime fields, never versions.**
    `preservation_lattice` drops `reference` when `:reference` is not in
    `fieldnames(Lattice)` (`validation/api_migration_preservation.jl:121`),
    `beam_scalars`/`typed_params` read `b.params` only when `hasfield(typeof(b),
    :params)` (`:196`; `api_migration_ramp_preservation.jl:41`;
    `api_migration_acceleration_baseline.jl:24`), `parity_lattice` likewise
    (`profiling/machine_description_parity.jl:331`). The worker's records I
    inspected agree with the record's text: `compare_4c_vs_4b3.json` holds 42
    `case` entries with 41 `"status": "exact"` and top-level `status`,
    `physics_status`, `configuration_status` all `exact`; `ramp_4c_end_cmp.txt`
    reads "compared 37 files (37 names) ...: EQUAL"; `accel_4c_cmp.txt` "compared 2
    files (2 names) ...: EQUAL"; `only_4c_end_b.log` has 619 `Test Summary` rows,
    165,637 in the first numeric column, "Testing Octopus tests passed" and the
    "4 suite files NOT RUN" banner. The ramp instrument builds its task from a
    tuple (`api_migration_ramp_preservation.jl:61`), so the guard's reference
    branch never ran in it on any tree: no coverage moved there.
17. **What stage 4 leaves to stage 6, and no dependence on it.** The record is
    mutable only in `reference`, whose assignment `setproperty!` refuses by name
    (`Beam.jl:673-680`); nothing in `src/` assigns it (grep); the ramp's legacy
    adapter leaves `beam.reference` at the construction energy while the knob
    moves, as `docs/todo.md:40` records; the three deferred rows exist
    (`docs/todo.md:23-25`: the provenance group, the explicit-reference analysis
    entry, the stronger ramp guard). No stage-4 path reads a field or group that
    stage 6 is to add.
18. **No identity comparison of beams depends on the record's mutability.**
    The `==`/`===` hits involving a `beam` name in `src/` and `test/`
    (`RunArtifact.jl:1888`, `artifact_observers.jl:1983`, `legacy.jl:29772`)
    compare beam indices or a shard range, not `Beam` objects; no `IdDict` or
    `objectid` keys on a beam in `src/`.

## Unverified routes (and why)

- Everything that needs a Julia process loading Octopus: phase 1 was
  source-only while the pair's lane ran. The V2, V3, R7 numbers, the codec and
  migration round trips, the ramp guard's refusals and lead S4-1's `B`/`C` are
  predicted from the source and the worker's logs, not measured by this review.
- `read_machine(out::TaskOutput; migrate_references = true)` on a run artifact
  that really embeds a pre-4C snapshot has never run (the record says so). Two
  such fixtures exist under the git-ignored result tree: `result/api_migration_2026_12_01/stage4/pres_4a/ws_derived_Float32_artifact_rank0.h5`
  (written on `40f3ed7`) and `result/api_migration_2026_12_01/baseline_cpu4/ws_derived_Float32_artifact_rank0.h5`
  (stage 0's tree); `strings -n 6` shows each embeds `format = 1`,
  `[lattices.ring1]` and `reference = { charge = 1.0, mc2 = 9.3827208943e8, E0 = 2.75e11 }`.
  Queued as Q1.
- `test/mpi_seam_check.jl:313` (`Octopus._beam_scalars(shard).npart == expected_population`)
  executes only inside the lane-gated testset `legacy.jl:31342-32441`, which the
  fast lane skips; it runs in the full gate owed before the push, or by hand
  (Q7).
- The CUDA and MPI arms of the preservation instrument, the ramp instrument's
  CUDA arm and the `mode=performance` allocation arm were not run by the worker
  and cannot be run in phase 1; ruling 23 records rather than judges the CUDA arm
  until stage 7. The CUDA testsets of `beam_reference.jl` (`:55-61, 81-88`) ran
  in the worker's `only=` runs on this host's device.
- The mixed container `Dict(:A => numeric_ref, :B => knob_ref)` infers the
  value type `ReferenceParticle` (a `UnionAll`), which `_saved_type_name`
  (`saved_data.jl:73-81`) refuses with "needs a registered machine-data codec (or
  use an Any container)": argued from source, not run; the remedy texts and every
  documented example spell `Dict{Symbol,Any}` or a single entry, so the refusal
  is reachable only by a user mixing the two forms in a typed `Dict`.
- The emitted MAD-X Julia executing end to end was verified by the worker's
  `only=madx_*` run (`only_4c3_madx.log`), which this review did not re-run.
- The fast lane's own verdict on `b3d8aa5` was still pending when this report
  was written.

## Phase-2 queue (after "Julia is free"; one process at a time, `ps` first)

| # | Reproduction (command) | Expected |
|---|---|---|
| Q1 | `julia --project=. -e 'using Octopus; for p in ("result/api_migration_2026_12_01/stage4/pres_4a/ws_derived_Float32_artifact_rank0.h5", "result/api_migration_2026_12_01/baseline_cpu4/ws_derived_Float32_artifact_rank0.h5"); out = TaskOutput(p); m = try read_machine(out); "ACCEPTED" catch e; sprint(showerror, e) end; println("refused: ", occursin("migrate_references = true", m), " ", occursin("(format 1)", m)); mm, r = read_machine(out; migrate_references=true, receipt=true); println(r.migrated_references, " ", r.format, " ", mm.data[:design_references][:ring1] == ReferenceParticle(; charge=1.0, mc2=9.3827208943e8, E0=2.75e11), " ", startswith(machine_toml(mm), "format = 3\n")); end'` | `refused: true true`, then `["ring1"] 1 true true`, for both files |
| Q2 | the S4-1 script above, one session | `A` refused with `is not the design reference saved for lattice "q1m"`; `B` and `C` `ACCEPTED` (the lead) |
| Q3 | `julia --startup-file=no -e 'println(isbits((reference_spelling=:flat, backend=Float64)))'` (bare) | `false` (S4-4) |
| Q4 | `julia --project=. test/run_extracted_testsets.jl` on the three `beam_reference.jl` titles "the Float32 witness ...", "the derived scalars allocate nothing ...", "the derived-scale admission keeps its outcome per spelling ..." (prelude `result/api_migration_2026_12_01/stage4/prelude_logging.jl` if the runner needs `Logging`) | 6/6, 6/6, 6/6, 0 failed blocks; and in the same process `Octopus._strong_strong_kbb1(GaussianPoissonSolver{Float32}(), p, e) === -9.0078944f-10` for the V2 beams |
| Q5 | `julia --project=. --threads=4 validation/api_migration_acceleration_baseline.jl` into a scratch `out=`, then the worker's comparator (`/tmp/claude-320114/api_migration/compare_toml_dirs.py`, S4-2) against `result/api_migration_2026_12_01/acceleration/` ignoring `driver_sha256` | "compared 2 files (2 names) ...: EQUAL" |
| Q6 | `julia --project=. --threads=1 validation/api_migration_ramp_preservation.jl backend=cpu out=<scratch>` then the comparator against `ramp_cpu_complete/` ignoring `seconds`, `bytes`, `driver_sha256`, `out` | "compared 37 files (37 names) ...: EQUAL" |
| Q7 (optional, needs the launcher) | `mpiexec -n 2 julia --project=. test/mpi_seam_check.jl` with MPICH_jll's `mpiexec`, as the file header says | exit 0; the per-rank `MPI-` lines; `legacy.jl:31342`'s testset is the suite's form |
| Q8 | in Q2's session: `execute!(sstask(), none_beam, partner; turns=1)` with a coordinate-only beam 1 (the R7 fixture's `mk(rid)` as beam 1) | refused with `beam1 E0 must be finite and nonzero` (the kicked zero branch unreachable, item 4) |

## Phase 2 results

The coordinator opened the Julia window after the pair's fast lane exited
green on this tree (637 summaries, 163,264 passes, 0 failures, 19 `LANE SKIP`,
18:37:20Z) and the stage-3 reviewer's window closed. Every run below was alone
on the host: an executable-level check (`ps -eo pid,stat,comm`, non-zombie
`julia` or `mpiexec`) printed `0` before each launch. Tree: `b3d8aa5` plus the
two review reports and the README index entries; no runtime, test, validation
or profiling file changed. Scratch (git-ignored, outside the tree):
`/tmp/claude-320114/api_migration/stage4_review/` holds the probe script
`phase2_q128.jl` (Q1, Q2, Q8 and the direct part of Q4 in one process, each
item in its own try/catch) and the logs `q3_bare.log`, `q128.log`,
`q4_extracted.log`, `q5_accel.log`, `q6_ramp.log`, `q7_mpi.log`, with the
outputs `q5_accel/`, `q6_ramp/`, `q7_receipts/`.

| # | Expected | Measured | Wall |
|---|---|---|---|
| Q1 | both pre-4C artifacts refused without the keyword, naming `migrate_references = true` and `(format 1)`; with it `migrated_references == ["ring1"]`, format 1, `data[:design_references][:ring1] == ReferenceParticle(; charge=1.0, mc2=9.3827208943e8, E0=2.75e11)`, written back as format 3 | as expected on BOTH files (`stage4/pres_4a/ws_derived_Float32_artifact_rank0.h5`, written on `40f3ed7`; `baseline_cpu4/ws_derived_Float32_artifact_rank0.h5`, stage 0's tree). Embedded text: first line `format = 1`, lattice line `reference = { charge = 1.0, mc2 = 9.3827208943e8, E0 = 2.75e11 }`. Without the keyword `read_machine(out)` threw, verbatim: `ArgumentError: machine snapshot: at lattices.ring1.reference: the lattice table [lattices.ring1] carries a `reference`, written before API migration stage 4C (format 1): a lattice no longer carries a reference; the beam does, and a design reference is saved data. Read the file with `migrate_references = true` (read_machine(path; migrate_references = true), parse_machine(text; migrate_references = true), or read_machine(out::TaskOutput; migrate_references = true) for a run artifact): it moves each lattice's reference, unchanged (its typed energy key and value, a knob expression as a tree), to machine.data[:design_references][:ring1], and write_machine then writes format 3 with it in [data]. Nothing is migrated silently`. With it: `migrated_references=["ring1"] format=1 ref==expected=true`, `ref = ReferenceParticle(charge = 1.0, mc2 = 9.3827208943e8 eV, E0 = 2.75e11 eV)`, `keys(data)=[:design_references]`, `lattices=("ring1",)`; `machine_toml` of the result starts `format = 3`, holds no `reference =` line, and `parse_machine` of it `==` the migrated machine | 49.7 s for the whole script (Q1, Q2, Q8, Q4-direct; exit 0) |
| Q2 | A refused (`is not the design reference saved for lattice "q1m"`); B (`TrackingTask(m1[:q1m])`) and C (`TrackingTask(read_lattice(p))`) `ACCEPTED` | A: `ArgumentError: the ReferenceRamp's reference is not the design reference saved for lattice "q1m": the ramp assigns E0 = q1.E0 (charge 1.0, mc2 9.3827208943e8 eV), the machine saves E0 = q1o.E0 (charge 1.0, mc2 9.3827208943e8 eV) (data[:design_references][:q1m]). Build the ramp with reference = the design reference saved for lattice q1m, so one knob is the reference of both.`; B: `"ACCEPTED"`, knob `q1.E0` afterwards `2.6e9` (the window RAN and stepped the program); C: `read_lattice` returned a `Lattice`, `read_machine(p).data` held `[:design_references]` (left behind), then `"ACCEPTED"`, knob `2.6e9` | in the 49.7 s above |
| Q3 | `false` | bare Julia (`--startup-file=no`, no project): `isbits((reference_spelling=:flat, backend=Float64)) = false` (control `isbits((a=1.0, b=true)) = true`); in the Octopus process `isbits(_strong_beam_factors(p)) = false` | 0.40 s |
| Q4 | the three `beam_reference.jl` testsets 6/6, 6/6, 6/6; `k1 === -9.0078944f-10` | extracted (`test/run_extracted_testsets.jl`, prelude `using Logging`): "the derived-scale admission ..." 6/6 (28.5 s), "the Float32 witness ..." 6/6 (1.8 s), "the derived scalars allocate nothing ..." 6/6 (0.5 s), `failed blocks: 0`, exit 0. A first attempt aborted in 8.6 s on my own line (the runner resolves `OCTOPUS_EXTRACT_PRELUDE` relative to `test/`; given an absolute path it ran), repaired once and rerun once. Direct, in the Q1 process: `k1 = -9.0078944e-10` (`Float32`, bits `0xb0779b6c`) `=== -9.0078944f-10` true, `k2 === -9.908395f-9` true, factors `E0 = 2.75000000512e11 === 275000000512.0` true, spelling `:reference`, `@allocated _beam_scalars(p)` after a warm call `0` bytes | 38.7 s (the rerun) |
| Q5 | "compared 2 files (2 names), ignored keys ['driver_sha256']: EQUAL" | `ACCELERATION-BASELINE COMPLETE` (`ws_ratio=1.04 ss_ratio=1.04 repeated_ss_accepted=true` for Float32 and Float64); comparator against `result/api_migration_2026_12_01/acceleration/`: `compared 2 files (2 names), ignored keys ['driver_sha256']: EQUAL`, exit 0 | 48.7 s (`--threads=4`) |
| Q6 | "compared 37 files (37 names), ignored keys ['bytes', 'driver_sha256', 'out', 'seconds']: EQUAL" | `API-RAMP-PRESERVATION COMPLETE`; comparator against `ramp_cpu_complete/`: `compared 37 files (37 names), ignored keys ['bytes', 'driver_sha256', 'out', 'seconds']: EQUAL`, exit 0 | 58.0 s (`--threads=1`, the record's process shape) |
| Q7 | exit 0 and the `MPI-` receipts; the block holding `test/mpi_seam_check.jl:313` executed | `/cfs/ad/dxu/.julia/packages/MPI/iGOlM/bin/mpiexecjl --project=/tmp/octopus_api_mpi_env -n 2 julia --project=/tmp/octopus_api_mpi_env --threads=4 test/mpi_seam_check.jl` with `OCTOPUS_MPI_RECEIPT_DIR` set (the stage-0 environment resolved; its Manifest dev-paths Octopus to this tree, so it precompiled Octopus, 29.8 s and 35.9 s, and `OctopusMPIExt`, 6.4 s and 7.2 s, first): exit 0; `rank_0.txt` 227 lines (225 `MPI-`), `rank_1.txt` 95 lines (93 `MPI-`); `MPI-BOUNDINIT rank=0 nranks=2 cases=6 OK` and `MPI-BOUNDINIT rank=1 nranks=2 cases=6 OK`, the receipt of the block whose line 313 reads `_beam_scalars(shard).npart` (a `fail` there exits non-zero and prints no `OK`); no `FAIL` or `ERROR` in the receipts or the launcher log, whose only warnings are the known counter-RNG claim of `rng_id 2` | 215.3 s (about 79 s of it the environment's precompile) |
| Q8 | `beam1 E0 must be finite and nonzero` | `ArgumentError: beam1 E0 must be finite and nonzero when kbb1 is not specified; got 0.0` for a coordinate-only beam 1 against a reference-built beam 2 | in the 49.7 s above |

What the numbers confirm or refute:

- **S4-1 CONFIRMED by measurement (Q2).** The one-lattice machine refuses the
  mismatched ramp (A), while the same lattice selected by `machine[:q1m]` (B)
  and by `read_lattice` (C) runs the ramp unguarded: the knob stepped from
  `2.5e9` to `2.6e9`, the window executed. Severity stays Moderate.
- **S4-4 CONFIRMED (Q3, and in-process in Q4-direct):** the factors tuple is
  not isbits. Minor, as stated.
- **S4-2 and S4-3** are listing facts measured in phase 1 (`ls`, `grep`);
  nothing in phase 2 bears on them and nothing refutes them.
- **Clean items 3, 4 and 16 reproduced:** the Float32 witness's pinned bits
  and the zero-allocation scalars (Q4), the kicked beam's unreachable zero
  branch (Q8), the acceleration and ramp instruments EQUAL to stage 0's
  records on this tree (Q5, Q6).
- **Two gaps the worker's record names are closed clean:** the migration on a
  real pre-4C run artifact (Q1, two artifacts from two trees) and the moved
  MPI read (Q7). Neither produced a lead.

Nothing was launched after Q7.

## Dispositions (coordinator)

Written by the coordinator (claude-fable-5-1, effort max) on 2026-12-02 after
phase 2, before the pair's correction batch. "FIX" items go to the pair's
correction batch (a fresh `octopus-api-early`), each with a red control taken
from the phase-2 measurement and a green shown extracted and in the pair's
final fast lane; the batch's outcome is recorded in the pair's history record,
not here (this record is frozen once the pair's closing commit lands).

| Lead / item | Disposition |
|---|---|
| S4-1 (Moderate, measured Q2: routes B and C "ACCEPTED" with the knob stepped, route A refused) | FIX: (a) the ramp's run check warns once per process when the task has a lattice (a `Lattice` or `Machine` input) but no saved design reference to compare, naming the skipped check and the data-preserving route; a tuple task, which never had the check, stays silent; (b) the two-lattice refusal's remedy and the `getindex`/`read_lattice` docstrings say that selecting a lattice drops the machine's saved data and name `Machine(m[:NAME]; data = m.data)` for a ramp task; (c) tests: routes B and C warn (red control = Q2's silent "ACCEPTED"), the data-preserving route refuses the wrong knob and passes the right one, the tuple route stays silent, a continued window still passes. |
| S4-2 (Minor) | FIX: the generators behind the record's numbers (the snapshot regenerate and compare scripts, the sigma capture scans, the fixture probe comparer) land in the pair's evidence directory beside their outputs, each named in its README. |
| S4-3 (Minor) | FIX: the seven docstring and help strings name the beam's reference (and a design reference as saved data) instead of `BeamParams`; a "superseded in part" marker beside docs/design/machine_description_followups.md:152. |
| S4-4 (Minor, measured Q3) | FIX the docstring word (the tuple holds a Symbol and a Type; it is not isbits). |
| Q1 (the migration of two real pre-4C artifacts), Q4 (V2/V3/R7 re-run, the Float32 witness bits), Q5 (acceleration EQUAL), Q6 (ramp EQUAL), Q7 (the two-rank seam check: the moved read executed, BOUNDINIT OK on both ranks), Q8 (the kicked zero branch unreachable) | Recorded as measured, clean; Q1 and Q7 close two items of the stage-4 "not verified" list, which the pair's record states as verified by this review. |
| Unverified after phase 2: the CUDA and MPI instrument arms, the allocation arm, the examples' suite testset, the full gate | Carried in the pair's record to the campaign's full gate (ruling 23 for the CUDA arm). |

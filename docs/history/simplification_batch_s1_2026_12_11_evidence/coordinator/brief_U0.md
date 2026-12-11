# Unit U0 brief: the census of the rounding simplification batch (2026-12-11)

You are unit **U0** of the Octopus session that runs the first session of the **rounding policy's simplification
batch** (`docs/design/rounding_simplification.md`, the note, approved by the owner today with every default of its
section 12). Octopus is a Julia accelerator-physics package (the root of your worktree). Read `AGENTS.md` first, then
this brief, then the note **whole** (892 lines; sections 1, 2, 4, 5, 6 and 11 are your specification). You MEASURE:
you write probe scripts and run them; you change nothing under `src/`, `test/`, `validation/`, `profiling/`,
`examples/`, and nothing in the ledger (`docs/todo.md`, `docs/history/todo_ledger_archive.md`, `docs/experiences.md`,
`docs/HANDOFF.md`). Your report decides the batch's rules: unit U1 (next session) writes the reader, the declared
classes and the instance table from it, and unit U2 (this session) builds the 256-bit routes in `src/`.

Your unit row (the note, section 11): "the census, measure-only: the triage (full, both precisions, CUDA) on UF's tree
with the new instance rows and unit M's seams installed as probes (`M/m_common.jl`), G, X and the untouched check on
every instance in today's metric and the new; the survival threshold on FX1's grids, both directions (section 6.3);
the per-pass rule's need on its grid (section 5)". Done when you deliver: "the declared list with its bounds at every
turn count up to its turns and the coordinates each bounds, the rows the row rule keeps, the no-route list, the
instance table's turns, the verdicts the metric moves, the untouched check's reds, the survival threshold, k, the
costs; a report".

## Setup (first)

- Your worktree was created at `origin/main`. Bring it to the batch's base: `git merge --ff-only 65d772b` (local
  `main`: unit UF's faces b0 + kn[1] integrated). Check `git rev-parse HEAD`. Every number you report is on this tree.
- Every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U0`
  (a depot of its own; never plain `julia`). CPU: NUMA node 0, where the GPU is: `numactl --cpunodebind=0 --membind=0
  <wrapper> --project=. --threads=16 ...` (node 1 belongs to unit U6, which runs in parallel with you on the CPU only).
- The GPU (RTX 4500 Ada) is yours alone for this unit. Timings: pinned, the GPU otherwise idle, stated as such.
- Scratch: `/tmp/claude-octopus-sb1/U0/` for probes (`probes/`) and small outputs; `/tmp` is small (3.8 GB free), so
  bulk outputs (TSVs, `.jls` records, logs over a few MB) go to
  `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0/` (git-ignored, NFS). Each output
  file starts with the command that made it. Write files with the Write tool where you can: a Bash heredoc whose text
  contains the letters g-i-t (even inside `digits`, `longitudinal`) can be refused by the worktree guard.

## The instruments that exist (reuse; do not rebuild)

- `validation/rounding_triage.jl` (read its header, lines 1-200: T1 to T4, envT/envX, categories, `OCTOPUS_TRIAGE_*`;
  its last full run: `docs/history/rounding_triage_2026_12_08_evidence/`, tree `26f55db`).
- The note's evidence, `docs/history/simplification_note_2026_12_11_evidence/probes/` (`M/`, `N/`, `R/`), cited in the
  note as `M/<file>` etc.: unit M's seams for the 256-bit routes (`M/m_common.jl`: the strong beam's three seams with
  `w_big`, the draw seam, the turn-table seam; `M/m3_runtime_rows.jl`, `M/m3_particle_tunes.jl`), the census of today's
  classes (`N/census_634d7d3.jl`), the element-boundary scale (`N/line_scale.jl`; the reviewer's
  `R/r2_element_scale.jl`, `R/r2_singles_steady.jl`, `R/r2_nearround_steady.jl`), R2-14's twins (`N/preexisting.jl`,
  `N/twins_join.py`), the margins (`N/margins.jl`), the strong beams across eta (`R/r_strong_eta_scan.jl`,
  `R/r_strong_unchosen.jl`), the metric witnesses (`R/r_metric_witnesses.jl`), case L (`M/m4_case_l.jl`,
  `R/r_caseL_unchosen.jl`), the gate cost (`M/m5_gate_cost.jl`).
- Plan step 9d's evidence, `docs/history/designs_at_compile_2026_12_10_evidence/probes/`: fix unit FX1's grids
  (`FX1/probes/survgrid.jl`, `lib.jl`, `rows.jl`, `ccgrid.jl`), the reviewers' `R2/probes/edgecc.jl` (`SET=twins`).

## What to measure (each result a table with its numbers, the probe and the output that made it)

**C1. The census proper** (the note's sections 1, 2, 4.1): the triage's full mode, both precisions, CPU and CUDA, on
this tree, with unit M's seams installed by your probe (so every instance has a 256-bit reference; the widening
through T: every stored parameter rounded through T, then widened, the Float32 reference built from the Float32
instance's parameters, as unit M's Float32 reference did and the note's question 11 decided) and with the instance
rows the note adds (section 2's "added" list: R2-14's `:exact` twins, the strong long magnets at one pass, the faces'
twins with b0 and kn[1], the strong beams across eta (0.005, 0.02, 0.05, 0.1, 0.2, an elliptic beam at 0.8, a flat
one), case L at 8 and 32 cells (CPU arm only), the Float32 drift-kick dipole off h, the fingerprint's
`sbend_misaligned` point, the triage's 22 backlog rows, the 15 frozen-point kinds' registry examples, the two lens
rows). For every instance-precision, at 1 and its turns (3 unless stated; every turn count up to the turns for the B
items), both metrics: TODAY's (ulps of the scale at the turn read) and the NEW one (the element-boundary scale of the
note's section 1: the largest |c| of the 256-bit reference at the input and at every element exit up to turn t,
recorded inside the reference's own run; for a single element its turn ends): each arm's distance from exact d_c,
envX_c, envT_c, CPU-CUDA cc_c, G's verdict (cc_c <= 32 max(envT_c, 1)), X's verdict (d_c <= C_A(P) max(envX_c, 1),
C_A(P) = max(64, 16 sqrt(P)), P = element specs x turns), the category (A, B, C at envX > 1024, D, E, F), and the
untouched check (a coordinate the 256-bit reference returns bitwise equal to its widened input for every particle alive
at a judged turn must come back bitwise equal on each arm). Use N = 2000 for the table (the gate's count), and re-read
at N = 400 (the suite's) every instance within a factor 2 of a bound. From it deliver:
- **the declared list**: each B regime that remains in the new metric, with its guard quantity and value (the kernel's
  own quantity), an inside and an outside instance, the coordinates it bounds, its CPU-CUDA and exact bounds per
  precision as the note's `DeclaredClass` rule computes them (the worst at every turn count up to its turns, x 4,
  rounded up to a power of 2; `nothing` where G or X judges that precision), its turns, its todo row(s), its witness
  (one inside instance per declaration and precision, still beyond C_A(P) max(envX, 1) on a bounded coordinate);
  start from the note's section 4.1 table and say for each of its rows: still B, now A, or C;
- **the rows the row rule keeps** (section 2: an inside row where an edge's outside row reads within a factor 2 of its
  bound; a declared class's inside and outside rows; the rest collapse): a list of today's 194 rows per precision with
  keep / collapse and the reason, and the edges that survive;
- **the no-route list**: every instance with no 256-bit route even with the seams (expected none), with the error;
  every reference that fails the triage's three verifications (leaf, nudge, 512-bit), with the leaf named;
- **the verdicts the metric moves**: every instance-precision whose category differs between the two metrics;
- **the untouched check's reds**: every instance-precision and coordinate where an arm moves a coordinate the exact map
  leaves alone, with its size;
- **G's failures** at 1 and the turns (instance, coordinate, cc/max(envT,1)).

**C2. R2-14** (the note's section 6.1; question 9 decided: unit U5 works on R2-14 only if you find a B): all 35 of its
instance-precisions (`N/twins_join.out` lists them; rebuild them with `N/preexisting.jl`'s PART=twins), at 1, 2 and 3
turns, both metrics, both arms (the CUDA arm's own distance from exact was never run), with envX. Verdict per instance;
the summary line U5 needs: "R2-14: k of 35 B in the new metric" with the worst.

**C3. k, the per-pass rule** (the note's section 5): the need k = max over coordinates of d_c / (sqrt(P) max(envX_c, 1))
in the element-boundary scale, on the grid: case L at 8, 16, 32 cells, orders 2 and 4, nst 1, 2, 4, 8, at 1, 3, 10 and
20 turns, both precisions (Float32 against the Float32-parameter reference), CPU arm (the CUDA arm on the 8-cell lines
only); the DBA+sext cell repeated 16 times (`R/r2_element_scale.jl`); the six lattice cells; the lens rows. The worst
need per precision and its trend with the turns; the k you recommend with its margin; whether 64 must stay the floor.

**C4. The survival check** (section 6.3): `_lattice_survives(op, turns)` as the note defines it (five probes: on axis
and x = +-1e-4, y = +-8e-5; through the element's own `track_particle`; the largest |px|, |py|, |h x|, |h y| over the
passes, Inf when lost), its threshold measured on FX1's grids (orders 2 and 4) in both directions with the `:exact` twin
as control: for each candidate threshold, the instances it calls alive that lose particles of the point's beam within
their turns, and the instances it calls dead whose beam lives. Recommend the threshold. Then the instance table's turns:
the largest turn count up to 3 at which each instance survives (the strong long magnets of section 6.2 expected at 1).

**C5. The pre-existing items' other numbers:** the Float32 drift-kick dipole off h (section 6.4) on the device; the
margins of section 6.4 at 1 and 2 turns; the drift-kick regimes (orders 2 and 4) under X in the new metric (are they B:
then their edges survive as guards); the patch beyond 0.1 rad at 100 turns (the one A point outside G in the triage
besides the strong beams, 385 x / 76.5 x envT; the note's section 12); the faces' twins after UF (expected A).

**C6. The costs** (section 10), pinned, the GPU idle: per instance-precision at N = 400 and N = 2000, the 256-bit run,
envX's eight runs, envT's eight runs, the CPU and CUDA arms, and each one's first compile (the 256-bit compile per
instance and process, the CUDA compile per kernel shape); the lazy totals per precision (envT only where cc > 32, envX
only where d > C_A(P), no envelope on a declared instance but its witness's); the ten costliest. State what the strong
beams cost with unit M's `w_big` and say where a faster 256-bit w(z) would matter (U2 builds one).

Priorities if time runs short: C1 and C2 are required (C2 first: it is small and decides a unit); then C3 and C4; C5
and C6 may end partial, with what ran named. Stop and report after about five hours of work in any case.

## Rules

- `docs/experiences.md`, the simplification note's lessons (from "A 256-bit reference built from the wider literal" on)
  and "A 256-bit reference is as exact as the series inside the kernel", "An envelope taken in the kernel's own
  precision measures the kernel too", "A comparison between backends is blind to an error they share", "A regime's bound
  is read from a grid of the regime, below the first dead instance" (survival first: a dead beam is not a rounding
  result), "A census is a snapshot of one tree", "A triage judges only the instances it runs", "A test's cost includes
  its first compile".
- Every number names its probe, output file, tree, precision, particle count and turn count. State every tolerance and
  floor with its cause. Report what did NOT run. A defect found on the way is reported with a reproduction, not fixed.
- No timing claim from an unpinned or GPU-shared run.

## Commit and report

- Commit on your branch (one commit, `git commit -F <file>`, subject `docs(history): the rounding simplification
  census ...` lower case, body naming the tree, what was measured and "measure-only; no gate ran", last line
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`): your probes and their small text outputs under
  `docs/history/simplification_batch_s1_2026_12_11_evidence/U0/` (no file over ~500 kB; bulk stays in `result/`; the
  coordinator writes the directory's README).
- Your FINAL MESSAGE is the report (the coordinator saves it; also write it to `/tmp/claude-octopus-sb1/U0/report.md`
  if the harness lets you): the branch and commit; C1 to C6 each with its tables and the deliverables listed above,
  the files that made them, what did not run, and anything that surprised you.

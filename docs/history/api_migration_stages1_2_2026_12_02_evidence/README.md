# Evidence of API migration stages 1+2: the stage-2 census and the M5 sweep logs

The numbers behind two claims of the pair's record
([`../api_migration_stages1_2_2026_12_02.md`](../api_migration_stages1_2_2026_12_02.md)),
committed beside it because the session's scratch copies lived under `/tmp`
(stage-2 review lead W8-1): the dynamic census that sized coordinator ruling 1
of stage 2 ("394 of the 534 constructions with a line" in the design note's
ruling text, "140 of the 534" in `docs/experiences.md`), and the rows the M5
sweep logged. The directory is indexed wholesale in `docs/README.md`.

## The census (stage 2, Part A, before any stage-2 edit)

What ran: the 61 suite testsets that build a `Lattice` or a `Machine`
(`stage2_lattice_titles.txt`), extracted through `test/run_extracted_testsets.jl`
in one process on the tree `8944351` (stage 1 committed; 2026-12-01, 19:25:14 to
19:31:24 EST), with `stage2_census_prelude.jl` preloaded. The prelude redefines
the pre-stage-2 keyword form `Lattice(name; line, ...)` with its body unchanged
plus one log line per call: the record name, the line's name (`<not a line>`
when `line` was not one) and the first frame outside `src/`. `run_census.sh` is
the runner as executed; its paths are the session's scratch (`/tmp/...`): the
command is

    JULIA_LOAD_PATH="@:<an environment holding ForwardDiff>:@stdlib" \
    OCTOPUS_EXTRACT_PRELUDE=stage2_census_prelude.jl \
      julia --project=. --threads=4 test/run_extracted_testsets.jl <the 61 titles>

55 of the 61 blocks ran to their end; six stopped at the extracted runner's own
limits (five in `machine_composition.jl`, one in `strong_beam_scales.jl`: a
helper with several methods, a struct helper, `TOML` or `CUDA` not loaded in
`Main`), so the census holds what those six built before they stopped.

The split, every count read from `stage2_census_sites.tsv`:

| Rows | Meaning |
|---|---|
| 537 | logged calls of the keyword form |
| 394 (`eq`) | the record name equal to the line's: the adoption spelling |
| 143 (`ne`) | the record name different from the line's |
| 3 of the 143 | `line` not a line (`<not a line>`): the refusal probes `Lattice("T"; line = (qd, d))`, `line = qd`, `line = [qd, d]` of "Machine description: a Lattice wraps a line and is accepted where the line is", which constructed nothing |
| 534 = 394 + 140 | constructions with a line: 394 adoption spellings and 140 with two different names |

## The files

| File | Rows | Columns, and how it was made |
|---|---|---|
| `stage2_census_sites.tsv` | 537 | site (`file.jl[testset title]:line within the block`), `eq`/`ne`, record name, line name: the prelude's raw log reordered, `awk -F'\t' '{print $3"\t"($1==$2?"eq":"ne")"\t"$1"\t"$2}' stage2_census_raw.tsv \| sed 's/^\.\///'` (the raw log itself is not kept: this file is the same rows) |
| `stage2_census_abs.tsv` | 228 | absolute site on `8944351` (`file.jl:line`), class, record name, line name, count |
| `stage2_ne_testsets.tsv` | 21 | each testset holding a two-name construction: its line range on `8944351`, title (90 characters), `eq`/`ne` counts, heuristic counts of path pins, key reads and snapshot calls, up to four name pairs; the triage behind the M2 class map, read site by site at M2 |
| `derive_census.py` | | derives the two files above from the first, reading the test sources of `8944351` through `git show`; run from the repository root, it reproduces both byte for byte (checked 2026-12-02) |
| `stage2_census_prelude.jl`, `run_census.sh`, `stage2_lattice_titles.txt` | | the instrument, the runner and its 61 titles, as executed |

## The M5 sweep (stage 2, after the flip)

The sweep redefined the private composition step `_lattice_composed_line` with
its body unchanged plus one log line for every composition whose input was a
single `BeamLine`: the explicit name, the line's name, the first frame outside
`src/`. Its three logs, one row per composition:

| File | Rows | Run |
|---|---|---|
| `stage2_m5_raw_pkgtest.tsv` | 17 | `Pkg.test` with `only=` the ten non-legacy suite files and the prelude preloaded (`julia_args = ["--threads=4", "-L", <prelude>]`, `JULIA_PKG_PRECOMPILE_AUTO=0`); all 17 in `lattice_identity.jl`: 13 deliberate compositions, 4 equal-name spellings each asserted refused |
| `stage2_m5_raw_legacy.tsv` | 0 (empty) | the 36 `legacy.jl` census titles, extracted |
| `stage2_m5_raw_control.tsv` | 6 | the positive control: the same prelude in the extracted runner over one `lattice_identity.jl` testset with six known compositions |

The sweep's criterion was the raw input shape (one `BeamLine`). The pair's
correction batch then widened ruling 1 to the effective input (stage-2 review
lead W5-1), so a hole or a one-element tuple or vector around the line is
refused too; a static listing found no such spelling outside the new test file.

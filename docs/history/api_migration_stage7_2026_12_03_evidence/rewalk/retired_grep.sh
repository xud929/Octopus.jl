#!/bin/bash
# 7A-3 (D7-12): the textual census of the spellings stages 1-6 retired, on the tree as it stands. Each group
# is one grep (ugrep, -r on the listed roots, .jl and .md); every hit is classified by hand in
# retired_spellings.tsv. Usage: retired_grep.sh > retired_spellings_grep_after.txt
cd /cfs/ad/dxu/Library/Julia/Octopus || exit 2
ROOTS="src ext test validation profiling examples docs README.md AGENTS.md"
g() { grep -rn -E --exclude-dir=.ipynb_checkpoints --include='*.jl' --include='*.md' "$1" $ROOTS; }
echo "# stage 2: Lattice(name; line = ...) (the equal-name adoption idiom, refused by name)"
g 'Lattice\("[^"]*";[^)]*\bline *=|Lattice\(; *name *= *"[^"]*", *line *='
echo "# stage 4: Lattice(...; reference = ...) (refused by name)"
g 'Lattice\([^)]*;[^)]*\breference *='
echo "# stage 4: positional Beam{...}(...) outside src/beam"
g 'Beam\{[^}]*\}\(' | grep -v '^src/beam/'
echo "# stage 4: .params reads of a beam outside the instruments and the deprecated route's pins"
g '\bbeam\.params\b|\.params\b.*deprecated|deprecated.*\.params\b' | grep -v 'validation/api_migration_|test/suite/emittance_interface.jl|test/suite/legacy.jl:.*Beam_params'
echo "# stage 5: the four Machine-taking spellings (textual)"
g 'TrackingTask\(machine *[;)]|StrongStrongTask\(machine *[;,)]'
echo "# stage 3: the deprecated backend-tag track! (3+4 record item 1): calls outside src/track with a backend tag"
g 'track!\([^)]*, *(CUDABackend|CPUThreadsBackend|SerialBackend)\)' | grep -v '^src/track/'

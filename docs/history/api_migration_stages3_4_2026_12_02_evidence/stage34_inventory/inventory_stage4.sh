#!/bin/bash
# Stage 4 inventory greps (Part A). Run from the repository root; prints, per grep, the
# command and the count of matching lines by file. Trees: src ext test validation profiling
# examples, and docs without docs/history (frozen; counted separately as one total).
cd "$(git rev-parse --show-toplevel)" || exit 1
echo "HEAD $(git rev-parse --short HEAD) dirty=$(git status --porcelain | wc -l)"
T="src ext test validation profiling examples docs"
run() {  # $1 label, $2 ERE pattern
  echo; echo "== $1"; echo "   grep -rnE '$2' $T (docs/history excluded below)"
  grep -rnE "$2" $T --include='*.jl' --include='*.md' --include='*.toml' 2>/dev/null \
    | grep -v '^docs/history/' | grep -v '\.ipynb_checkpoints' | awk -F: '{print $1}' | sort | uniq -c | sort -nr
  echo "   total(non-history): $(grep -rnE "$2" $T --include='*.jl' --include='*.md' --include='*.toml' 2>/dev/null | grep -v '^docs/history/' | grep -v '\.ipynb_checkpoints' | wc -l)   docs/history lines: $(grep -rnE "$2" docs/history 2>/dev/null | wc -l)"
}
run "G1 BeamParams by name" 'BeamParams'
run "G2 beam .params reads (any receiver named *beam*, b1/b2, whole)" '(beam[A-Za-z0-9_]*|b1|b2|whole|weak|strong)\.params\b'
run "G3 .params.<physical field>" 'params\.(charge|mc2|E0|r0|npart)\b'
run "G4 positional Beam{...}(...) construction" 'Beam\{[^}]*\}\('
run "G5 BeamParams constructions" 'BeamParams(\{[^}]*\})?\('
run "G6 npart_given / n_global" '\b(npart_given|n_global)\b'
run "G7 .reference reads" '\.reference\b'
run "G8 Lattice(...) with a reference keyword" 'Lattice\(.*reference *='
run "G9 Beam(...) with a reference keyword" 'Beam\(.*reference *='
run "G10 ReferenceParticle constructions" 'ReferenceParticle\('
run "G11 ReferenceRamp" 'ReferenceRamp'
run "G12 TOML lattice reference tables / reference keys" '^reference *= *\{|\[lattices\.[^]]*\.reference\]'
run "G13 snapshot format pins" 'format *= *[123]\b|\"format\"|format=Int|_supported_machine_format'
run "G14 _strong_beam_factors / _STRONG_BEAM_FACTORS" '_strong_beam_factors|_STRONG_BEAM_FACTORS'
run "G15 kick and luminosity scale formulas reading E0/mc2/r0/npart" '(\.E0|\.mc2|\.r0|\.npart|\.p0c|\.gamma0)\b'
run "G16 beam_initialization receipts" ':beam_initialization'
run "G17 Machine.data / machine data codec" 'register_machine_data_type!|\.data\[|data *= *Dict'
run "G18 reference_energy / reference_beta / reference_gamma accessors" 'reference_(energy|beta|gamma|beta_gamma)\('

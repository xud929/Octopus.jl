#!/bin/bash
# Compare two example-run tags' logs line by line after normalizing the tree path and mktempdir names;
# print each example's count of differing lines and the differing lines. Usage: ex_compare.sh <old-tag> <new-tag>
D=/cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage5
norm() { sed -E 's#/tmp/claude-320114/api_migration/tree_9a1cbac#REPO#g; s#/cfs/ad/dxu/Library/Julia/Octopus#REPO#g; s#/tmp/jl_[A-Za-z0-9]+#TMPDIR#g' "$1"; }
for f in $D/ex_$2/*.log; do ex=$(basename $f .log)
  [ -f $D/ex_$1/$ex.log ] || { echo "$ex: no $1 log"; continue; }
  n=$(diff <(norm $D/ex_$1/$ex.log) <(norm $f) | grep -c '^[<>]')
  echo "$ex: $n differing lines (normalized: tree path, mktempdir names)"
  [ "$n" -gt 0 ] && diff <(norm $D/ex_$1/$ex.log) <(norm $f) | head -20
done

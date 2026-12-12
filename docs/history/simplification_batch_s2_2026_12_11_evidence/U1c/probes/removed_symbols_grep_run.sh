#!/bin/sh
# U1c: run removed_symbols_grep.sh on 82f9806's copies of the two scripts and this tree, output with the command on top.
# usage: removed_symbols_grep_run.sh <out file>
out=$1
here=$(cd "$(dirname "$0")" && pwd)
wt=$(cd "$here/../../../../.." && pwd)
tmp=${TMPDIR:-/tmp}/u1c_grep.$$
mkdir -p "$tmp"
(cd "$wt" && git show 82f9806:validation/rounding_triage.jl > "$tmp/rounding_triage_82f9806.jl")
(cd "$wt" && git show 82f9806:validation/lattice_magnet_fingerprint.jl > "$tmp/lattice_magnet_fingerprint_82f9806.jl")
{
  echo "# cmd: sh probes/removed_symbols_grep_run.sh (82f9806's two scripts by git show, then this working tree's); $(date)"
  sh "$here/removed_symbols_grep.sh" "$tmp/rounding_triage_82f9806.jl" "$tmp/lattice_magnet_fingerprint_82f9806.jl" | sed "s#$wt/##; s#$tmp/#82f9806:#"
} > "$out"
rm -rf "$tmp"

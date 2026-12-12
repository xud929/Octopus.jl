#!/bin/bash
# launch.sh <outdir> <name> <f7_read args...> [-- <name> <args...> ...] (unit F7): starts each f7_read.jl run in the
# background through run_f7.sh, its log <outdir>/<name>.out, and waits for them all. Run from the worktree's root.
E=docs/history/simplification_batch_s3_2026_12_12_evidence/F7
out="$1"; shift
mkdir -p "$out"
while [ $# -gt 0 ]; do
  name="$1"; shift
  args=()
  while [ $# -gt 0 ] && [ "$1" != "--" ]; do args+=("$1"); shift; done
  [ "$1" = "--" ] && shift
  "$E/probes/run_f7.sh" "$out/$name.out" --threads=4 "$E/probes/f7_read.jl" "${args[@]}" < /dev/null > /dev/null 2>&1 &
  echo "started $name: ${args[*]}"
done
wait
echo "all done"

#!/bin/sh
# run_suite_files.sh <tree> <logdir> <tag> <file> [<file> ...]: unit U1b's only= runs, one suite file at a time
# (each with the structural core), pinned to NUMA node 0, 4 threads, CUDA active where the GPU is visible (shared:
# the compute processes on it are listed before and after each run). One log per file, and a summary line per file
# (its Test Summary rows and its minutes) in <logdir>/<tag>_summary.out.
tree="$1"; logdir="$2"; tag="$3"; shift 3
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1b
cd "$tree" || exit 2
mkdir -p "$logdir"
sum="$logdir/${tag}_summary.out"
echo "# run_suite_files.sh $tree $logdir $tag $* (tree $(git -C "$tree" rev-parse --short HEAD))" >> "$sum"
for f in "$@"; do
  log="$logdir/${tag}_$(basename "$f" .jl).out"
  t0=$(date +%s)
  {
    echo "# cd $tree; numactl --cpunodebind=0 --membind=0 jl-U1b --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])'"
    echo "# tree $(git -C "$tree" rev-parse HEAD), start $(date -Is)"
    echo "# GPU compute processes before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
  } > "$log"
  numactl --cpunodebind=0 --membind=0 "$JL" --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" >> "$log" 2>&1
  rc=$?
  t1=$(date +%s)
  {
    echo "# GPU compute processes after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
    echo "# end $(date -Is) exit $rc, $(( (t1 - t0) / 60 )) min $(( (t1 - t0) % 60 )) s"
  } >> "$log"
  {
    echo "== $f: exit $rc, $(( (t1 - t0) / 60 )) min $(( (t1 - t0) % 60 )) s"
    grep -E '^Test Summary|^ *(Octopus|core|accounting|Suite|suite)|\| +[0-9]+ +[0-9]*' "$log" | grep -vE '^\s*$' | tail -12
  } >> "$sum"
done

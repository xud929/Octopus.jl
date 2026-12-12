#!/bin/sh
# run_validation.sh <tree> <logdir> <tag>: the two validation scripts that read the element contract, each with its
# GATE-CUDA-ARM run line's environment (the gate's CUDA arm, CUDA required), pinned to NUMA node 0, 4 threads, the
# GPU shared (its compute processes listed before and after), wall time recorded against the arm's 1800 s guard.
tree="$1"; logdir="$2"; tag="$3"
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1b
cd "$tree" || exit 2
mkdir -p "$logdir"
run() {
  name="$1"; shift
  log="$logdir/${tag}_${name}.out"
  t0=$(date +%s)
  {
    echo "# cd $tree; env $* numactl --cpunodebind=0 --membind=0 jl-U1b --project=. --threads=4 validation/$name.jl"
    echo "# tree $(git -C "$tree" rev-parse HEAD), start $(date -Is)"
    echo "# GPU compute processes before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
  } > "$log"
  env "$@" numactl --cpunodebind=0 --membind=0 "$JL" --project=. --threads=4 "validation/$name.jl" >> "$log" 2>&1
  rc=$?
  t1=$(date +%s)
  {
    echo "# GPU compute processes after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
    echo "# end $(date -Is) exit $rc, wall $((t1 - t0)) s (the gate arm's guard 1800 s)"
  } >> "$log"
}
run tracking_backend_consistency OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate
run lattice_cells OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_LATTICE_N=contract OCTOPUS_LATTICE_TURNS=2 OCTOPUS_LATTICE_LONG=200

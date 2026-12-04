#!/bin/bash
# 7C (coordinator ruling 51; plan D7-7): ONE fixture's four arms, OLD, NEW, NEW, OLD, consecutive, each
#   numactl --cpunodebind=0 --membind=0 env <switches> julia --project=<tree> --threads=4 <tree>/validation/api_migration_existing_driver.jl <driver> <out>
# run from the tree's root (OLD = the 7e0b74a archive with the wrapper copied in, byte-identical; NEW = HEAD). The
# executable-level live check runs before every launch (run_logged refuses with 3 when anything is live; a refused
# arm aborts the fixture, which is then rerun as a whole, never dropped). Recorded per launch into
# timing/launch_conditions.tsv: UTC time, the load average, the binding read back under numactl, and the NFS client's
# WRITE and GETATTR rates of /cfs/ad over a five-second sample before the launch (ops/s and execute ms per op,
# from /proc/self/mountstats; the 2026-10-19 saturation lesson). Usage: bash run_fixture.sh <fixture>
# fixtures: track_bare track_artifact collide_pic collide_gaussian_pic collide_spectral collide_gaussian parity_ws parity_ss reference_ramp
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
A=/tmp/claude-320114/api_migration/old_7e0b74a; T=$S7/timing; FIX=$1; SUFFIX=${2:-}; COND=$T/launch_conditions.tsv
# SUFFIX (e.g. _r2) names a rerun of a disturbed fixture: its arms go to <fixture><SUFFIX>_<arm>, the first run untouched.
[ -n "$FIX" ] || { echo "give a fixture"; exit 2; }
case $FIX in
  track_bare)     DRIVER=profiling/benchmark_track_cpu.jl; VARS="OCTOPUS_BENCH_N_MACRO=32768 OCTOPUS_BENCH_TURNS=7 OCTOPUS_BENCH_WINDOWS=7 OCTOPUS_BENCH_TURN_SERIES=1 OCTOPUS_BENCH_ARTIFACT=0";;
  track_artifact) DRIVER=profiling/benchmark_track_cpu.jl; VARS="OCTOPUS_BENCH_N_MACRO=32768 OCTOPUS_BENCH_TURNS=7 OCTOPUS_BENCH_WINDOWS=7 OCTOPUS_BENCH_TURN_SERIES=1 OCTOPUS_BENCH_ARTIFACT=1";;
  collide_pic|collide_gaussian_pic|collide_spectral|collide_gaussian)
                  DRIVER=profiling/benchmark_collide_cpu.jl; VARS="OCTOPUS_BENCH_SOLVER=${FIX#collide_} OCTOPUS_BENCH_N_ELE=16384 OCTOPUS_BENCH_N_PRO=8192 OCTOPUS_BENCH_SLICES=5 OCTOPUS_BENCH_GRID=64 OCTOPUS_BENCH_REPEATS=7";;
  parity_ws|parity_ss) DRIVER=profiling/machine_description_parity.jl; VARS="OCTOPUS_PARITY_CASE=${FIX#parity_} OCTOPUS_PARITY_N_MACRO=8192 OCTOPUS_PARITY_TURNS=3 OCTOPUS_PARITY_REPEATS=7 OCTOPUS_CPU_THREADS=4";;
  reference_ramp) DRIVER=validation/reference_ramp.jl; VARS="";;
  *) echo "unknown fixture $FIX"; exit 2;;
esac
nfs_sample() {  # prints: write_ops_per_s write_exec_ms_per_op getattr_ops_per_s getattr_exec_ms_per_op (5 s window)
  local a b
  a=$(awk '/mounted on \/cfs\/ad /{p=1} p&&/WRITE:/{w=$2" "$9} p&&/GETATTR:/{g=$2" "$9} p&&/^device/&&!/\/cfs\/ad /{p=0} END{print w" "g}' /proc/self/mountstats)
  sleep 5
  b=$(awk '/mounted on \/cfs\/ad /{p=1} p&&/WRITE:/{w=$2" "$9} p&&/GETATTR:/{g=$2" "$9} p&&/^device/&&!/\/cfs\/ad /{p=0} END{print w" "g}' /proc/self/mountstats)
  echo "$a $b" | awk '{dw=$5-$1; dwe=$6-$2; dg=$7-$3; dge=$8-$4; printf "%.1f %.3f %.1f %.3f", dw/5, (dw>0?dwe/dw:0), dg/5, (dg>0?dge/dg:0)}'
}
[ -f $COND ] || echo -e "fixture\tarm\tutc\tload1\tload5\tload15\tcpubind\tmembind\tnfs_write_ops_s\tnfs_write_exec_ms\tnfs_getattr_ops_s\tnfs_getattr_exec_ms\texit\twall_s" > $COND
for arm in old1 new1 new2 old2; do
  case $arm in old*) tree=$A;; new*) tree=$REPO;; esac
  out=$T/${FIX}${SUFFIX}_$arm; rm -rf $out; mkdir -p $out
  vars=$VARS; [ $FIX = reference_ramp ] && vars="OCTOPUS_RESULT_DIR=$out"
  cd $tree || exit 2
  utc=$(date -u +%FT%TZ)
  [ -f $T/binding.txt ] || { echo "# 7C binding: numactl --cpunodebind=0 --membind=0 (ruling 51); lscpu topology once, then numactl --show read back under the binding at every launch"; lscpu | grep -E "Model name|^CPU\(s\)|Thread\(s\) per core|Core\(s\) per socket|Socket\(s\)|NUMA node|L3 cache|CPU max MHz"; } > $T/binding.txt
  { echo "## $FIX $arm $utc"; numactl --cpunodebind=0 --membind=0 numactl --show; } >> $T/binding.txt
  ncpu=$(numactl --cpunodebind=0 --membind=0 numactl --show | awk '/^physcpubind/{print NF-1}')
  mem=$(numactl --cpunodebind=0 --membind=0 numactl --show | awk '/^membind/{print $2}')
  bind="cpus=${ncpu};membind=${mem}"
  nfs=$(nfs_sample)
  load=$(cut -d' ' -f1-3 /proc/loadavg | tr " " "\t")
  run_logged timing_${FIX}${SUFFIX}_$arm $T/${FIX}${SUFFIX}_$arm.log numactl --cpunodebind=0 --membind=0 env $vars julia --project=$tree --threads=4 $tree/validation/api_migration_existing_driver.jl $DRIVER $out; ec=$?
  wall=$(grep "^\[timing_${FIX}${SUFFIX}_$arm\] exit=" $RUNS | tail -1 | sed 's/.*wall_s=\([0-9.]*\).*/\1/')
  echo -e "$FIX$SUFFIX\t$arm\t$utc\t$load\t${bind%%;*}\t${bind#*;}\t$(echo $nfs | tr " " "\t")\t$ec\t$wall" >> $COND
  if [ $ec -eq 3 ]; then echo "REFUSED at $arm: fixture $FIX must be rerun as a whole"; exit 3; fi
done
cd $REPO
echo "FIXTURE-DONE $FIX"

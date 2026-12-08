#!/bin/sh
# Build the two host harnesses of validation/sad_fringe_bbscl_comparison.jl (the hard edge,
# sad_fringe_harness; the soft edge beside it, sad_soft_edge_harness, plan step 8).
#
# Usage: build.sh <bbscl source dir> <build dir>
#
# Compiles BBSCL's own translation units READ-ONLY from <bbscl source dir> (commit
# 24b5eaffb9e0; every output goes to <build dir>), extracts the step-3 and step-5
# hard-edge fringe lines of `mbcore_KO`, its step-2 and step-6 soft-edge lines with their
# coefficients, and bend.cu's soft-edge body length verbatim (extract_faces.sh, which checks
# the bounding markers and prints the extracts' sha256), and links sad_fringe_harness.cu and
# sad_soft_edge_harness.cu against them. Measured with the CUDA 12.6 toolkit at
# /home/cfsd/dxu/opt/cuda-conda and host g++ 11.5 (set NVCC to use another); the harnesses run
# on the host only.
set -e
BBSCL=$(cd "$1" && pwd)
mkdir -p "$2"
BUILD=$(cd "$2" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
NVCC=${NVCC:-/home/cfsd/dxu/opt/cuda-conda/bin/nvcc}
LIBDIR=$(dirname "$(dirname "$NVCC")")/targets/x86_64-linux/lib
sh "$HERE/extract_faces.sh" "$BBSCL" "$BUILD"
cd "$BUILD"
for f in MAP_bend DEF_func DEF_init MAP_drift MAP_mult MAP_quad MAP_fringe MAP_cav MAP_sodd; do
  "$NVCC" -arch=sm_89 -ccbin g++ -w -dc -I"$BBSCL" -o $f.o "$BBSCL/$f.cu"
done
for h in sad_fringe_harness sad_soft_edge_harness; do
  "$NVCC" -arch=sm_89 -ccbin g++ -w -dc -I"$BBSCL" -I"$BUILD" -o $h.o "$HERE/$h.cu"
  "$NVCC" -arch=sm_89 -ccbin g++ -L"$LIBDIR" -Xlinker -rpath="$LIBDIR" -lcurand -lcufft -lcusolver \
    -o $h $h.o MAP_bend.o DEF_func.o DEF_init.o MAP_drift.o MAP_mult.o \
    MAP_quad.o MAP_fringe.o MAP_cav.o MAP_sodd.o
  echo "built $BUILD/$h"
done

#!/bin/bash
# Name a crashed test process from its core, on CI's failure path (.github/workflows/ci.yml).
#
#   usage: bash .github/ci_core_report.sh <test-log> <core-dir>
#
# Why: a test process can die with NO Julia crash banner -- CI run 504 (2026-11-28) and the four
# local F-244 deaths did, faulting inside libunwind with every signal blocked, after the suite's
# precompile probe had replaced the process's own package image on disk
# (docs/history/ci_segfault_root_cause_2026_11_28.md) -- and then only a core says where. The step
# logs are readable only with a token; check-run annotations are public, so the findings go out as
# `::error` annotations (newlines as %0A, each under 1 KB, as the stage 6 pin table does) and the
# full backtrace goes to gdb_<core>.txt for the uploaded artifact.
#
# Annotations, in order: the last testset summaries the log holds (the death site); per core, the
# fatal signal (signo, si_code, si_addr) with the faulting thread's top frames, and every thread's
# top frame. A failure with no core says so as a warning: a red step without a core is either an
# ordinary test failure (its own annotations name it) or a crash whose core was not written.
LOG=${1:?test log}
CORES=${2:?core directory}

annotate() { # level, title, file: one annotation of at most 850 bytes of the file
    local body
    body=$(head -c 850 "$3" | sed -e 's/%/%25/g' -e 's/\r//g' | awk '{printf "%s%%0A", $0}')
    echo "::$1 title=$2::$body"
}
scratch=$(mktemp -d)

# the death site: the last two testset summary rows and any signal line the log carries
if [ -f "$LOG" ]; then
    # a log saved from the Actions UI carries a timestamp per line; the step's own `tee` copy does not
    sed -E 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z //' "$LOG" > "$scratch/log.txt"
    grep -A1 '^Test Summary' "$scratch/log.txt" | grep -v -e '^Test Summary' -e '^--$' | tail -n 2 | cut -c1-200 > "$scratch/site.txt"
    grep -E 'received signal|signal [0-9]+ \([0-9]+\)|Segmentation fault' "$scratch/log.txt" | head -n 4 | cut -c1-200 >> "$scratch/site.txt"
    annotate error "Last testset summaries before the failure" "$scratch/site.txt"
fi

shopt -s nullglob
cores=("$CORES"/core.*)
if [ ${#cores[@]} -eq 0 ]; then
    echo "::warning title=No core was written::no core.* under $CORES: an ordinary test failure (see its own annotations), or a crash the kernel did not dump"
    exit 0
fi

command -v gdb > /dev/null || { sudo apt-get update -qq > /dev/null 2>&1; sudo apt-get install -y -qq gdb > /dev/null 2>&1; }
JL=$(command -v julia)
for core in "${cores[@]}"; do
    name=$(basename "$core")
    out="gdb_${name}.txt"
    ls -la "$core" > "$out"
    # si_code separates a genuine fault (1 SEGV_MAPERR, 2 SEGV_ACCERR) from a kill the kernel forced
    # because it could not deliver the signal at all (128 SI_KERNEL); `info symbol $pc` names the
    # library of the faulting instruction or says none does (JIT code, which gdb cannot unwind)
    gdb -batch -ex 'set pagination off' -ex 'p $_siginfo' -ex 'info threads' -ex 'echo PCSYM: ' \
        -ex 'info symbol $pc' -ex 'bt 30' -ex 'info registers rip rsp rbp' -ex 'x/6i $pc' \
        -ex 'thread apply all bt 30' -ex 'info proc mappings' "$JL" "$core" >> "$out" 2>&1
    # the fatal signal and the faulting thread (gdb selects it in a core), frames numbered #N
    {
        grep -m1 -o 'si_signo = [0-9]*, si_errno = [-0-9]*, si_code = [-0-9]*' "$out"
        grep -m1 -o 'si_addr = 0x[0-9a-f]*' "$out"
        grep -m1 '^PCSYM:' "$out" | sed 's/^PCSYM: */pc: /' | cut -c1-110
        grep -m1 -E '^rsp +0x' "$out" | awk '{print "rsp " $2}'
        awk '/^#0 /{n++} n==1 && /^#[0-9]/' "$out" | head -n 10 | cut -c1-110
    } > "$scratch/fault.txt"
    annotate error "Core ${name}: fatal signal and faulting thread" "$scratch/fault.txt"
    # every thread's top frame, from `info threads`
    awk '/^ *\*? *[0-9]+ +Thread /' "$out" | sed -e 's/^ *//' | cut -c1-120 > "$scratch/threads.txt"
    annotate error "Core ${name}: every thread's top frame" "$scratch/threads.txt"
done
rm -rf "$scratch"

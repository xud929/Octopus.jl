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
# Annotations, in order: the last testset summaries the log holds (the death site); the first
# three failed assertions, each its `Test Failed at` / `Error During Test at` line, expression and
# evaluated value up to its stack trace (CI run 515, 2026-12-06: a red assertion read only from
# the token-gated job log, which the owner had to fetch); per core, the
# fatal signal (signo, si_code, si_addr) with the faulting thread's top frames, and every thread's
# top frame, grouped by frame so that every thread fits one annotation. A failure with no core
# says so as a warning: a red step without a core is either an ordinary test failure (its own
# annotations name it) or a crash whose core was not written.
LOG=${1:?test log}
CORES=${2:?core directory}

annotate() { # level, title, file: one annotation of the file's leading whole lines, at most 850 bytes
    local body
    body=$(sed -e 's/\r//g' "$3" | awk '{ n += length($0) + 1; if (n > 850) exit; print }' |
        sed -e 's/%/%25/g' | awk '{printf "%s%%0A", $0}')
    echo "::$1 title=$2::$body"
}
# a gdb frame, thread or symbol line without its address, its argument values and its file's
# directories, so that twenty frames fit one annotation: "#3  0x00007f.. in linear_search () from
# /x/lib/julia/libunwind.so.8" becomes "#3  linear_search () [libunwind.so.8]"; a package image
# keeps its package's name ("[Octopus/EFkxE_esuDc.so]")
compact() {
    sed -E -e 's/0x[0-9a-f]+ in //' -e 's/ \([^()]*\)( at | from |$)/ ()\1/' \
        -e 's/ (from|in section [^ ]+ of) [^ ]*\/compiled\/[^/ ]+\/([^/ ]+\/[^/ ]+)$/ [\2]/' \
        -e 's/ (from|in section [^ ]+ of) [^ ]*\/([^/ ]+)$/ [\2]/' -e 's/ at [^ ]*\/([^/ ]+:[0-9]+)$/ at \1/'
}
scratch=$(mktemp -d)

# the death site: the last two testset summary rows and any signal line the log carries
if [ -f "$LOG" ]; then
    # a log saved from the Actions UI carries a timestamp per line, one captured on a terminal
    # carries colour codes; the step's own `tee` copy carries neither
    sed -E -e 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z //' -e 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$LOG" > "$scratch/log.txt"
    grep -A1 '^Test Summary' "$scratch/log.txt" | grep -v -e '^Test Summary' -e '^--$' | tail -n 2 | cut -c1-200 > "$scratch/site.txt"
    grep -E 'received signal|signal [0-9]+ \([0-9]+\)|Segmentation fault' "$scratch/log.txt" | head -n 4 | cut -c1-200 >> "$scratch/site.txt"
    # the parallel form (2026-12-05): a worker's death leaves its parent alive, whose
    # log names the worker, its verdict and the testset it was in
    grep -E 'PARALLEL GATE \[[0-9.]+ min\]: [^ ]+ ended: (failed|crashed|hung|missing)|^      (failed in|ended inside|stopped by the driver): ' \
        "$scratch/log.txt" | head -n 8 | cut -c1-200 >> "$scratch/site.txt"
    annotate error "Last testset summaries before the failure" "$scratch/site.txt"
    # the failed assertions: each block from its header to its stack trace (indented inside an
# `Error During Test` block), at most eight lines,
    # the first three blocks, the checkout's absolute paths cut to the repository's
    awk '/(Test Failed|Error During Test) at / { n++; c = 8 }
         /^[[:space:]]*Stacktrace:/ { c = 0 }
         c > 0 && n <= 3 { print; c-- }' "$scratch/log.txt" |
        sed -E 's#/home/runner/work/[^/ ]+/[^/ ]+/##g; s#[^ ]*/share/julia/stdlib/#stdlib/#g' | cut -c1-240 > "$scratch/failed.txt"
    [ -s "$scratch/failed.txt" ] && annotate error "Failed assertions (the first three)" "$scratch/failed.txt"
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
    # library of the faulting instruction or says none does (JIT code, which gdb cannot unwind).
    # The faulting thread's backtrace is fenced by markers: gdb prints that thread's frame #0 once
    # already when it loads the core, so the first "#0" line is not the backtrace.
    gdb -batch -ex 'set pagination off' -ex 'p $_siginfo' -ex 'info threads' -ex 'echo PCSYM: ' \
        -ex 'info symbol $pc' -ex 'echo FAULT-BT-BEGIN\n' -ex 'bt 30' -ex 'echo FAULT-BT-END\n' \
        -ex 'info registers rip rsp rbp' -ex 'x/6i $pc' \
        -ex 'thread apply all bt 30' -ex 'info proc mappings' "$JL" "$core" >> "$out" 2>&1
    # the fatal signal and the faulting thread (gdb selects it in a core), its top twenty frames:
    # a fault inside an unwinder sits a dozen frames above the throw that started the walk
    {
        grep -m1 -o 'si_signo = [0-9]*, si_errno = [-0-9]*, si_code = [-0-9]*' "$out"
        grep -m1 -o 'si_addr = 0x[0-9a-f]*' "$out"
        grep -m1 '^PCSYM:' "$out" | sed 's/^PCSYM: */pc: /' | compact | cut -c1-110
        grep -m1 -E '^rsp +0x' "$out" | awk '{print "rsp " $2}'
        sed -n '/^FAULT-BT-BEGIN/,/^FAULT-BT-END/p' "$out" | grep '^#' | head -n 20 | compact | cut -c1-90
    } > "$scratch/fault.txt"
    annotate error "Core ${name}: fatal signal and faulting thread" "$scratch/fault.txt"
    # every thread's top frame, from `info threads`, counted by frame; * marks the faulting thread
    {
        echo "$(awk '/^ *\*? *[0-9]+ +Thread /' "$out" | wc -l) threads, by top frame:"
        awk '/^ *\*? *[0-9]+ +Thread /' "$out" |
            sed -E 's/^ *(\*?) *[0-9]+ +Thread 0x[0-9a-f]+ \(LWP [0-9]+\)( "[^"]*")? +/\1 /' | compact |
            sort | uniq -c | sort -rn | cut -c1-110
    } > "$scratch/threads.txt"
    annotate error "Core ${name}: every thread's top frame" "$scratch/threads.txt"
done
rm -rf "$scratch"

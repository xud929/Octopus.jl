#!/bin/sh
# excerpt.sh <log> <out>: a run log's verdict lines (the command, each extracted block, each failure, error and
# summary, the end), each cut at 600 characters, for the committed evidence when the log is over 125 kB (the full log
# stays in result/simplification_batch_s2_2026_12_11/U1b/).
LOG="$1"; OUT="$2"
{
  echo "# excerpt.sh $LOG (the full log in result/simplification_batch_s2_2026_12_11/U1b/)"
  grep -E '^# |^=== extracted|Test Failed|Error During Test|Error|UndefVarError|MethodError|Evaluated|^Test Summary|\| +[0-9]+|block failed|passed, ' "$LOG" | cut -c1-600
} > "$OUT"

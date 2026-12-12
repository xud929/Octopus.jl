#!/bin/sh
# instance_keys_diff.sh <base.out> <u1b.out> <diff.out>: the instance set by value (u1b_instance_keys.jl's outputs),
# the base 82f9806 against U1b's tree on 82f9806 (before its rebase onto unit U5), both precisions.
B="$1"; U="$2"; OUT="$3"
{
  echo "# instance_keys_diff.sh $B $U"
  head -1 "$B"; head -1 "$U"
  echo "rows with a key, base: $(grep -c ' key=' "$B"); U1b: $(grep -c ' key=' "$U")"
  grep -v '^#' "$B" | grep -v precompil > "$OUT.b"
  grep -v '^#' "$U" | grep -v precompil > "$OUT.u"
  diff "$OUT.b" "$OUT.u"
  echo "# diff exit $? (1: the files differ in the lines above only; 0: equal)"
  rm -f "$OUT.b" "$OUT.u"
} > "$OUT" 2>&1

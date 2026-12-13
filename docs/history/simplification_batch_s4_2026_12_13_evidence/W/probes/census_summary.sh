#!/bin/bash
# census_summary.sh <read output>... (unit W, 2026-12-13): the census's rule over w_read.jl outputs: per instance the
# worst d (either arm, every turn up to the row's, ulps of the element-boundary scale from exact) on px and py, whether
# the near-round declaration declares it, and over the declared instances the worst, times 4, rounded up to a power of
# two (the rule `rounding_suite_declared_bounds` holds); also the worst pz, x and y the declaration does not bound.
awk '
/^(ok|RED)/ { decl = ($0 ~ /declared: a strong beam nearly round/) }
/^COORD/ {
  split($0, a, " \\| "); lab = a[1]; sub(/^COORD [A-Za-z0-9]+ [0-9]+ /, "", lab)
  c = a[2]; split(c, f, " "); coord = f[1]; d = f[2]; sub(/d=/, "", d); d += 0
  r = f[4]; sub(/ratio=/, "", r)
  if (coord == "px" || coord == "py") { if (d > w[lab]) { w[lab] = d; wc[lab] = coord } }
  else if (coord != "z") { if (d / 1 > o[lab]) { o[lab] = d; oc[lab] = coord; orr[lab] = r } }
  isdecl[lab] = decl
}
END {
  best = 0; bl = ""; n = 0
  for (l in w) {
    printf "%-100s %s px/py %8.2f (%s)   other %8.2f (%s, ratio %s)\n", substr(l, 1, 100), isdecl[l] ? "declared  " : "undeclared", w[l], wc[l], o[l], oc[l], orr[l]
    if (isdecl[l]) { n++; if (w[l] > best) { best = w[l]; bl = l } }
  }
  rule = 1; while (rule < 4 * best) rule *= 2
  printf "CENSUS: %d declared instances; worst px/py %.2f ulps at %s; rule (x4, power of 2) %d\n", n, best, bl, rule
}' "$@" | sort

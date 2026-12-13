# python3 -I f_frames_summary.py <frames_*.out> (unit F, the faces' offset session, 2026-12-13): the worst of each column
# of `f_frames.jl`'s output per family (the label without its length and pitch) and precision: z's error in ulps of its
# own size and of L p^2, the worst transverse offset component's error in ulps of its own size, and the on-axis z after a
# pass in ulps of the default beam's z scale.
import re
import sys

fam = {}
for line in open(sys.argv[1]):
    if line.startswith('#') or '|' not in line:
        continue
    head, zcol, comps, rest = [c.strip() for c in line.split('|')[:4]]
    m = re.match(r'(.*?)\s+(Float64|Float32)\s+p\s+(\S+)', head)
    lab, T, p = m.group(1), m.group(2), float(m.group(3))
    key = (re.sub(r'L [0-9.]+ ', 'L * ', lab), T)
    zo, zl = [float(v) for v in re.findall(r'ulp_own\s+(\S+)\s+ulp_Lp2\s+(\S+)', zcol)[0]]
    tr = max(float(v) for k, v in re.findall(r'(in[12]|out[12])\s+(\S+)', comps))
    oz = abs(float(re.findall(r'on-axis z\s+(\S+)', rest)[0]))
    w = fam.setdefault(key, [0.0, 0.0, 0.0, 0.0, 0])
    w[0] = max(w[0], zo); w[1] = max(w[1], zl); w[2] = max(w[2], tr); w[3] = max(w[3], oz); w[4] += 1
print('%-58s %-7s %5s %11s %11s %11s %11s' % ('family (every length and pitch)', 'T', 'n', 'z ulp_own', 'z ulp_Lp2',
                                              'xy ulp_own', 'onaxis z'))
for (lab, T), w in fam.items():
    print('%-58s %-7s %5d %11.4g %11.4g %11.4g %11.4g' % (lab, T, w[4], w[0], w[1], w[2], w[3]))

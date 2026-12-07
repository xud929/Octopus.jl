// Host harness around BBSCL's own code (commit 24b5eaffb9e0, read-only checkout
// /home/cfsd/dxu/Library/AcceleratorCodes/bbscl): two arms per input row.
//
// Arm "bend": BBSCL's whole sector bend core `mbcore_KO` (MAP_bend.cu), called as
// `bend_map` (bend.cu) calls it: px, py divided by (1 + g) on entry, multiplied
// back on exit, the BPP table (sin/cos of the face angles, w, sqwh) built as
// `BendParamSet` builds it; FRINGE = 0 (no soft edge), F1 = FB1 = FB2 = 0, so
// Ls = L, DX = DY = ROTATE = 0; gg0 = 1e300 and FSHIFT = 0 so the body's velocity
// term dvg = -g/gg0 + FSHIFT vanishes (Octopus's magnets track z = s - l, the
// ultra-relativistic SAD z).
//
// Arm "face": the step-3 (entrance) and step-5 (exit) lines of `mbcore_KO`,
// extracted VERBATIM by line range into face_entrance.inc / face_exit.inc
// (extract_faces.sh checks the bounding markers and prints the sha256), wrapped
// in functions that take SAD's internal variables (momenta over 1 + g).
//
// Input rows (whitespace separated, one per line):
//   L ANGLE K0 E1 E2 x px y py z g
// with E1, E2 SAD's face angles as FRACTIONS of ANGLE (psi = E * ANGLE; AE = 0,
// because BendParamSet's sin/cos table ignores AE1/AE2 while mbcore_KO's w uses
// them). Output rows: the input's 11 numbers, then the bend arm's 6 coordinates,
// then the entrance-face arm's 6 and the exit-face arm's 6, every number "%.17e".
#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <algorithm>
#include "MAP_bend.h"
using std::max;

static void face_entrance(real rhob, real rhoe, real *P) {
  real x2 = P[0], px2 = P[1], y2 = P[2], py2 = P[3], z2 = P[4];
  real x3, px3, y3, py3, z3, smin, pv1sqi, fa, f, ff;
#include "face_entrance.inc"
  P[0] = x3; P[1] = px3; P[2] = y3; P[3] = py3; P[4] = z3;
}

static void face_exit(real rhob, real rhoe, real *P) {
  real x4 = P[0], px4 = P[1], y4 = P[2], py4 = P[3], z4 = P[4];
  real x5, px5, y5, py5, z5, smin = 1e-4, pv2sqi, fa, f, ff;
#include "face_exit.inc"
  P[0] = x5; P[1] = px5; P[2] = y5; P[3] = py5; P[4] = z5;
}

int main(int argc, char **argv) {
  gg0 = 1e300;
  FSHIFT = 0;
  FILE *in = argc > 1 ? fopen(argv[1], "r") : stdin;
  if (!in) { fprintf(stderr, "cannot open %s\n", argv[1]); return 1; }
  double L, ANGLE, K0, E1, E2, c[6];
  while (fscanf(in, "%lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf", &L, &ANGLE, &K0, &E1, &E2,
                &c[0], &c[1], &c[2], &c[3], &c[4], &c[5]) == 11) {
    real BPP[10];
    real psi1 = E1 * ANGLE, psi2 = E2 * ANGLE;
    BPP[0] = sin(psi1); BPP[2] = cos(psi1); BPP[1] = sin(psi2); BPP[3] = cos(psi2);
    BPP[4] = BPP[0] / BPP[2]; BPP[5] = BPP[1] / BPP[3];
    BPP[6] = sin(ANGLE * (1. - E1 - E2)); BPP[7] = cos(ANGLE * (1. - E1 - E2));
    BPP[8] = sin(ANGLE - psi2);
    BPP[9] = (BPP[7] >= 0) ? BPP[6] * BPP[6] / (1 + BPP[7]) : 1 - BPP[7];
    // bend arm, as bend_map: momenta over (1 + g), mbcore_KO, momenta times (1 + g)
    real P[6] = {c[0], c[1], c[2], c[3], c[4], c[5]};
    P[1] = P[1] / (1. + P[5]);
    P[3] = P[3] / (1. + P[5]);
    mbcore_KO(L, K0, 0, ANGLE, E1, E2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, BPP, P);
    P[1] = P[1] + P[1] * P[5];
    P[3] = P[3] + P[3] * P[5];
    // face arms: SAD's internal variables, rhob = Ls / (ANGLE + K0), rhoe = rhob (1 + g)
    real rhob = L / (ANGLE + K0), rhoe = rhob * (1 + c[5]);
    real Q[6] = {c[0], c[1] / (1. + c[5]), c[2], c[3] / (1. + c[5]), c[4], c[5]};
    real R[6] = {c[0], c[1] / (1. + c[5]), c[2], c[3] / (1. + c[5]), c[4], c[5]};
    face_entrance(rhob, rhoe, Q);
    face_exit(rhob, rhoe, R);
    Q[1] = Q[1] + Q[1] * Q[5]; Q[3] = Q[3] + Q[3] * Q[5];
    R[1] = R[1] + R[1] * R[5]; R[3] = R[3] + R[3] * R[5];
    printf("%.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e", L, ANGLE, K0, E1, E2,
           c[0], c[1], c[2], c[3], c[4], c[5]);
    for (int i = 0; i < 6; i++) printf(" %.17e", P[i]);
    for (int i = 0; i < 6; i++) printf(" %.17e", Q[i]);
    for (int i = 0; i < 6; i++) printf(" %.17e", R[i]);
    printf("\n");
  }
  return 0;
}

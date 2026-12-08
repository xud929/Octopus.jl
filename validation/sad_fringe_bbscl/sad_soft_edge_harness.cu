// Host harness around BBSCL's own code (commit 24b5eaffb9e0, read-only checkout
// /home/cfsd/dxu/Library/AcceleratorCodes/bbscl) for SAD's SOFT-EDGE dipole fringe beside its
// hard edge, as `bend_fringe_model = :sad` carries it with F_B = 12 FINT HGAP (plan step 8).
//
// SAD's soft edge is BBSCL's `mbcore_KO` step 2 (entrance) and step 6 (exit), with the
// coefficients dxfr, dyfr, dzfr, dyfra its prologue forms from the extent FB = F1 + FB1 (FB2)
// and the bending radius rhob = Ls / (ANGLE + K0). Here FRINGE = 3 (both faces), F1 = 0,
// DISFRIN = 0 (the cubic kept), DISRAD = 1, K1 = 0; gg0 = 1e300 and FSHIFT = 0 as in
// sad_fringe_harness.cu (Octopus's z = s - l).
//
// Arms per input row (five, every number "%.17e" after the 13 inputs):
//   1. "core": the whole bend, mbcore_KO called with Ls = L, as bend_map calls it otherwise
//      (momenta over 1 + g inside, BPP table as BendParamSet builds it);
//   2. "bend_map": the same with Ls = Lpr, the soft-edge body length bend.cu's BendParamSet
//      hands mbcore_KO (bend.cu lines 108-113, extracted verbatim into bend_lpr.inc);
//      Octopus keeps the element's body (Ls = L), so this arm measures what that leaves out;
//   3. "soft entrance": step 2 alone (soft_entrance.inc, coefficients by soft_coefficients.inc);
//   4. "soft exit": step 6 alone (soft_exit.inc), fed px as given (the caller decides the
//      reading of its px, as for step 5);
//   5. "entrance face": step 2 then step 3 (face_entrance.inc), as mbcore_KO chains them;
//   6. "exit face": step 5 (face_exit.inc) then step 6, as mbcore_KO chains them.
// Each extract is the verbatim line range extract_faces.sh checks by its bounding markers.
//
// Input rows (whitespace separated, one per line):
//   L ANGLE K0 E1 E2 FB1 FB2 x px y py z g
// with E1, E2 SAD's face angles as FRACTIONS of ANGLE (AE = 0), FB1, FB2 the soft-edge extents.
// Output rows: the 13 inputs, then 6 x 6 coordinates in the order above.
#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <algorithm>
#include "MAP_bend.h"
using std::max;

// The prologue's coefficients, verbatim (both faces' blocks; the exit's read sinp2).
struct SoftCoefficients { real dxfr1, dyfr1, dyfra1, dzfr1, dxfr2, dyfr2, dyfra2, dzfr2; };
static SoftCoefficients soft_coefficients(real FRINGE, real FB1, real FB2, real DISFRIN, real rhob,
                                          real sinp1, real sinp2) {
  real dxfr1, dyfr1, dyfra1, dzfr1, dxfr2, dyfr2, dyfra2, dzfr2;
#include "soft_coefficients.inc"
  return SoftCoefficients{dxfr1, dyfr1, dyfra1, dzfr1, dxfr2, dyfr2, dyfra2, dzfr2};
}

static void soft_entrance(const SoftCoefficients &c, real *P) {
  real x1 = P[0], px1 = P[1], y1 = P[2], z1 = P[4];
  real *py = &P[3], *g = &P[5];
  real pr = 1 + *g, pinv = 1. / pr;
  real dxfr1 = c.dxfr1, dyfr1 = c.dyfr1, dyfra1 = c.dyfra1, dzfr1 = c.dzfr1;
  real x2, px2, y2, py2, z2;
#include "soft_entrance.inc"
  P[0] = x2; P[1] = px2; P[2] = y2; P[3] = py2; P[4] = z2;
}

static void soft_exit(const SoftCoefficients &c, real *P) {
  real x5 = P[0], px5 = P[1], y5 = P[2], py5 = P[3], z5 = P[4];
  real *g = &P[5];
  real pinv = 1. / (1 + *g);
  real dxfr2 = c.dxfr2, dyfr2 = c.dyfr2, dyfra2 = c.dyfra2, dzfr2 = c.dzfr2;
  real x6, px6, y6, py6, z6;
#include "soft_exit.inc"
  P[0] = x6; P[1] = px6; P[2] = y6; P[3] = py6; P[4] = z6;
}

static void hard_entrance(real rhob, real rhoe, real *P) {
  real x2 = P[0], px2 = P[1], y2 = P[2], py2 = P[3], z2 = P[4];
  real x3, px3, y3, py3, z3, smin, pv1sqi, fa, f, ff;
#include "face_entrance.inc"
  P[0] = x3; P[1] = px3; P[2] = y3; P[3] = py3; P[4] = z3;
}

static void hard_exit(real rhob, real rhoe, real *P) {
  real x4 = P[0], px4 = P[1], y4 = P[2], py4 = P[3], z4 = P[4];
  real x5, px5, y5, py5, z5, smin = 1e-4, pv2sqi, fa, f, ff;
#include "face_exit.inc"
  P[0] = x5; P[1] = px5; P[2] = y5; P[3] = py5; P[4] = z5;
}

// bend.cu's body length with soft edges, its own lines over its own parameter names.
namespace bendcu {
enum {L, K0, K1, ANGLE, E1, E2, AE1, AE2, DX, DY, F1, FB1, FB2, Lpr, NBP};
static real lpr(real l, real angle, real e1, real e2, real fb1, real fb2) {
  real BP[NBP] = {0};
  BP[L] = l; BP[ANGLE] = angle; BP[E1] = e1; BP[E2] = e2; BP[FB1] = fb1; BP[FB2] = fb2;
#include "bend_lpr.inc"
  return BP[Lpr];
}
}

static void core(real Ls, real ANGLE, real K0, real E1, real E2, real FB1, real FB2, const double *c,
                 real *P) {
  real BPP[10];
  real psi1 = E1 * ANGLE, psi2 = E2 * ANGLE;
  BPP[0] = sin(psi1); BPP[2] = cos(psi1); BPP[1] = sin(psi2); BPP[3] = cos(psi2);
  BPP[4] = BPP[0] / BPP[2]; BPP[5] = BPP[1] / BPP[3];
  BPP[6] = sin(ANGLE * (1. - E1 - E2)); BPP[7] = cos(ANGLE * (1. - E1 - E2));
  BPP[8] = sin(ANGLE - psi2);
  BPP[9] = (BPP[7] >= 0) ? BPP[6] * BPP[6] / (1 + BPP[7]) : 1 - BPP[7];
  for (int i = 0; i < 6; i++) P[i] = c[i];
  P[1] = P[1] / (1. + P[5]);
  P[3] = P[3] / (1. + P[5]);
  // Ls K0 K1 ANGLE E1 E2 AE1 AE2 DX DY F1 FB1 FB2 FRINGE DISFRIN DISRAD ROTATE DROTATE CHI2 Bz EPS
  mbcore_KO(Ls, K0, 0, ANGLE, E1, E2, 0, 0, 0, 0, 0, FB1, FB2, 3, 0, 1, 0, 0, 0, 0, 0, BPP, P);
  P[1] = P[1] + P[1] * P[5];
  P[3] = P[3] + P[3] * P[5];
}

static void print6(const real *P) { for (int i = 0; i < 6; i++) printf(" %.17e", P[i]); }

int main(int argc, char **argv) {
  gg0 = 1e300;
  FSHIFT = 0;
  FILE *in = argc > 1 ? fopen(argv[1], "r") : stdin;
  if (!in) { fprintf(stderr, "cannot open %s\n", argv[1]); return 1; }
  double L, ANGLE, K0, E1, E2, FB1, FB2, c[6];
  while (fscanf(in, "%lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf", &L, &ANGLE, &K0, &E1, &E2,
                &FB1, &FB2, &c[0], &c[1], &c[2], &c[3], &c[4], &c[5]) == 13) {
    real A[6], B[6];
    core(L, ANGLE, K0, E1, E2, FB1, FB2, c, A);
    core(bendcu::lpr(L, ANGLE, E1, E2, FB1, FB2), ANGLE, K0, E1, E2, FB1, FB2, c, B);
    // the face arms in SAD's internal variables, rhob = Ls / (ANGLE + K0), Ls = L
    real rhob = L / (ANGLE + K0), rhoe = rhob * (1 + c[5]);
    SoftCoefficients k = soft_coefficients(3, FB1, FB2, 0, rhob, sin(E1 * ANGLE), sin(E2 * ANGLE));
    real S1[6], S2[6], F1[6], F2[6];
    for (int i = 0; i < 6; i++) S1[i] = S2[i] = F1[i] = F2[i] = c[i];
    real *arms[4] = {S1, S2, F1, F2};
    for (int a = 0; a < 4; a++) { arms[a][1] /= (1. + c[5]); arms[a][3] /= (1. + c[5]); }
    soft_entrance(k, S1);
    soft_exit(k, S2);
    soft_entrance(k, F1); hard_entrance(rhob, rhoe, F1);
    hard_exit(rhob, rhoe, F2); soft_exit(k, F2);
    for (int a = 0; a < 4; a++) {
      arms[a][1] = arms[a][1] + arms[a][1] * arms[a][5];
      arms[a][3] = arms[a][3] + arms[a][3] * arms[a][5];
    }
    printf("%.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e %.17e", L, ANGLE, K0,
           E1, E2, FB1, FB2, c[0], c[1], c[2], c[3], c[4], c[5]);
    print6(A); print6(B); print6(S1); print6(S2); print6(F1); print6(F2);
    printf("\n");
  }
  return 0;
}

#!/bin/sh
# UF: the PTC lines the convention rests on, in both copies on this host (MAD-X 5.03.06's libs/ptc/src and Bmad's
# forest/code), printed with their line numbers. run: sh ptc_lines.sh
for d in /cfs/ad/dxu/Library/AcceleratorCodes/madx-5.03.06/libs/ptc/src /cfs/ad/dxu/Library/AcceleratorCodes/bmad-ecosystem/forest/code; do
  echo "== $d"
  grep -n "POTTILT%K(1)=POTTILT%B0+POTTILT%K(1)\|S2%BN(I)=flip\*S1%K(I)/FAC(I)" $d/Sn_mad_like.f90
  grep -n -A4 "INTERFACE FACE$" $d/Sh_def_kind.f90
  grep -n "SUBROUTINE fringe_TEAPOTr\|SUBROUTINE NEWFACER(\|SUBROUTINE FACER(\|SUBROUTINE FRINGE_dipoleR\|SUBROUTINE wedger\|SUBROUTINE SSECH1R\|SUBROUTINE EDGER\|SUBROUTINE MULTIPOLE_FRINGER" $d/Sh_def_kind.f90
  grep -n "CALL FACE(EL%P,EL%BN,EL%H1,X,k)\|CALL FRINGE_dipole(EL%P,EL%BN,EL%FINT,EL%HGAP,1,X,k)\|CALL WEDGE(-EL%P%EDGE(1),X,k,EL2=EL)" $d/Sh_def_kind.f90 | head -3
  grep -n "X(2)=X(2)+(EL%DIR\*EL%CHARGE\*BN(1)\*H/2.0_dp)\*X(1)\*\*2" $d/Sh_def_kind.f90 | head -1
  grep -n "B=EL%CHARGE\*BN(1)" $d/Sh_def_kind.f90 | head -1
  grep -n "B1=EL2%P%DIR\*EL2%P%CHARGE\*EL2%BN(1)" $d/Sh_def_kind.f90 | head -1
  grep -n "IF(EL%DRIFTKICK) THEN" $d/Sh_def_kind.f90 | head -1
  grep -n "IF(J==1.AND.EL%BEND_FRINGE) THEN" $d/Sh_def_kind.f90 | head -1
done

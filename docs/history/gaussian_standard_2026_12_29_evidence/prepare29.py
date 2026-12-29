"""Use the selection harness with updated panel breakpoints and input masks."""
from pathlib import Path
import sys,subprocess,shutil
F=Path('docs/history/gaussian_selection_2026_12_28_evidence')
D=Path(sys.argv[1])
subprocess.run([sys.executable,str(F/'prepare.py'),str(D)],check=True)
for n in ('spills','half','inject','properties','endpoint','residual','fields','big','float32-check','store32','repeat32'):
    shutil.copy(F/f'{n}.jl',D)
def edit(n,repl):
    p=D/f'{n}.jl'
    s=p.read_text()
    for a,b in repl:
        assert a in s, (n,a)
        s=s.replace(a,b)
    p.write_text(s)
edit('probe',[('4eta<=ay*ay/v && radius[i]<=9 && 4eta<=ax*ax/v','2eta<=ay*ay/v && radius[i]<=14 && 2eta<=ax*ax/v')])
edit('consumer_resource_hook',[('4eta<=min(sx*sx,sy*sy)/v && x*x+y*y<=9v','2eta<=min(sx*sx,sy*sy)/v && x*x+y*y<=14v')])
edit('properties',[('q-4.5)/3.5','q-7)/3'),('4eta/(1-eta)','2eta/(1-eta)'),('(.25,6.),(.005,6.),(.25,1.)','(.4,8.),(.005,8.),(.4,1.)')])
edit('endpoint',[('T(4.5) : T(.25)','T(7.) : T(.5)'),('T(8.) : T(.5)','T(10.) : T(1.)'),('.25,.35,.5,1.,49.', '.5,.75,1.,2.,49.'),('4.5,6.,8.,17.,32.', '7.,8.,10.,17.,32.')])
edit('residual',[('.0003,.005,.25,1/3), r in (1.,2.99,3.,3.01,3.5,4.,6.)','.0003,.005,.025,.1,.199999,.2,.200001,.25,.3,1/3,.4,.5), r in (1.,2.99,3.,3.01,sqrt(12.),3.5,sqrt(14.),4.,sqrt(20.),6.)')])
edit('fields',[('for e in (.25','for e in (.024999,.025,.025001,.200001,.21,.235,.29,.299999,.300001,.25'),('3.5,3.9999','sqrt(12.),3.5,sqrt(14.),3.95,3.9999'),('4.0001,4.5','4.0001,sqrt(20.),4.5')])

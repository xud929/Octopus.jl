"""Read the previous Jacobian pairs. Optional argument: directory of new CPU TSVs."""
import csv, itertools, math, sys
from decimal import Decimal as D, getcontext
from pathlib import Path

def rows(p):
    with open(p) as f:
        return list(csv.DictReader(f, delimiter="\t"))

def index(rs,*keys):
    d = {tuple(r[k] for k in keys): r for r in rs}
    assert len(d) == len(rs)
    return d

old = index(rows("docs/history/trajectory_2026_12_27_evidence/ring.tsv"),
            "nst","skew","point","arm")
grid = sorted({k[0] for k in old}, key=int)
pairs = list(itertools.product(grid,("0.0","0.00390625"),("origin","offset")))
arms = ("production","compensated")
assert set(old) == {k+(a,) for k in pairs for a in arms}
def val(r,field):
    x = float(r[field])
    assert math.isfinite(x)
    return x

larger = []
for k in pairs:
    a,b = [old[k+(arm,)] for arm in arms]
    for r in (a,b):
        for dim in ("4","6"):
            assert val(r,"ratio"+dim)==val(r,"res"+dim)/val(r,"tol"+dim)
    if val(b,"jac_error") > val(a,"jac_error"):
        larger.append(k)
        print("larger", *k, *(f"{val(r,name):.8g}" for name in ("jac_error","ratio4","ratio6") for r in (a,b)))
assert len(larger) == 5
if len(sys.argv)==1:
    sys.exit(0)

# Differentiate the sector Hamiltonian analytically on the design orbit.
# x' = px, px' = -h^2 x + h pz, y' = py, z' = -h x.
# The zero-angle hard fringes have identity tangent at x=px=y=py=pz=0.
getcontext().prec = 85
def coeffs(d):
    h = D(math.pi/8)
    u = h*d
    s,c = u,D(1)
    for i in range(1,32):
        s += (-1)**i * u**(2*i+1)/math.factorial(2*i+1)
        c += (-1)**i * u**(2*i)/math.factorial(2*i)
    return h,s,c
def sector(v,coef,d):
    x,px,y,py,z,pz=v
    h,s,c=coef
    return (c*x+s/h*px+(1-c)/h*pz, c*px-h*s*x+s*pz,
            y+d*py,py,z-s*x-(1-c)/h*px+(s/h-d)*pz,pz)
def kick(v,strength):
    x,px,y,py,z,pz=v
    return x,px-strength*x,y,py+strength*y,z,pz
def analytic_origin(n,skew,j):
    v = tuple(D(i==j) for i in range(1,7))
    d1 = D(.5/(2-float(D(2)**(D(1)/3))))/n
    d2 = D(".5")/n - d1
    c1,c2 = coeffs(d1),coeffs(d2)
    for _ in range(8):
        for g in [D(".75"),D("-.75")]:
            k1,k2=2*d1*g,(1/D(n)-4*d1)*g
            for _ in range(n):
                v=sector(v,c1,d1)
                v=kick(v,k1)
                v=sector(v,c2,d2)
                v=kick(v,k2)
                v=sector(v,c2,d2)
                v=kick(v,k1)
                v=sector(v,c1,d1)
            x,px,y,py,z,pz=v
            v=x+px/4,px,y+py/4,py,z,pz
        x,px,y,py,z,pz=v
        v=x,px+skew*y,y,py+skew*x,z,pz
    return v

d=Path(sys.argv[1])
new = index(rows(d/"ring.tsv"),"T","nst","mode","point","arm")
attr = index(rows(d/"attribution.tsv"),"nst","mode","point","i","j")
expected = set()
origins,errors = 0,[]
for k in pairs:
    n,skew,point=k
    mode = "skew" if D(skew) else "plain"
    for arm,col in zip(arms,("production","both")):
        fresh=new["Float64",n,mode,point,arm]
        for name in ("jac_error","ratio4","ratio6"):
            assert val(fresh,name)==val(old[k+(arm,)],name)
        ix = n,mode,point,fresh["imax"],fresh["jmax"]
        expected.add(ix)
        r=attr[ix]
        assert abs(val(r,col))==val(fresh,"jac_error")
        if k in larger:
            print("peak", *ix, arm, *(f"{val(r,z):.8g}" for z in ("production","both","positive","negative")))
        if point=="origin":
            exact=analytic_origin(int(n),D(skew),int(ix[-1]))[int(ix[-2])-1]
            assert float(exact)==val(r,"exact")
            origins+=1
            # The reported signed errors should be displacements from the
            # analytic reference to rounded binary64 matrix entries.
            for z in ("production","both","positive","negative"):
                e=D(val(r,z))
                errors.append(abs((exact+e)-D(float(exact+e))))
assert set(attr)==expected
assert max(errors)<D("1e-28")
print("origin peak entries including repeats",origins,"max distance to binary64",f"{max(errors):.6g}")

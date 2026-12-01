#!/usr/bin/env python3
"""Generate independent MAD-X 5.09.03/PTC references for source translation.

Reference: PTC model=1, exact=true, time=false, totalpath=false, nocharge=true,
method=2|4 and the requested integration steps; no radiation or RF fringe.
The generator uses the *reported* current PTC tracking T coordinate directly
as Octopus z. The older 5.03.06 time=false output used the opposite sign.
Metrics/tolerances are owned by madx_translation_ptc.jl; this generator does
not judge Octopus. It records actual source hashes, samples, engine/log flags,
survey, complete tracking endpoints, Taylor matrices and available optics.

Dependencies (development only): Python 3, cpymad, numpy, toml; never imported
by Octopus. Run from any directory:
  python3 validation/madx_translation_reference.py --output /tmp/ptc.toml
  python3 validation/madx_translation_reference.py --esr /path/to/esr.seq \
      --hsr-zip /path/to/EIC-HSR-main.zip --output /tmp/full.toml

No environment variables are read. All command options are declared by
argparse. MAD-X child processes work in unique temporary directories.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import itertools
import math
from pathlib import Path
import re
import tempfile
import zipfile
import sys

import numpy as np
import cpymad
import cpymad.libmadx
from cpymad.madx import Madx
import toml


COORDINATES = ("x", "px", "y", "py", "t", "pt")
SURVEY_COLUMNS = ("s", "x", "y", "z", "theta", "phi", "psi")
PROTON_MASS_GEV = 0.93827208816  # current official PTC precision_constants
SOURCE_COMMIT = "3865cb633e66fb4cf53d2f37b00c919dbd6ab495"
HSR_ENTRY = "EIC-HSR-main/hi-2s/p-hiacc-275-10/hsr.madx"
SKIPPED_ANALYSES = {
    "twiss", "survey", "savebeta", "select", "set", "title", "print",
    "value", "show", "stop", "quit", "return", "write", "save",
}


def _finite(x):
    """Only native, finite values enter the portable reference artifact."""
    a = np.asarray(x, dtype=float)
    if not np.all(np.isfinite(a)):
        raise AssertionError(f"non-finite oracle values: {a}")
    return a.tolist()


def source_statements(text):
    """Location-preserving scanner used solely to suppress analysis commands.

    It does not resolve expressions or lattice definitions. MAD-X itself
    parses every retained statement. Quotes, line/block comments and balanced
    macro braces prevent nested semicolons from becoming top-level commands.
    """
    start = 0
    depth = 0
    quote = None
    comment = None
    clean = []
    index = 0
    while index < len(text):
        c = text[index]
        nxt = text[index:index + 2]
        if comment in ("!", "//"):
            clean.append("\n" if c == "\n" else " ")
            if c == "\n":
                comment = None
            index += 1
            continue
        if comment == "/*":
            if nxt == "*/":
                clean.extend("  "); index += 2; comment = None
            else:
                clean.append("\n" if c == "\n" else " "); index += 1
            continue
        if quote:
            clean.append(c)
            if c == quote:
                quote = None
            index += 1
            continue
        if c in ("'", '"'):
            quote = c
        elif c == "!":
            comment = "!"; clean.append(" "); index += 1; continue
        elif nxt in ("//", "/*"):
            comment = nxt; clean.extend("  "); index += 2; continue
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth < 0:
                raise ValueError("unbalanced closing brace in source")
        clean.append(c)
        if c == ";" and depth == 0:
            yield "".join(clean), text.count("\n", 0, start) + 1
            clean = []; start = index + 1
        index += 1
    if quote or comment == "/*" or depth:
        raise ValueError("unterminated string, block comment or macro")
    if "".join(clean).strip():
        raise ValueError("unterminated MAD-X statement")


def pre_match_source(text):
    """Keep construction commands; suppress whole MATCH and analysis bodies."""
    out, skipped = [], []
    in_match = False
    for statement, line in source_statements(text):
        token = re.match(r"\s*([\w.]+)", statement)
        if token is None:
            continue
        command = token.group(1).lower()
        if command == "match":
            if in_match:
                raise ValueError("nested MATCH")
            in_match = True
            skipped.append(dict(command="match", line=line))
            continue
        if in_match:
            if command == "endmatch":
                in_match = False
            continue
        if command in SKIPPED_ANALYSES or re.search(r":\s*macro\b", statement, re.I):
            skipped.append(dict(command=command, line=line))
            continue
        out.append(statement)
    if in_match:
        raise ValueError("unclosed MATCH")
    return "\n".join(out) + "\n", skipped


def portable_source(sample):
    """One stable coasting DBA cell, with independently varied active fields."""
    p = sample
    # Fixed normalized magnetic strengths follow the existing validated U2
    # fixture. The added fields test source conversion rather than fixture
    # builders: Julia must parse and emit these same MAD-X definitions.
    return f'''! seeded source-translation/PTC witness
beam,mass={PROTON_MASS_GEV:.17g},charge={p['charge']:.17g},energy=3;
kh={p['hkick']:.17g}; kv={p['vkick']:.17g};
ks={p['k2']:.17g}; vrf={p['rf_voltage_MV']:.17g};
vcrab={p['crab_voltage_MV']:.17g};
d:drift,l=.6;
b:sbend,l=1,angle=.2;
qf:quadrupole,l=.35,k1=1.5;
qd:quadrupole,l=.25,k1=-1.1;
sx:sextupole,l=.17,k2:=ks;
hk:hkicker,l=.23,kick:=kh;
vk:vkicker,l=.19,kick:=kv;
rf:rfcavity,l=.31,volt:=vrf,freq=20,lag={p['rf_lag']:.17g};
cc:crabcavity,l=.37,volt:=vcrab,freq=30,lag={p['crab_lag']:.17g},tilt={p['crab_tilt']:.17g};
cell:line=(qd,d,b,d,qf,sx,hk,vk,rf,cc,d,b,d,qd);
use,period=cell;
match; vary,name=kh; constraint,range=qf,betx=1; endmatch;
survey;
twiss;
'''


def samples(count, seed, full=False):
    """Store every actual draw. First four pin zeros and both polarities."""
    rng = np.random.Generator(np.random.PCG64(seed))
    for i in range(count):
        zero = i == 0
        sign = -1.0 if i % 2 else 1.0
        scale = 0.05 if full else 1.0
        voltage = 0.0 if zero else sign * rng.uniform(.03, .25) * scale
        # Alternate stable-phase families and unconstrained phase draws.
        lag = (.5 if voltage >= 0 else 0.0) + rng.uniform(-.015, .015)
        if i % 5 == 4:
            lag = rng.uniform(-.5, .5)
        yield dict(
            index=i, charge=-1.0 if i % 3 == 1 else 1.0,
            hkick=0.0 if zero else rng.uniform(-2e-5, 2e-5) * scale,
            vkick=0.0 if zero else rng.uniform(-2e-5, 2e-5) * scale,
            k2=0.0 if zero else rng.uniform(-12.0, 12.0),
            rf_voltage_MV=voltage, rf_lag=lag,
            crab_voltage_MV=0.0 if zero else rng.uniform(-.015, .015) * scale,
            crab_lag=rng.uniform(-.5, .5), crab_tilt=0.0 if i % 2 else .17,
        )


def particle_set(full=False,full_step=2e-6):
    """Finite amplitudes plus central Jacobian probes at the origin."""
    scale = 1e-5 if full else 2e-3
    points = [np.zeros(6), np.array([scale, .2*scale, -2*scale, -.1*scale, .003, 2e-4]),
              np.array([-2*scale, -.1*scale, scale, .3*scale, -.002, -3e-4])]
    # Over a 3.8 km ring, independent ~1e-13 endpoint roundoff divided by
    # 2e-8 produced a spurious 1.9e-6 Jacobian discrepancy despite 2.6e-11
    # Taylor-map agreement. A 2e-8/2e-7/2e-6 measured step ladder resolves
    # the noise without changing any comparison tolerance.
    step = full_step if full else 1e-7
    for axis in range(6):
        p = np.zeros(6); p[axis] = step
        points.extend((p, -p))
    return [p.tolist() for p in points], step


def endpoint_tables(mad, length, count):
    rows = {}
    witness = {}
    for table_name in ("trackone", "tracksumm"):
        table = mad.table[table_name]
        turn, spos = np.asarray(table.turn), np.asarray(table.s)
        completed = np.flatnonzero((turn == 1) & (np.abs(spos - length) <= 2e-9 * max(1.0, length)))
        for row in completed:
            key = int(table.number[row])
            vector = np.array([table[c][row] for c in COORDINATES], dtype=float)
            if key in rows and not np.array_equal(rows[key], vector):
                raise AssertionError(f"published endpoints disagree for particle {key}")
            rows[key] = vector
            witness[key] = dict(table=table_name, turn=float(turn[row]), s=float(spos[row]))
    if set(rows) != set(range(1, count + 1)):
        raise AssertionError(f"lost or missing particles: requested {count}, got {sorted(rows)}")
    return [_finite(rows[k]) for k in range(1, count + 1)], [witness[k] for k in range(1, count + 1)]


def log_configuration(log, method, nst):
    text = log.read_text(errors="replace")
    got_method = re.findall(r"Default integration method\s+(\d+)", text)
    got_steps = re.findall(r"Default integration steps\s+(\d+)", text)
    if not got_method or set(map(int, got_method)) != {method}:
        raise AssertionError("PTC did not record requested method")
    if not got_steps or set(map(int, got_steps)) != {nst}:
        raise AssertionError("PTC did not record requested integration steps")
    flags = {}
    for flag, expected in (("EXACT_MODEL", "TRUE"), ("TIME", "FALSE"),
                           ("FRINGE", "FALSE"), ("RADIATION", "FALSE"),
                           ("STOCHASTIC", "FALSE"), ("TOTALPATH", "0")):
        found = re.findall(rf"\b{flag}\s*=\s*(TRUE|FALSE|\d+)", text)
        if not found or set(found) != {expected}:
            raise AssertionError(f"PTC recorded {flag}={found}, expected {expected}")
        flags[flag] = expected
    charge = re.findall(r"\n\s*charge\s+([-+\d.Ee]+)", text)
    if not charge or any(float(c) != 1.0 for c in charge):
        raise AssertionError(f"PTC nocharge default not actually recorded: {charge}")
    return dict(method=method, nst=nst, effective_charge=1.0, flags=flags)


def oracle(source_path, sequence, work, method, nst, sample=None, overrides="", full=False,
           twiss_guess=None, initial_optics=False,full_difference_step=2e-6):
    """Run one isolated current-engine oracle and verify its recorded choices."""
    work.mkdir(parents=True, exist_ok=True)
    log = work / "madx.log"
    starts, step = particle_set(full,full_step=full_difference_step)
    result = dict(sequence=sequence, method=method, nst=nst,
                  initial=starts, difference_step=step)
    with log.open("wb") as stream:
        mad = Madx(stdout=stream,stderr=stream)
        try:
            result["engine_version"] = str(mad.version)
            if "5.09.03" not in result["engine_version"]:
                raise RuntimeError("reference orientation is pinned to MAD-X 5.09.03; qualify another version explicitly")
            mad.chdir(str(source_path.parent))
            mad.input("option,-echo,-info,-warn;")
            mad.call(str(source_path))
            if overrides:
                mad.input(overrides)
            mad.input(f"use,period={sequence};")
            mad.chdir(str(work))
            mad.input("select,flag=survey,clear;survey;")
            table = mad.table.survey
            result["length"] = float(table.s[-1])
            result["survey"] = dict(name=[str(v) for v in table["name"]],
                **{c: _finite(table[c]) for c in SURVEY_COLUMNS})
            beam = mad.sequence[sequence].beam
            result["beam"] = {key:float(getattr(beam,key)) for key in ("energy","mass","charge","pc","beta","gamma","bv")}
            if sample is not None:
                names=("ch01_7","cv01_7","sf01_7","rf0","rf_crab") if full else ("hk","vk","sx","rf","cc")
                hk,vk,sx,rf,cc=(mad.elements[name] for name in names)
                consumed=dict(hkick=float(hk.kick),vkick=float(vk.kick),k2=float(sx.k2),
                    rf_voltage_MV=float(rf.volt),rf_lag=float(rf.lag),
                    crab_voltage_MV=float(cc.volt),crab_lag=float(cc.lag))
                if not full:
                    consumed.update(charge=float(beam.charge),crab_tilt=float(cc.tilt))
                for key,value in consumed.items():
                    if not np.isclose(value,sample[key],atol=1e-18,rtol=2e-14):
                        raise AssertionError(f"source did not consume {key}={sample[key]}: read {value}")
                result["consumed_source_fields"]=consumed
            mad.input(f"ptc_create_universe;ptc_create_layout,model=1,method={method},nst={nst},exact=true,time=false;")
            for p in starts:
                mad.input("ptc_start," + ",".join(f"{c}={v:.17g}" for c,v in zip(COORDINATES,p)) + ";")
            # The HSR's intentional 25 mrad frame rotation exceeds PTC's
            # default angular aperture. The comparison concerns maps; use
            # explicit broad bounds. cpymad's command schema exposes defaults,
            # not the last executed command's array; do not mislabel it as a
            # readback. HSR completion through the 25 mrad patch witnesses
            # that the restrictive default angular bound was not used.
            mad.input("ptc_track,icase=6,closed_orbit=false,turns=1,element_by_element,onetable,maxaper={1,1,1,1,10,1};ptc_track_end;")
            result["tracking_aperture_request"]=[1.,1.,1.,1.,10.,1.]
            ends, endpoint_witnesses = endpoint_tables(mad, result["length"], len(starts))
            result["final"] = ends
            result["endpoint_witnesses"] = endpoint_witnesses
            finite_matrix = np.column_stack([(np.array(ends[3+2*i])-np.array(ends[4+2*i]))/(2*step) for i in range(6)])
            result["origin_difference_matrix"] = finite_matrix.tolist()
            # Every table is new in this isolated engine; a failed calculation
            # cannot accidentally pick up a preceding scenario's optics.
            active_rf = any(abs(float(e.volt)) > 0 for e in mad.sequence[sequence].expanded_elements
                            if e.base_type.name in ("rfcavity", "crabcavity"))
            icase = 6 if active_rf else 5
            try:
                guess="" if twiss_guess is None else ","+",".join(
                    f"{key}={value:.17g}" for key,value in zip(COORDINATES[:4],twiss_guess))
                initial=",betx=3,bety=4,alfx=.2,alfy=-.15" if initial_optics else ""
                mad.input(f"ptc_twiss,icase={icase},no=1,closed_orbit={str(not initial_optics).lower()},rmatrix{guess}{initial};")
                t = mad.table.ptc_twiss
                if len(t.s) == 0 or abs(float(t.s[-1])-result["length"]) > 2e-8:
                    raise ValueError("PTC_TWISS has no completed lattice-end row")
                matrix = np.array([[t[f"re{i}{j}"][-1] for j in range(1,7)] for i in range(1,7)])
                beta = np.array([[t[f"beta{i}{j}"][0] for j in range(1,4)] for i in range(1,4)])
                alpha = np.array([[t[f"alfa{i}{j}"][0] for j in range(1,4)] for i in range(1,4)])
                result["twiss"] = dict(status="available",icase=icase,matrix=_finite(matrix),
                    point=_finite([t[c][0] for c in COORDINATES]),
                    point_end=_finite([t[c][-1] for c in COORDINATES]),
                    beta=_finite(beta),alpha=_finite(alpha),
                    dispersion=_finite([t[f"disp{i}"][0] for i in range(1,5)]),
                    tunes=_finite([t[f"mu{i}"][-1] for i in range(1,4)]))
                if twiss_guess is not None:
                    result["twiss"]["requested_initial_guess"]=list(twiss_guess)
                if initial_optics:
                    result["twiss"]["kind"]="initial value"
                    result["twiss"]["beta_end"]=_finite([[t[f"beta{i}{j}"][-1] for j in range(1,4)] for i in range(1,4)])
                    result["twiss"]["alpha_end"]=_finite([[t[f"alfa{i}{j}"][-1] for j in range(1,4)] for i in range(1,4)])
            except Exception as error:
                # PTC can terminate its process on an unstable periodic
                # search (Fortran's interactive pause sees EOF). Tracking
                # already completed and is retained; periodic optics has
                # an explicit unavailable/engine-failure receipt.
                result["twiss"] = dict(status="unavailable",icase=icase,
                    reason=f"{type(error).__name__}: {error}")
            try:
                mad.input("ptc_end;")
            except Exception:
                if result["twiss"]["status"]!="unavailable":
                    raise
        finally:
            mad.quit()
    result["recorded_configuration"] = log_configuration(log, method, nst)
    layout_log=log.read_text(errors="replace")
    end_match=re.search(r"After\s+end:\s*([-+\d.Ee]+)\s+([-+\d.Ee]+)\s+([-+\d.Ee]+)",layout_log)
    if end_match is None:
        raise AssertionError("PTC layout did not publish its geometric endpoint")
    ptc_endpoint=np.array([float(value) for value in end_match.groups()])
    survey_endpoint=np.array([result["survey"][c][-1] for c in ("x","y","z")])
    if not np.allclose(ptc_endpoint,survey_endpoint,rtol=0,atol=3e-9):
        raise AssertionError(f"PTC and MAD-X geometric endpoints disagree: {ptc_endpoint-survey_endpoint}")
    result["recorded_geometry"]=dict(ptc_layout_endpoint=ptc_endpoint.tolist(),
        madx_survey_endpoint=survey_endpoint.tolist(),max_abs_difference=float(max(abs(ptc_endpoint-survey_endpoint))))
    if result["twiss"]["status"]=="unavailable":
        result["twiss"]["engine_log_tail"]=log.read_text(errors="replace")[-6500:]
    if sample is not None:
        result["sample"] = sample
    return result


def source_hash(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def extract_hsr(archive,root):
    """Prevent archive traversal for developer-supplied input too."""
    root.mkdir(parents=True)
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            target=(root/info.filename).resolve()
            if root.resolve() not in target.parents and target != root.resolve():
                raise ValueError("unsafe archive member")
        z.extractall(root)


def prepare_hsr(archive, root):
    extract_hsr(archive,root)
    receipts=[]
    for path in sorted(root.rglob("*.madx")):
        original_hash=source_hash(path)
        processed,skipped=pre_match_source(path.read_text())
        path.write_text(processed)
        receipts.append(dict(path=str(path.relative_to(root)),sha256=original_hash,
                             skipped=skipped))
    return root/HSR_ENTRY,receipts


def full_overrides(sample):
    # These ESR declarations were identified from the supplied source, not
    # inferred from the file name. They are independently resolved by MAD-X.
    return f'''ch01_7->kick={sample['hkick']:.17g};
cv01_7->kick={sample['vkick']:.17g};
ksf01_7={sample['k2']:.17g};
volt_rf={sample['rf_voltage_MV']:.17g};
rf0->lag={sample['rf_lag']:.17g};
rf_crab->volt={sample['crab_voltage_MV']:.17g};
rf_crab->lag={sample['crab_lag']:.17g};
'''


def invalid_hsr_receipt(archive,root):
    """Reproduce the archive's missing low-energy line in unfiltered MAD-X."""
    extract_hsr(archive,root)
    entry="EIC-HSR-main/lo-8s-2s/041-05-collision/hsr.madx"
    log=root/"original-madx.log"
    record=dict(status="invalid source",archive_sha256=source_hash(archive),entry=entry)
    with log.open("wb") as out:
        mad=Madx(stdout=out,stderr=out)
        record["version"]=str(mad.version)
        mad.chdir(str((root/entry).parent))
        mad.input("option,-echo,-info;")
        try:
            mad.call("hsr.madx")
        except Exception as error:
            record["exception"]=f"{type(error).__name__}: {error}"
        finally:
            try:
                mad.quit()
            except Exception:
                pass
    text=log.read_text(errors="replace")
    if "line contains unknown element: ir12_lo" not in text:
        raise AssertionError("expected invalid low-energy source was not independently reproduced")
    record["log_tail"]=text[-6000:]
    record["log_sha256"]=source_hash(log)
    return record


def map_batch(entry,sequence,points,work,method,nst):
    """PTC-only map evaluations for the optional orbit solver, not a match.

    Missing endpoints are returned as missing candidates so a rejected
    line-search step is recorded honestly; production reference tracking
    continues to require every requested particle to complete.
    """
    work.mkdir(parents=True)
    result={}
    with (work/"madx.log").open("wb") as stream:
        mad=Madx(stdout=stream,stderr=stream)
        try:
            mad.chdir(str(entry.parent));mad.input("option,-echo,-info,-warn;")
            mad.call(str(entry));mad.input(f"use,period={sequence};")
            length=float(mad.sequence[sequence].length)
            mad.chdir(str(work))
            mad.input(f"ptc_create_universe;ptc_create_layout,model=1,method={method},nst={nst},exact=true,time=false;")
            for point in points:
                p=list(point)+[0.,0.]
                mad.input("ptc_start,"+",".join(f"{key}={value:.17g}" for key,value in zip(COORDINATES,p))+";")
            mad.input("ptc_track,icase=6,closed_orbit=false,turns=1,element_by_element,onetable,maxaper={1e6,1e6,1e6,1e6,1e6,1e6};ptc_track_end;")
            for name in ("trackone","tracksumm"):
                table=mad.table[name]
                rows=np.flatnonzero((np.asarray(table.turn)==1)&(abs(np.asarray(table.s)-length)<1e-6))
                for row in rows:
                    result[int(table.number[row])-1]=np.array([table[key][row] for key in COORDINATES])
            mad.input("ptc_end;")
        finally:
            try:
                mad.quit()
            except Exception:
                pass
    return result


def refine_transverse_orbit(entry,sequence,root,method,nst):
    """Damped Newton on the unchanged PTC map, before retrying PTC_TWISS."""
    orbit=np.zeros(4)
    iterations=[]
    status="iteration limit"
    for iteration in range(24):
        step=1e-6
        points=[orbit.copy()]
        for axis in range(4):
            p=orbit.copy();p[axis]+=step;points.append(p)
            p=orbit.copy();p[axis]-=step;points.append(p)
        out=map_batch(entry,sequence,points,root/f"{iteration:02d}_derivative",method,nst)
        if len(out)!=9:
            status="invalid derivative trajectory";break
        residual=out[0][:4]-orbit
        norm=float(np.linalg.norm(residual,np.inf))
        record=dict(iteration=iteration,orbit=orbit.tolist(),residual=residual.tolist(),norm=norm)
        iterations.append(record)
        if norm<1e-10:
            status="converged";break
        matrix=np.column_stack([(out[1+2*i][:4]-out[2+2*i][:4])/(2*step) for i in range(4)])-np.eye(4)
        direction=np.linalg.solve(matrix,-residual)
        scales=2.**(-np.arange(10))
        trials=[orbit+alpha*direction for alpha in scales]
        outputs=map_batch(entry,sequence,trials,root/f"{iteration:02d}_backtracking",method,nst)
        accepted=False
        for i,alpha in enumerate(scales):
            if i in outputs and np.linalg.norm(outputs[i][:4]-trials[i],np.inf)<norm*(1-1e-4*alpha):
                record["accepted_scale"]=float(alpha)
                orbit=trials[i];accepted=True;break
        if not accepted:
            status="backtracking failed";break
    return dict(status=status,orbit=orbit.tolist(),iterations=iterations,
                derivative_step=1e-6,residual_tolerance=1e-10,
                max_iterations=24,backtracking_scales=(2.**(-np.arange(10))).tolist())


def patch_witnesses(root,method,nst):
    """Current PTC frame signs and absolute path offsets, independently."""
    result=[]
    definitions=(
        ("translation","translation,dx=.03,dy=-.02,ds=.1"),
        ("yrotation","yrotation,angle=.025"),
        ("xrotation","xrotation,angle=.02"),
        ("srotation","srotation,angle=.17"),
    )
    points=[[.002,.004,-.003,.002,.004,.001],[.01,0.,.02,0.,0.,-.002]]
    for name,definition in definitions:
        work=root/name;work.mkdir(parents=True)
        source=f"beam,mass={PROTON_MASS_GEV:.17g},charge=1,energy=3;el:{definition};lat:line=(el);use,period=lat;"
        with (work/"madx.log").open("wb") as stream:
            mad=Madx(stdout=stream,stderr=stream)
            try:
                mad.chdir(str(work));mad.input("option,-echo,-info,-warn;"+source)
                mad.input(f"ptc_create_universe;ptc_create_layout,model=1,method={method},nst={nst},exact=true,time=false;")
                for point in points:
                    mad.input("ptc_start,"+",".join(f"{key}={value:.17g}" for key,value in zip(COORDINATES,point))+";")
                mad.input("ptc_track,icase=6,closed_orbit=false,turns=1,element_by_element,onetable,maxaper={1,1,1,1,10,1};ptc_track_end;")
                final,witness=endpoint_tables(mad,0.,len(points))
                mad.input("ptc_end;")
            finally:
                mad.quit()
        result.append(dict(name=name,source=source,initial=points,final=final,endpoint_witnesses=witness,
                           recorded_configuration=log_configuration(work/"madx.log",method,nst)))
    return result


def generate(args):
    root=Path(tempfile.mkdtemp(prefix="octopus-madx-translation-oracle-"))
    result=dict(format_version=1,seed=args.seed,random_generator="numpy.PCG64",
                source_commit=SOURCE_COMMIT,coordinate_convention="MAD-X 5.09.03 PTC_TRACK totalpath=0: (x,px,y,py,T,PT)=(x,px,y,py,z,delta)",
                proton_mass_GeV=PROTON_MASS_GEV,
                generator_versions=dict(python=sys.version,cpymad=cpymad.__version__,numpy=np.__version__,
                    libmadx_sha256=source_hash(Path(cpymad.libmadx.__file__))),cases=[])
    result["generation_request"]=dict(portable_cases=args.cases,full_esr_cases=args.full_cases if args.esr else 0,
        all_hsr=args.all_hsr,refine_hsr_orbits=args.refine_hsr_orbits,method=args.method,nst=args.nst,
        full_difference_step=args.full_difference_step)
    if args.source_root:
        source_root=Path(args.source_root).expanduser().resolve()
        result["source_files"]=[dict(path=path,sha256=source_hash(source_root/path)) for path in (
            "src/madx_ptc_module.f90","src/madx_ptc_track_run.f90","src/madx_ptc_twiss.f90","src/survey.f90",
            "libs/ptc/src/Sh_def_kind.f90","libs/ptc/src/Sn_mad_like.f90",
            "libs/ptc/src/a_scratch_size.f90")]
    surveyed={}
    def record_case(case):
        signature=hashlib.sha256(json.dumps(case["survey"],sort_keys=True).encode()).hexdigest()
        if signature in surveyed:
            case["survey_case"]=surveyed[signature]
            del case["survey"]
        else:
            surveyed[signature]=case["id"]
        result["cases"].append(case)
    for i,sample in enumerate(samples(args.cases,args.seed)):
        source=portable_source(sample)
        filtered,skipped=pre_match_source(source)
        work=root/f"portable_{i:03d}"
        work.mkdir()
        sourcepath=work/"source.madx"
        sourcepath.write_text(filtered)
        case=oracle(sourcepath,"cell",work/"run",args.method,args.nst,sample=sample)
        case.update(id=f"portable_{i:03d}",kind="portable",source=source,
                    source_sha256=hashlib.sha256(source.encode()).hexdigest(),skipped=skipped)
        record_case(case)
        print(case["id"],case["twiss"]["status"],flush=True)
    if args.esr:
        original=Path(args.esr).expanduser().resolve()
        source=original.read_text()
        filtered,skipped=pre_match_source(source)
        for i,sample in enumerate(samples(args.full_cases,args.seed+1,full=True)):
            # The original ESR beam/tilt are not varied; exclude unused draws
            # rather than printing requests that the source never read.
            sample.pop("charge");sample.pop("crab_tilt")
            if i==0:
                sample["rf_lag"]=.5;sample["crab_lag"]=0.
            work=root/f"esr_{i:03d}";work.mkdir()
            # Source file is appended with deliberate source-level field
            # assignments so the translator and oracle see identical input.
            overrides=full_overrides(sample) if i else ""
            sourcepath=work/"source.madx"
            sourcepath.write_text(filtered+overrides)
            case=oracle(sourcepath,"ring",work/"run",args.method,args.nst,sample=sample,full=True,
                        full_difference_step=args.full_difference_step)
            case.update(id=f"esr_{i:03d}",kind="esr",source_path=str(original),
                        source_sha256=source_hash(original),source_append=overrides,skipped=skipped)
            record_case(case)
            print(case["id"],case["twiss"]["status"],flush=True)
    if args.hsr_zip:
        archive=Path(args.hsr_zip).expanduser().resolve()
        entry,receipts=prepare_hsr(archive,root/"hsr_source")
        result["hsr_original_sources"]=receipts
        if args.all_hsr:
            entries=[p for p in sorted((root/"hsr_source").rglob("hsr.madx"))
                     if len(p.relative_to(root/"hsr_source").parts)>2
                     and "041-05-collision" not in str(p)]
        else:
            entries=[entry]
        for i,entry in enumerate(entries):
            # The final top-level USE chooses the full line; range USEs
            # earlier in a driver are construction commands retained above.
            uses=re.findall(r"\buse\s*,\s*sequence\s*=\s*([\w.]+)",entry.read_text(),re.I)
            if not uses:
                raise ValueError(f"no selected sequence in {entry}")
            sequence=uses[-1]
            case=oracle(entry,sequence,root/f"hsr_{i:02d}",args.method,args.nst,full=True,
                        full_difference_step=args.full_difference_step)
            if case["twiss"]["status"]!="available" and args.refine_hsr_orbits:
                failure=case["twiss"]
                refinement=refine_transverse_orbit(entry,sequence,root/f"hsr_{i:02d}_orbit",args.method,args.nst)
                retried=oracle(entry,sequence,root/f"hsr_{i:02d}_twiss_retry",args.method,args.nst,full=True,
                    twiss_guess=refinement["orbit"],initial_optics=refinement["status"]!="converged",
                    full_difference_step=args.full_difference_step)
                if not np.array_equal(np.array(case["final"]),np.array(retried["final"])):
                    raise AssertionError("orbit-reference retry changed source tracking")
                case["twiss"]=retried["twiss"]
                case["periodic_initial_failure"]=failure
                case["orbit_refinement"]=refinement
            case.update(id=f"hsr_{i:02d}",kind="hsr",source_path=str(archive),
                        source_sha256=source_hash(archive),archive_entry=str(entry.relative_to(root/"hsr_source")))
            record_case(case)
            print(case["id"],case["twiss"]["status"],case["archive_entry"],flush=True)
        result["invalid_inputs"]=[invalid_hsr_receipt(archive,root/"hsr_invalid_original")]
    result["patch_witnesses"]=patch_witnesses(root/"patch_witnesses",args.method,args.nst)
    out=Path(args.output).expanduser().resolve()
    out.parent.mkdir(parents=True,exist_ok=True)
    temporary=out.with_suffix(out.suffix+".partial")
    temporary.write_text(toml.dumps(result))
    temporary.replace(out)
    print(f"wrote {len(result['cases'])} cases to {out}; raw engine logs: {root}",flush=True)


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--output",required=True)
    p.add_argument("--cases",type=int,default=32)
    p.add_argument("--full-cases",type=int,default=8)
    p.add_argument("--seed",type=int,default=261129)
    p.add_argument("--method",type=int,choices=(2,4),default=4)
    p.add_argument("--nst",type=int,default=8)
    p.add_argument("--full-difference-step",type=float,default=2e-6,help="finite-difference stencil for full ESR/HSR tracking")
    p.add_argument("--esr")
    p.add_argument("--hsr-zip")
    p.add_argument("--all-hsr",action="store_true",help="run every valid supplied HSR scenario, not just the275GeV representative")
    p.add_argument("--refine-hsr-orbits",action="store_true",help="retry failed HSR periodic references using PTC-map damped Newton, or initial-value optics")
    p.add_argument("--source-root",help="optional official MAD-X checkout for source-file hashes")
    a=p.parse_args()
    if a.cases<0 or a.full_cases<1 or a.nst<1:
        p.error("nonnegative --cases and positive --full-cases/--nst required")
    if not math.isfinite(a.full_difference_step) or a.full_difference_step<=0:
        p.error("--full-difference-step must be finite and positive")
    if not (a.esr or a.hsr_zip) and a.full_difference_step!=2e-6:
        p.error("nondefault --full-difference-step requires --esr or --hsr-zip")
    if (a.all_hsr or a.refine_hsr_orbits) and not a.hsr_zip:
        p.error("--all-hsr/--refine-hsr-orbits require --hsr-zip")
    if not a.esr and a.full_cases!=8:
        p.error("nondefault --full-cases requires --esr")
    if a.cases==0 and not (a.esr or a.hsr_zip):
        p.error("at least one lattice population is required")
    generate(a)

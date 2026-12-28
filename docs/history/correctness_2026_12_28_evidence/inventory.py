import sys,pathlib,re,collections
patterns = dict(geometry=r'\bsurvey\(|_survey_walk!|MADXSurveyConsistencyContract|_runtime_arc_length',maps=r'ChromaticityKick|XYCoupling|LumpedRad|chromaticity_kick|xy_coupling|lumped_radiation|_check_turn_coupling',precision=r'_as_numeric_type|_numeric_type_holds|_as_number_or_expression|_stamp_numeric_type!|\bBigFloat\b|big"|_typed_spec_params|_fixed_tuple|_harmonic_tuple|_strong_tuple|_linear6d_tuple',runtime=r'\btrack!\(|CompositeLine|_linearizable|one_turn_matrix\(|\banalyze\(|_reject_task_only_tracking|_requires_tracking_task',swap=r'BeamSwapAction|_copy_rep!|_admit_storage!|_release_storage!|_ADMITTED_STORAGE|_coordinate_storage_ids')
for name,pat in patterns.items():
    lines=[]; titles=set()
    for folder in ('src','ext','test','validation','examples','profiling'):
        for f in sorted(pathlib.Path(folder).rglob('*.jl')):
            title=''
            for i,l in enumerate(f.read_text().splitlines(),1):
                if l.startswith(('@testset','if _lane_gate')):title=l.strip()
                if re.search(pat,l):
                    lines.append(f'{f}:{i}: {l.strip()}')
                    if title:titles.add(f'{f} {title}')
    for suffix,ll in [('hits',lines),('sets',sorted(titles))]:pathlib.Path(sys.argv[1],name+'.'+suffix).write_text('\n'.join(ll)+'\n')
    print(name,len(lines),len(titles))

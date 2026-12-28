"""Drive the release-only Godot reviews in series. No live pilot profile is used."""
import argparse,shutil
from job import W,call
import subprocess

SUITE=[
    ["station","--test-stand",1280],
    ["service","--career-test --service",1920],
    ["legacy","--verify-flight",1280],
    ["bay","--hangar-test --low-fx",1280],
    ["story","--career-test",1920],
    ["train","--career-test --free-test",1920],
    ["practice","--career-test --practice --low-fx",1280],
    ["flight","--career-review --cockpit --crossings --fine",1920],
    ["photos","--career-review --studio --departures --fine",1920],
    ["meter","--career-review --performance",1920],
    ["default","--career-review --details",1920],
    ["hit_nf","--impact",1920],
    ["hit_kx","--impact --kx-test",1920],
    ["hit_vx","--impact --vx-test",1920],
    ["speed70","--career-review --bench --low-fx",1280],
    ["speed","--career-review --bench",1920],
    ["speed_fine","--career-review --bench --fine",1920],
]

def run(tag,args,width):
    work=W/'work'
    stage=work/'ship'
    exe=stage/'Nightfalcon.exe'
    assert exe.is_file() and exe.with_suffix('.pck').is_file()
    out=work/'cert'/('release_'+tag)
    out.mkdir(parents=True,exist_ok=True)
    before={p.name:p.stat().st_mtime_ns for p in stage.glob('*.png')}
    log=work/('release_'+tag+'.log')
    cmd=[exe,'--audio-driver','Dummy','--single-threaded-scene','--disable-vsync','--max-fps','30',
        '--position','-4300,-2200','--resolution',f'{width}x{width*9//16}','--fixed-fps','30',
        '--quit-after','12000','--',*args.split()]
    with log.open('w',encoding='utf8') as f:
        process=call(cmd,stdout=f,stderr=subprocess.STDOUT,cwd=W,timeout=240)
    text=log.read_text('utf8',errors='replace')
    assert process.returncode==0 and 'ERROR' not in text and 'WARNING:' not in text,log.name
    marker={'station':'BENCH_QA','legacy':'FLIGHT_VERIFY','bay':'NATIVE_REVIEW true'}.get(tag,'CRASH_REVIEW true' if tag.startswith('hit_') else 'CAREER_CHECK true')
    assert marker in text,log.name
    if tag in ['station','legacy']:assert '"ok":true' in text,log.name
    for shot in stage.glob('*.png'):
        if before.get(shot.name)!=shot.stat().st_mtime_ns:shutil.copy2(shot,out/shot.name)
    print(tag,marker,flush=True)
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--case',action='append',choices=[row[0] for row in SUITE],help='Run only the named review(s)')
    options=parser.parse_args()
    for row in SUITE:
        if not options.case or row[0] in options.case:run(*row)

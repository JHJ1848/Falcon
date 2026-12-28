"""Assemble the already-tested Windows release and archive its runtime files and licenses."""
from job import W
from release import build, channel
import hashlib,zipfile,shutil,json,time
from pathlib import Path
A=W/'artifacts'
B=W/'builds'/'Nightfalcon'
T=W/'work'/'ship'
C=W/'checks'/'career'
C.mkdir(exist_ok=True,parents=True)
archive=A/'Nightfalcon_Windows.zip'
prev=W/'work'/'pre_career'/'release'
target='windows-x86_64'
def sha(path):
    with path.open('rb') as h:return hashlib.file_digest(h,'sha256').hexdigest()

def verify():
    results={}
    stamps=(T/'Nightfalcon.pck').stat().st_mtime
    cases={'legacy':'FLIGHT_VERIFY','station':'BENCH_QA','bay':'NATIVE_REVIEW true'}
    for tag in ['story','practice','train','service','photos','meter','default','flight','speed70','speed','speed_fine']:
        cases[tag]='CAREER_CHECK true'
    for tag in ['hit_nf','hit_kx','hit_vx']:cases[tag]='CRASH_REVIEW true'
    for case,token in cases.items():
        src=W/'work'/('release_'+case+'.log')
        text=src.read_text(encoding='utf8')
        assert src.stat().st_mtime>=stamps,(case,'outdated log')
        assert token in text and 'ERROR' not in text and 'WARNING:' not in text,case
        if case in ['legacy','station']:assert '"ok":true' in text,case
        if case=='story':assert 'GARAGE 27 / 27' in text,case
        if case=='train':assert 'FLIER true' in text,case
        if case=='flight':assert text.count('DEMO ')==9,case
        if case=='practice':assert 'RECOVERY one shot' in text,case
        if case.startswith('speed'):assert text.count('BENCH ')==3,case
        results[case]={'verified':token,'captures':len(list((W/'work/cert'/('release_'+case)).glob('*.png')))}
        shutil.copyfile(src,C/(case+'.log'))
    for tag in ['handling_matrix','freeEnvelopeTurn','freeEnvelopeTerrainFirst','freeEnvelopeCenter','faces2_hull','faces2_fracture']:
        # Independent development audits are archived separately from the 17 build checks.
        extra=W/'work'/(tag+'.log')
        if extra.is_file():shutil.copyfile(extra,C/(tag+'.log'))
    migration=W/'work/migration_cert.log'
    if migration.is_file():
        recovery=migration.read_text('utf8')
        assert all(x in recovery for x in ['EMPTY_PRIMARY true','PRESERVE_INVALID true','RECOVERY_TEST true'])
        evidence=[s for s in recovery.splitlines() if s.startswith(('SAVE_FOLDER','EMPTY_PRIMARY','PRESERVE_INVALID','RECOVERY_TEST'))]
        (C/'migration.log').write_text('\n'.join(evidence)+'\n',encoding='utf8')
    return results

def replace_checked(s,d):
    if d.is_file():
        h=sha(d)
        if h==sha(s):return
        if not prev.exists():prev.mkdir(parents=True)
        rec=prev/d.name
        if not rec.exists() or sha(rec)!=h:
            rec=prev/(d.stem+'-'+h[:12]+d.suffix)
            if not rec.exists():shutil.copy2(d,rec)
        assert sha(rec)==h
    copy=d.with_name(d.name+'.nightfalcon.tmp')
    shutil.copy2(s,copy)
    assert sha(copy)==sha(s)
    copy.replace(d)

if __name__=='__main__':
    results=verify()
    print(len(results),'release profiles passed')
    docs=build.documents(with_updater=True)
    helper=channel.compile_helper(target,T/channel.HELPER[target])
    files=[channel.EXE[target],channel.PCK,helper.name,*docs]
    for name,data in docs.items():
        (T/name).write_bytes(data)
    sums={name:sha(T/name) for name in files}
    assert all(name not in (T/'夜隼素材来源.md').read_text('utf-8-sig') for name in ['AppData','resource_id','https://files.'])
    tmp=T/archive.name
    with zipfile.ZipFile(tmp,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=3) as bundle:
        for name in files:bundle.write(T/name,'Nightfalcon/'+name)
    with zipfile.ZipFile(tmp) as z:
        assert len(z.namelist())==len(files) and z.testzip() is None
        for name in files:
            with z.open('Nightfalcon/'+name) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==sums[name]
    B.mkdir(parents=True,exist_ok=True)
    for name in files:replace_checked(T/name,B/name)
    replace_checked(tmp,archive)
    assert all(sha(B/name)==sums[name] for name in files)
    targets=[archive]+[B/name for name in files]
    manifest={x.relative_to(W).as_posix():sha(x) for x in targets if x.exists()}
    (W/'checks/Nightfalcon_SHA256.txt').write_text(''.join(f"{h}  {f}\n" for f,h in manifest.items()),encoding='utf8')
    (C/'release.json').write_text(json.dumps(dict(components=files,tests=results,sha256=manifest),indent=2,ensure_ascii=False),encoding='utf8')
    print('Windows release verified',round(archive.stat().st_size/1048576,1),'MiB')

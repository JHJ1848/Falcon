"""Exercise the Windows EXE in a disposable folder, never using player data."""
from open_test import b,dest
import tempfile, subprocess,sys,os,shutil
from pathlib import Path
case=Path(tempfile.mkdtemp(prefix='test-open-',dir=b.STAGE/'tmp'))
print(case,flush=True)
target=case/'Windows'
shutil.copytree(b.OUT,target)
hook=target/'override.cfg'
b.write(hook,'[autoload]\nLabCheck="*'+(b.HERE/'qa/open_test.gd').as_posix()+'"\n')
env=dict(b.ENV,APPDATA=str(case),LOCALAPPDATA=str(case/'Local'))
for step in ['test','restart']:
    log=case/(step+'.log')
    args=['--headless'] if '--render' not in sys.argv else ['--rendering-method','gl_compatibility','--windowed','--resolution','1280x720','--position','-2600,180']
    cmd=[target/'Nightfalcon.exe',*args,'--audio-driver','Dummy','--log-file',log,'--max-fps','60','--quit-after','4000','--','--platform-qa']
    if step=='restart':cmd.append('--restart-check')
    res=subprocess.run(cmd,cwd=target,env=env,timeout=125,creationflags=subprocess.CREATE_NO_WINDOW)
    data=log.read_text(encoding='utf8')
    print(data[-1400:])
    if res.returncode or 'OPEN RESULT ' not in data or any(x in data for x in ['ERROR:', 'FAIL ','SCRIPT ERROR','Parse Error','Compile Error']):sys.exit(1)
    if '--render' in sys.argv:break
print('PASS')

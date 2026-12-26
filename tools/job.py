"""Run local authoring tools at low priority on at most three logical processors."""
import os,sys,ctypes,subprocess,json,time
from pathlib import Path
W=Path(__file__).resolve().parents[1]
OLD=W.parent.parent/'创意文档库/001_Astra_夜隼'
LIB=W.parent.parent/'公共资源存储/FlightLab'
if os.name=='nt':
 from ctypes import wintypes as w
 k=ctypes.WinDLL('kernel32')
 k.GetCurrentProcess.restype=w.HANDLE
 h=k.GetCurrentProcess()
 k.SetPriorityClass.argtypes=[w.HANDLE,w.DWORD];assert k.SetPriorityClass(h,0x40)
 k.GetProcessAffinityMask.argtypes=[w.HANDLE,ctypes.POINTER(ctypes.c_size_t),ctypes.POINTER(ctypes.c_size_t)]
 a,b=ctypes.c_size_t(),ctypes.c_size_t()
 assert k.GetProcessAffinityMask(h,ctypes.byref(a),ctypes.byref(b))
 ids=[i for i in range(64) if a.value&(1<<i)]
 cpus=[i for i in [24,26,28] if i in ids]
 k.SetProcessAffinityMask.argtypes=[w.HANDLE,ctypes.c_size_t]
 assert k.SetProcessAffinityMask(h,sum(1<<i for i in (cpus if len(cpus)==3 else ids[-3:])))
for var in ['OMP_NUM_THREADS','OPENBLAS_NUM_THREADS','MKL_NUM_THREADS']:os.environ[var]='1'
settings=OLD/'tools/local.json'
cfg=json.loads(settings.read_text('utf-8-sig')) if settings.is_file() else {}
for tool in ('blender','godot','ffmpeg','ffprobe'):
 cfg[tool]=os.environ.get('ASTRA_'+tool.upper(),cfg.get(tool,tool))
for name in ('work','checks','builds','artifacts','design','source'):
 (W/name).mkdir(exist_ok=True)
def call(cmd,**kw):
 return subprocess.run([str(x) for x in cmd],creationflags=getattr(subprocess,'IDLE_PRIORITY_CLASS',0)|getattr(subprocess,'CREATE_NO_WINDOW',0),**kw)
if __name__=='__main__':
 mode,tag,*args=sys.argv[1:]
 cfg['cad']=str(W/'work/cad/Scripts/python.exe')
 cfg['py']=sys.executable
 if mode=='blender':
  args=['-b','--factory-startup','--disable-autoexec','-t','3','--python-exit-code','1','-P',W/'tools'/args[0],'--',*args[1:]]
 if mode=='godot':
  args=['--path',W/'game','--audio-driver','Dummy','--single-threaded-scene','--max-fps','30',*args]
 path=W/'work'/(tag+'.log')
 with path.open('w',encoding='utf8') as fh:
  start=time.monotonic()
  res=call([cfg.get(mode,mode),*args],stdout=fh,stderr=subprocess.STDOUT,cwd=W)
 print(tag,res.returncode,round(time.monotonic()-start,2),'s')
 print(path.read_text('utf8',errors='replace')[-1100:])
 sys.exit(res.returncode)

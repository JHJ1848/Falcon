"""Run in the local asset Python with NumPy and SciPy, and Bob 1.4 on PATH."""
import sys,shutil,json,struct
from pathlib import Path
from forge import main as forge,call,DIR,W,BOB
from job import cfg
if __name__=="__main__":
 if "--master" in sys.argv:
  here=Path(__file__).resolve().parent
  call([cfg['blender'],'-b','--factory-startup','--disable-autoexec','-t','2','--python-exit-code','1','-P',here/'assemble.py'],cwd=W,check=True)
  out=W/'source/masters/BlackSuit'
  for folder in ['pilot','shell','lap']:
   dst=out/folder
   dst.mkdir(exist_ok=True)
   for fn in (DIR.parent/folder).iterdir():
    if fn.name.startswith('test') or fn.name in ('archive.log','pilot.blend'):continue
    if fn.suffix in ('.pipe','.blend','.log','.json','.png'):
     shutil.copy2(fn,dst/fn.name)
  shutil.copy2(here/'canopy.pipe',out/'pilot/canopy.pipe')
  if (W/'work/suit/review/atlas.png').exists():
   shutil.copy2(W/'work/suit/review/atlas.png',out/'pilot/pcd.png')
  for note in ('SOURCES.md','surfaces.json','finishes.json','shell/REFERENCES.md','lap/SOURCES.md'):
   shutil.copy2(here/note,out/note)
  print((out/"assembly.json").read_text("utf8")[:95])
  raise SystemExit(0)
 if "--glass" in sys.argv:
  here=Path(__file__).resolve().parent
  call([BOB,'eval','--strict','--scene','--out',DIR/'canopy.obj',here/'canopy.pipe'],cwd=DIR,check=True)
  call([cfg['blender'],'-b','--factory-startup','--disable-autoexec','-t','2','--python-exit-code','1','-P',here/'canopy.py'],cwd=W,check=True)
  shutil.copy2(DIR/'canopy.glb',W/'game/career/cockpit/canopy.glb')
  raise SystemExit(0)
 forge()
 script=Path(__file__).with_name('tailor.py')
 log=DIR/'blender.log'
 with log.open("w",encoding="utf-8") as out:
  r=call([cfg["blender"],'-b','--factory-startup','--disable-autoexec','-t','2','--python-exit-code','1','-P',script.resolve()],cwd=W,stdout=out,stderr=out)
 lines=log.read_text(encoding="utf8",errors="replace")
 print('\n'.join(x for x in lines.splitlines() if x.startswith('CONTACT')))
 print(lines[-1160:])
 if r.returncode or 'PILOT READY' not in lines:raise SystemExit(1)
 glb=(DIR/'pilot.glb').read_bytes()
 n=struct.unpack_from('<I',glb,12)[0]
 doc=json.loads(glb[20:20+n])
 prim=doc['meshes'][0]['primitives']
 assert len(prim)==1 and len(doc['skins'][0]['joints'])==39
 assert {'COLOR_0','TEXCOORD_0','TEXCOORD_1','TANGENT','WEIGHTS_0','JOINTS_0'}<=set(prim[0]['attributes'])
 print(len(glb),'bytes',len(doc['skins'][0]['joints']),'joints',prim[0]['attributes'])
 shutil.copy2(DIR/'pilot.glb',W/'game/career/cockpit/pilot.glb')

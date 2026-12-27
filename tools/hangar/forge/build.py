"""Build Nightfalcon's maintainable and in-flight equipment from Forma solids.

python -B tools/hangar/forge/build.py [--forma ...] [names ...]
The standalone .forma and unbatched scene are local art sources, not runtime
dependencies. Geometry is *only* batched by mechanical degree of freedom.
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import struct
import subprocess
import numpy as np
from parts import FINISH, LIGHTS
from machines import machine, PAYLOADS, TECH

ROOT = Path(__file__).resolve().parents[3]
WORK = ROOT / 'work' / 'hangar' / 'fleet'
RES = ROOT / 'game' / 'fleet'
FLOAT = 5126
DTYPES = {5123:'<u2',5125:'<u4',FLOAT:'<f4'}
COUNTS = {'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
MOTION = {'Vanes':1,'Pivot':2,'Live':3,'Level6':4,'Level7':5,'Rotor':6,'Ram':7,
          'Light0':8,'Light1':9,'Light2':10,'Light3':11,
          'Level6Pivot':2,'Level7Iris':12,'Level7Spool':6,'Level7Foil':13,
          'Level7Slides':14,'Level7Lens':15}


def make(cli, name):
    a = machine(name)
    src = WORK / (name+'.forma')
    raw = src.with_suffix('.glb')
    src.write_text('\n'.join(a.lines)+'\n',encoding='ascii')
    result=subprocess.run([str(cli),'eval','--strict','--scene','--out',str(raw),str(src)],
                          text=True,encoding='utf8',capture_output=True)
    if result.returncode or result.stdout.count('WT=ok NM=0') != len(a.ids):
        raise RuntimeError(f'{name}: {result.stderr[:900]} / {result.stdout[:220]}')
    return raw,a


def read(path):
    buf = path.read_bytes()
    magic,version,size,n,chunk=struct.unpack_from('<4sIII4s',buf)
    assert magic==b'glTF' and version==2 and size==len(buf) and chunk==b'JSON'
    info=json.loads(buf[20:20+n])
    def get(i):
        a=info['accessors'][i]
        view=info['bufferViews'][a['bufferView']]
        assert 'byteStride' not in view
        offset=28+n+view.get('byteOffset',0)+a.get('byteOffset',0)
        return np.frombuffer(buf,DTYPES[a['componentType']],a['count']*COUNTS[a['type']],offset).reshape(a['count'],-1)
    for node in info['nodes']:
        scale=np.asarray(node.get('scale',[1,1,1]),dtype=np.float32)
        position=np.asarray(node.get('translation',[0,0,0]),dtype=np.float32)
        x,y,z,w=node.get('rotation',[0,0,0,1])
        mat=np.array([[1-2*(y*y+z*z),2*(x*y-w*z),2*(x*z+w*y)],
                      [2*(x*y+w*z),1-2*(x*x+z*z),2*(y*z-w*x)],
                      [2*(x*z-w*y),2*(y*z+w*x),1-2*(x*x+y*y)]],dtype=np.float32)*scale
        if 'matrix' in node:
            affine=np.array(node['matrix'],dtype=np.float32).reshape((4,4)).T
            mat,position=affine[:3,:3],affine[:3,3]
        for p in info['meshes'][node['mesh']]['primitives']:
            norms=get(p['attributes']['NORMAL'])@np.linalg.inv(mat)
            norms/=np.maximum(1.e-8,np.linalg.norm(norms,axis=1,keepdims=True))
            tri=get(p['indices'])
            if np.linalg.det(mat)<0:tri=tri.reshape(-1,3)[:,::-1].reshape(-1,1)
            yield node['name'],get(p['attributes']['POSITION'])@mat.T+position,norms,tri


class GLB:
    def __init__(self):
        self.blob=bytearray()
        self.info={'asset':{'version':'2.0','generator':'Forma / Nightfalcon service bay'},
                   'scene':0,'scenes':[{'nodes':[]}],'nodes':[],'meshes':[],'bufferViews':[],'accessors':[],
                   'materials':[{'name':'Milled','pbrMetallicRoughness':
                                {'baseColorFactor':[1,1,1,1],'metallicFactor':.65,'roughnessFactor':.36}}]}

    def acc(self, data, usage):
        assert np.isfinite(data).all()
        is_idx=usage=='index'
        data=data.astype('<u2' if is_idx and data.max()<65535 else ('<u4' if is_idx else '<f4'))
        view={'buffer':0,'byteOffset':len(self.blob),'byteLength':data.nbytes,'target':34963 if is_idx else 34962}
        acc={'bufferView':len(self.info['bufferViews']),'componentType':(5123 if data.itemsize==2 else 5125) if is_idx else FLOAT,
             'type':list(COUNTS)[data.shape[1]-1],'count':len(data)}
        if usage=='POSITION':
            acc.update(min=data.min(axis=0).tolist(),max=data.max(axis=0).tolist())
        self.info['bufferViews'].append(view)
        self.info['accessors'].append(acc)
        self.blob+=data.tobytes()
        self.blob+=bytes(-len(self.blob)%4)
        return len(self.info['accessors'])-1

    def mesh(self, name, parts):
        attrs=defaultdict(list)
        index=[]
        count=0
        for xyz,norm,tri,color,uv,flags in parts:
            attrs['POSITION'].append(xyz)
            attrs['NORMAL'].append(norm)
            for key,value in [('COLOR_0',color),('TEXCOORD_0',uv),('TEXCOORD_1',flags)]:
                attrs[key].append(np.tile(value,(len(xyz),1)))
            index.append(tri.astype(np.uint32)+count)
            count+=len(xyz)
        p={'mode':4,'material':0,'indices':self.acc(np.concatenate(index),'index'),
           'attributes':{k:self.acc(np.concatenate(v),k) for k,v in attrs.items()}}
        obj=self.info
        obj['scenes'][0]['nodes'].append(len(obj['nodes']))
        obj['nodes'].append({'name':name,'mesh':len(obj['meshes'])})
        obj['meshes'].append({'name':name,'primitives':[p]})

    def write(self, path):
        self.info['buffers']=[{'byteLength':len(self.blob)}]
        text=json.dumps(self.info,separators=(',',':')).encode('utf8')
        text+=b' '*(-len(text)%4)
        out=struct.pack('<4sIII4s',b'glTF',2,28+len(text)+len(self.blob),len(text),b'JSON')
        out+=text+struct.pack('<I4s',len(self.blob),b'BIN\x00')+self.blob
        if not path.exists() or path.read_bytes()!=out:path.write_bytes(out)
        high=0
        for name,pos,_,tri in read(path):
            assert tri.max()<len(pos) and abs(pos).max()<1.05 and len(tri)%3==0, name
            high+=len(tri)//3
        return high


def pack(raw, assembly):
    buckets=defaultdict(list)
    flight=[]
    for name,xyz,norm,tri in read(raw):
        group,mat,detail=assembly.ids[name]
        level=int(group[5]) if group.startswith('Level') else 1
        rgb,metal,rough=FINISH[mat]
        color=tuple((int(rgb[j:j+2],16)/255)**2.2 for j in (0,2,4))+(metal,)
        # Keep level and motion separate from interpolated colour data.
        # Store the pivot of each rigid vane in the fractional range of the
        # grade channel. Deriving it per vertex bends long vanes at cell
        # boundaries (each end can round to a different hinge).
        pivot=0.
        if group=='Vanes':
            pivot=float(xyz[:,2].min()+xyz[:,2].max())*.5
            assert abs(pivot)<.85
        flags=((level+pivot*.45)/8., MOTION.get(group,0)/16.)
        data=(xyz,norm,tri,color,(rough,float(mat in LIGHTS)),flags)
        buckets[group].append(data)
        if not detail:
            flight.append(data)
    studio=GLB()
    for group,items in buckets.items():studio.mesh(group,items)
    full=studio.write(RES / 'units' / raw.name)
    lod=GLB()
    lod.mesh('Payload',flight)
    small=lod.write(RES / 'mounted' / raw.name)
    return {'pieces':len(assembly.ids),'groups':len(buckets),'triangles':full,'flight':small}


def run():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--forma',type=Path,default=Path.home()/'Apps'/'Forma'/'forma.exe')
    p.add_argument('names',nargs='*')
    opts=p.parse_args()
    for d in [WORK,RES/'units',RES/'mounted']:d.mkdir(parents=True,exist_ok=True)
    report={}
    for code in opts.names or ['rail',*PAYLOADS,*TECH]:
        if code not in ['rail',*PAYLOADS,*TECH]:raise ValueError(code)
        report[code]=pack(*make(opts.forma,code))
    if not opts.names:
        (WORK/'meshes.json').write_text(json.dumps(report,indent=2),encoding='utf8')
    print(len(report),'rigs',sum(m['pieces'] for m in report.values()),'sealed mechanical pieces,',
          max(m['flight'] for m in report.values()),'max triangles in a mounted unit.')


if __name__=='__main__':run()

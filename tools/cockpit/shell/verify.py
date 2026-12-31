from pathlib import Path
import struct,math,json,hashlib,collections
import os
source=Path(__file__).resolve().parent
here=Path(os.environ.get('FALCON_STUDIO',source.parents[2]/'work/cabin_lab'))/'shell'
raw=(here/'housing.glb').read_bytes()
magic,v,size,L,kind=struct.unpack_from('<4s4I',raw)
assert magic==b'glTF' and v==2 and size==len(raw)
g=json.loads(raw[20:20+L])
palette=json.loads((here/'palette.json').read_text())
assert not g.get('animations') and not g.get('cameras')
def read(i):
 a=g['accessors'][i];b=g['bufferViews'][a['bufferView']]
 t={5121:'B',5123:'H',5125:'I',5126:'f'}[a['componentType']]
 n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
 offset=28+L+b.get('byteOffset',0)+a.get('byteOffset',0)
 fmt='<'+str(n)+t
 stride=b.get('byteStride',struct.calcsize(fmt))
 for j in range(a['count']):
  data=struct.unpack_from(fmt,raw,offset+stride*j)
  assert all(math.isfinite(k) for k in data)
  if a.get('normalized'):data=tuple(k/(65535 if t=='H' else 255) for k in data)
  yield data
assert set(m['name'] for m in g['meshes'])=={'ShellBody','OpticalMount'}
for m in g['meshes']:
 assert len(m['primitives'])==1
 p=m['primitives'][0]
 attrs=p['attributes']
 assert set(attrs)=={'POSITION','NORMAL','TANGENT','COLOR_0','TEXCOORD_0','TEXCOORD_1'}
 data={k:list(read(i)) for k,i in attrs.items()}
 n=len(data['POSITION'])
 assert all(len(pr)==n for pr in data.values())
 colors=set(data['COLOR_0'])
 err=max(min(max(abs(a-b) for a,b in zip(col,src)) for src in palette.values()) for col in colors)
 ao=[p[0] for p in data['TEXCOORD_1']]
 tan_err=max(abs(sum(v*v for v in t[:3])-1) for t in data['TANGENT'])
 print(m['name'],n,'vertices',len(list(read(p['indices'])))//3,'triangles',len(colors),'finishes','RGB/A max error',round(err,7),'AO',min(ao),max(ao),'tangent length squared max error',tan_err)
 assert err<.00002 and min(ao)>.34 and max(ao)<=1. and tan_err<.001
print('SHA256',hashlib.sha256(raw).hexdigest())

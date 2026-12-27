"""Render six transparent reward inserts from the actual Forma service-bay
geometry. Uses a deterministic linear-light CPU rasterizer, no editor needed.
Run after build.py (Python, NumPy, SciPy, Pillow).
"""
import json
import struct
import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image
from build import RES, DTYPES, COUNTS

W,H,S=544,336,3
VIEWS=[
    ('gimbal',(1.1,.64,.91)), ('core',(.85,1.40,.40)),
    ('ferry',(1.10,.64,.45)), ('radar',(-1.,.98,-.43)),
    ('radiator',(1.,1.13,.48)), ('pulse',(-1.12,.66,.74))
]


def unit(v):
    v=np.asarray(v,np.float32)
    return v/np.maximum(1.e-6,np.linalg.norm(v,axis=-1,keepdims=True))


def geometry(code):
    buf=(RES/'units'/(code+'.glb')).read_bytes()
    length,=struct.unpack_from('<I',buf,12)
    scene=json.loads(buf[20:20+length])

    def read(i):
        a=scene['accessors'][i]
        start=28+length+scene['bufferViews'][a['bufferView']]['byteOffset']
        n=COUNTS[a['type']]
        return np.frombuffer(buf,DTYPES[a['componentType']],n*a['count'],start).reshape(-1,n)
    verts=[]
    faces=[]
    first=0
    for mesh in scene['meshes']:
        for p in mesh['primitives']:
            v=np.hstack([read(p['attributes'][key]) for key in ('POSITION','NORMAL','COLOR_0','TEXCOORD_0')])
            verts.append(v)
            faces.append(read(p['indices']).astype(np.int32).reshape(-1,3)+first)
            first+=len(v)
    return np.concatenate(verts),np.concatenate(faces)


def project(code,direction):
    v,f=geometry(code)
    z=unit(direction)
    x=unit(np.cross((0,1,0),z))
    axes=np.stack([x,np.cross(x,z),z])
    v[:,:3]=v[:,:3]@axes.T
    v[:,3:6]=v[:,3:6]@axes.T
    xy=v[:,:2]
    xy-=(xy.max(0)+xy.min(0))*.5
    v[:,:3]*=min((W-66)/np.ptp(xy[:,0]),(H-40)/np.ptp(xy[:,1]))*S
    xy+=np.array([W,H])*S*.5
    return v,f


def raster(v,f):
    w,h=W*S,H*S
    depth=np.full(w*h,-1.e6,np.float32)
    fields=np.zeros((w*h,v.shape[1]-3),np.float32)
    tri=v[f,:2]
    low=np.ceil(tri.min(1)).astype(int)
    wh=np.floor(tri.max(1)).astype(int)-low+1
    counts=np.prod(np.maximum(0,wh),1)
    # Work in bounded batches rather than allocating the union of all
    # bounding rectangles, including all the hidden surfaces, at once.
    ends=np.cumsum(counts)
    start=0
    while start<len(f):
        end=max(start+1,np.searchsorted(ends,ends[start]+220000))
        sizes=counts[start:end]
        ids=np.repeat(np.arange(start,end),sizes)
        start=end
        if not len(ids):
            continue
        off=np.arange(len(ids))-np.repeat(np.cumsum(sizes)-sizes,sizes)
        u=low[ids,0]+off%wh[ids,0]
        t=low[ids,1]+off//wh[ids,0]
        a,b,c=tri[ids].transpose(1,2,0)
        x,y=u.astype(np.float32)-a[0],t.astype(np.float32)-a[1]
        ex,ey=b-a
        gx,gy=c-a
        det=ex*gy-gx*ey
        inv=1./np.where(abs(det)>.00001,det,1.)
        b1,b2=(x*gy-y*gx)*inv,(y*ex-x*ey)*inv
        b0=1.-b1-b2
        keep=(b0>=0)&(b1>=0)&(b2>=0)&(abs(det)>.00001)
        frag=u[keep]+w*t[keep]
        bc=np.stack((b0[keep],b1[keep],b2[keep]),axis=1)
        idx=f[ids[keep]]
        dist=np.sum(v[idx,2]*bc,1)
        np.maximum.at(depth,frag,dist)
        front=depth[frag]==dist
        fields[frag[front]]=np.einsum('ij,ijk->ik',bc[front],v[idx[front],3:])
    return depth.reshape(h,w), fields


def shade(code,direction):
    depth,fields=raster(*project(code,direction))
    visible=depth>-1.e5
    y,x=np.where(visible)
    p=fields[visible.ravel()]
    n=unit(p[:,:3])
    n[n[:,2]<0]*=-1.
    base=p[:,3:6]
    metal,rough,light=p[:,6:9].T[:,:,None]
    # Short-range horizon sampling, biased off the tangent plane.
    occ=np.zeros(len(p),np.float32)
    for i in range(24):
        radius=S*(1.5+18.*(i/24.)**2)
        dx,dy=round(radius*np.cos(i*2.4)),round(radius*np.sin(i*2.4))
        dz=depth[(y+dy)%len(depth),(x+dx)%depth.shape[1]]-depth[visible]
        facing=(n[:,0]*dx+n[:,1]*dy+n[:,2]*dz)/np.sqrt(dz*dz+radius*radius)
        occ+=np.maximum(0.,facing-.1)*np.maximum(0.,1.-abs(dz)/(S*52.))
    ao=np.exp(-occ[:,None]*.18)
    rgb=base*(.18+.16*(1.-n[:,1:2]))*np.array([.65,.8,1.])
    fresnel=.048*(1.-metal)+base*metal
    for axis,tint in [((-.5,-1,.48),(2.05,2.27,2.68)),((1,.2,.52),(1.18,.83,.51)),
                      ((.1,-.64,-.31),(.37,1.46,2.26)),((-.7,.53,.31),(.26,.54,.88))]:
        axis=unit(axis)
        half=unit(axis+(0.,0.,1.))
        nl=np.maximum(0.,n@axis)[:,None]
        nh=np.maximum(0.,n@half)[:,None]
        lobe=.3*nh**8+nh**(8.+7./np.maximum(.038,rough*rough))*2.9
        rgb+=nl*(base*(1.-metal*.45)+lobe*fresnel)*tint
    rim=(1.-n[:,2:3])**3
    rgb=(rgb+rim*(.13,.35,.48))*ao+light*base*3.8
    rng=np.random.default_rng(42)
    rgb*=rng.normal(1.,.035,(len(rgb),1))
    lit=np.zeros((*visible.shape,3),np.float32)
    lit[visible]=base*light
    rgb+=gaussian_filter(lit,(5*S,5*S,0))[visible]*1.4
    tone=rgb*(2.51*rgb+.03)/(rgb*(2.43*rgb+.59)+.14)
    out=np.zeros((*visible.shape,4),np.uint8)
    out[visible,:3]=(np.clip(tone,0.,1.)**(1/2.2)*255+.5).astype(np.uint8)
    out[visible,3]=255
    return Image.fromarray(out).resize((W,H),Image.Resampling.LANCZOS)


if __name__=='__main__':
    sheet=Image.new('RGBA',(W*6,H))
    for i,(code,view) in enumerate(VIEWS):
        sheet.paste(shade(code,view),(W*i,0))
        print(code,flush=True)
    sheet.save(RES.parent/'career'/'relay'/'addons.png',optimize=True)

"""Fabrication helpers for the two Falcon hardened-airfield kits.

Dimensions, joint centres and all assembled geometry use CAD coordinates:
X across a section, Y towards its far end, Z up. One conversion to glTF
coordinates (+X,+Z,-Y) happens at the exporter boundary.
"""
from __future__ import annotations

from collections import defaultdict
from functools import lru_cache
from pathlib import Path
from tempfile import TemporaryDirectory
from math import cos, sin, pi, ceil, radians, sqrt
import os
import shutil
import struct
import subprocess
import json
import numpy as np
import trimesh
from scipy.ndimage import maximum_filter

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[2] / "game" / "airfields" / "land"
IDENTITY = np.eye(3)
TO_GL = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]])
CAD = {}
# RGB is authored in sRGB. Finish families are multiplexed into the spare
# alpha channel, keeping material switches independent of the part count.
SWATCH = {
    "cast": ("8f8678", 0), "sand": ("b5a184", 0), "lintel": ("c9b599", 0),
    "ash": ("75746d", 0), "cool": ("979fa0", 0), "salt": ("b6c0bf", 0),
    "plinth": ("65615a", 0), "tarmac": ("676b6b", 11), "asphalt": ("43494c", 11),
    "sandstone": ("aa6945", 8), "mesa": ("ba7c58", 8), "scree": ("8e5540", 8),
    "schist": ("464c52", 10), "shale": ("5e676b", 10), "drift": ("c9d6de", 9),
    "snow": ("edf5f5", 9), "ice": ("9eafb9", 9),
    "beam": ("41494b", 1), "navy": ("364652", 1), "primer": ("67554a", 1),
    "slate": ("57666c", 1), "steel": ("6f7c7e", 2), "chrome": ("c0caca", 2),
    "brass": ("bb8b48", 2), "rubber": ("23272b", 15), "pit": ("182129", 15),
    "rail": ("f2b22c", 1), "orange": ("e2642a", 1), "rescue": ("b54322", 1),
    "ivory": ("e7e6d6", 1), "pearl": ("c7ced0", 1), "chalk": ("eee5c9", 1),
    "jet": ("273236", 1), "seal": ("343637", 1), "mint": ("8c9c8c", 1),
    "olive": ("525c51", 1), "teal": ("43625f", 1), "tan": ("af905e", 1),
    "granite": ("7f8175", 1), "redleaf": ("667267", 14), "greenside": ("51665f", 14),
    "icy": ("a6b7be", 14), "whiteleaf": ("becace", 14),
    "glass": ("345866", 3), "slit": ("243845", 3), "water": ("426678", 3),
    "bulb": ("fff4cb", 4), "warn": ("ff4627", 5), "signal": ("ff9312", 6),
    "star": ("78daff", 7), "dome": ("d5dbd8", 12), "pilot": ("fff7e0", 13),
}
SIDES = (-1, 1)
UP = np.array([0., 0., 1.])


def rotation(angle=0., axis=2):
    """Positive right-handed rotation in degrees."""
    r = radians(angle)
    c, s = cos(r), sin(r)
    m = IDENTITY.copy()
    i, j = (axis + 1) % 3, (axis + 2) % 3
    m[i, i] = m[j, j] = c
    m[i, j], m[j, i] = -s, s
    return m


def frame(v):
    """Orient the local Z axis along a brace. Keep its web upright."""
    z = v / np.linalg.norm(v)
    x = np.cross(UP if abs(z[2]) < .99 else [0., 1., 0.], z)
    x /= np.linalg.norm(x)
    return np.column_stack((x, np.cross(z, x), z))


def load_cad():
    """Build shop profiles in strict mode, throwing away intermediate GLBs."""
    bob = os.environ.get("BOB") or shutil.which("bob") or Path.home()/".local/bin/bob.exe"
    forma = os.environ.get("FORMA") or shutil.which("forma") or Path.home()/"Apps/Forma/forma.exe"
    with TemporaryDirectory(dir=HERE) as folder:
        for command, source in ((bob, "structures.pipe"), (forma, "mechanisms.forma")):
            file = Path(folder) / (source + ".glb")
            result = subprocess.run(
                [str(command), "eval", "--strict", "--scene", "--out", str(file), str(HERE / source)],
                capture_output=True, text=True, encoding="utf8", errors="replace")
            if result.returncode:
                raise ValueError(result.stdout + result.stderr)
            assembly = trimesh.load_scene(file, process=False)
            for n in assembly.graph.nodes_geometry:
                t, key = assembly.graph[n]
                mesh = assembly.geometry[key]
                points = trimesh.transform_points(mesh.vertices, t) @ TO_GL
                if n in CAD:
                    raise ValueError(f"duplicate shop id {n}")
                CAD[n] = (points, mesh.faces.copy())
            print(f"{source}: {len(assembly.geometry)} strict solids")


@lru_cache(None)
def cylinder(segments):
    angles = np.arange(segments) * 2*pi/segments
    xy = np.column_stack((np.cos(angles), np.sin(angles)))
    p = np.vstack([np.column_stack((xy, np.full(segments, h))) for h in (-.5, .5)])
    f = []
    for a in range(segments):
        b = (a+1) % segments
        f.extend(((a,b,a+segments), (a+segments,b,b+segments)))
    for a in range(1,segments-1):
        f.extend(((0,a+1,a),(segments,segments+a,segments+a+1)))
    return p, np.array(f, dtype=np.int32)


def strip(rings, caps=True):
    """Triangles for successive CCW cross sections normal to a positive axis."""
    n, count = len(rings[0]), len(rings)
    f = []
    for j in range(count-1):
        for x in range(n):
            a, b = j*n+x, j*n+(x+1)%n
            f.extend(((a,b,b+n),(a,b+n,a+n)))
    if caps:
        off = (count-1)*n
        for i in range(1,n-1):
            f.extend(((0,i+1,i),(off,off+i,off+i+1)))
    return np.asarray(rings).reshape(-1,3), np.asarray(f, dtype=np.int32)


class Part:
    """One rigid dispatch group. Spans share a single draw even if multicoloured."""
    def __init__(self):
        self.p, self.f, self.mat = [], [], []
        self.offset = 0

    def append(self, v, f, mat):
        self.p.append(v)
        self.f.append(f + self.offset)
        self.mat.append(np.tile(swatch(mat), (len(f),1)))
        self.offset += len(v)

    def joined(self):
        return np.vstack(self.p), np.vstack(self.f), np.vstack(self.mat)


@lru_cache(None)
def swatch(name):
    tint, family = SWATCH[name]
    s = np.frombuffer(bytes.fromhex(tint), np.uint8) / 255.
    return np.r_[np.round(np.power((s+.055)/1.055,2.4)*255.), 8+16*family].astype(np.uint8)


class Kit:
    def __init__(self, name):
        self.name = name
        self.parts = defaultdict(Part)
        self.stanchions = set()

    def mesh(self, pos, faces, mat, group="Mass"):
        self.parts[group].append(np.asarray(pos, dtype="f8"), np.asarray(faces, dtype=np.int32), mat)

    def use(self, shape, at, mat, group="Mass", scale=1., axes=IDENTITY):
        p, f = CAD[shape] if isinstance(shape,str) else shape
        tr = axes * scale
        if np.linalg.det(tr) < 0.:
            f = f[:,::-1]
        self.parts[group].append(p @ tr.T + at, f, mat)

    def block(self, at, dims, mat, group="Mass", profile="unit", axes=IDENTITY):
        self.use(profile,at,mat,group,dims,axes)

    def link(self, a, b, w, h, mat, group="Trim", profile="unit"):
        p = np.asarray(a)
        d = np.asarray(b)-p
        self.use(profile, p + d*.5, mat, group, (w,h,np.linalg.norm(d)), frame(d))

    def rod(self, a, b, radius, mat, group="Trim", seg=8):
        p = np.asarray(a)
        d = np.asarray(b)-p
        self.use(cylinder(seg), p+d*.5, mat, group, (radius,radius,np.linalg.norm(d)), frame(d))

    def wall(self, a, b, c, d, thickness, mat, group="Mass", joint=.0):
        """Extrude a convex sheet from exterior to interior along its normal."""
        p = np.array([a,b,c,d],dtype=float)
        if joint:
            # Share half the gasket allowance with each adjoining pane.
            delta = np.roll(p,1,axis=0)-p
            step = delta/np.linalg.norm(delta,axis=1,keepdims=True)
            p += (step-np.roll(step,-1,axis=0))*(joint*.5)
        n = np.cross(p[1]-p[0],p[2]-p[0])
        n *= thickness/np.linalg.norm(n)
        self.mesh(*strip([p-n,p]),mat,group)

    def rail(self, a, b, color="rail", *, height=1.12, gap=2.1, group="Trim"):
        """Base of parapet to base. Top and mid tubes with welded stanchions."""
        a, b = np.array(a), np.array(b)
        n = ceil(np.linalg.norm(b-a)/gap)
        for p in np.linspace(a,b,n+1):
            key = (*np.round(p,4),height,group)
            if key not in self.stanchions:
                self.link(p,p+UP*height,.058,.058,color,group)
                self.stanchions.add(key)
        for h in (.51,height):
            self.link(a+UP*h,b+UP*h,.055,.055,color,group)
        self.link(a+UP*.09,b+UP*.09,.045,.18,"beam",group)

    def steps(self, a, b, width, tint="steel"):
        """Open maintenance stairs with twin stringers and continuous handrails."""
        a, b = np.asarray(a), np.asarray(b)
        n = ceil(abs(b[2]-a[2])/.21)
        d = (b-a)/n
        axes = frame((b-a) * [1,1,0])
        off = axes[:,0]*width*.5
        for i in range(n):
            p = a+d*(i+.5)+UP*(d[2]*.5-.03)
            self.block(p,(width,.058,np.linalg.norm(d[:2])+.012),tint,"Trim",axes=axes)
        for side in SIDES:
            self.link(a+off*side,b+off*side,.12,.28,"navy","Trim")
            self.rail(a+off*side,b+off*side,height=1.05,gap=1.6)

    def louver(self, at, w, h, shade="steel", axes=IDENTITY, group="Trim"):
        """Intake with raised flange, mesh shadow and individually pitched louvers."""
        def q(pos):
            return np.asarray(at)+axes @ pos
        self.block(at,(w+.15,.35,h+.14),shade,group,"wall_plug",axes)
        self.block(q([0,-.18,0]),(w,.09,h),"pit",group,axes=axes)
        n = max(3,round(h/.26))
        for z in np.linspace(-h*.44,h*.44,n):
            self.block(q([0,-.245,z]),(w-.05,.24,.081),shade,group,axes=axes @ rotation(-27,0))

    def digits(self, code, at, height, mat="ivory", group="Trim", axes=IDENTITY):
        """Plate-cut stencilled numerals. Front is the negative Y face."""
        paths = dict(zip("acdefgb",[
            ((-.225,.465),(.225,.465)), ((.245,-.425),(.245,-.04)),
            ((-.225,-.465),(.225,-.465)), ((-.245,-.425),(-.245,-.04)),
            ((-.245,.04),(-.245,.425)), ((-.22,0),(.22,0)), ((.245,.04),(.245,.425))]))
        for i,ch in enumerate(str(code)):
            glyphs = ("abcdef","bc","abdeg","abcdg","bcfg","acdfg",
                      "acdefg","abc","abcdefg","abcdfg")[int(ch)]
            x = (i-(len(str(code))-1)*.5)*.735
            for key in glyphs:
                start, end = paths[key]
                def p(t):
                    return np.asarray(at)+axes @ [(x+t[0])*height,0,t[1]*height]
                self.link(p(start),p(end),.045 if start[1]==end[1] else .092*height,
                          .092*height if start[1]==end[1] else .045,mat,group,"wall_plug")

    def export(self):
        return write_glb(self)


def occluders(groups):
    """Bake local contact shadows as directional visibility in UV2.x.

    Sample actual assembled surfaces, not AABBs, so open portals admit light.
    Sliding parts, rotating machinery and mutually exclusive serial numbers
    never leave fixed shadows on the open shelter.
    """
    static = [v[f] for k,(v,f,_) in groups.items() if k in ("Mass","Trim","Close")]
    if not static:
        return []
    tri = np.vstack(static)
    e = tri[:,1:]-tri[:,:1]
    area = np.linalg.norm(np.cross(e[:,0],e[:,1]),axis=1)*.5
    rng = np.random.default_rng(332)
    # Bias sampling towards large surfaces without discarding thin steel.
    samples = min(240000,max(18000,round(float(area.sum())*12.)))
    pick = rng.choice(len(tri),samples,p=area/area.sum())
    st = rng.random((len(pick),2))
    reverse = np.sum(st,axis=1)>1.
    st[reverse] = 1.-st[reverse]
    points = tri[pick,0]+np.einsum("ij,ijk->ik",st,e[pick])
    cloud = np.vstack([points, tri[:,0]])
    pixel = max(.11,float(np.max(np.ptp(cloud,axis=0)))/390.)
    views = []
    for i in range(12):
        t = i*pi*(3.-sqrt(5.))
        z = .04+.945*i/12.
        r = sqrt(1.-z*z)
        axes = frame(np.array([r*cos(t),r*sin(t),z]))
        coords = cloud @ axes
        low = coords[:,:2].min(axis=0) - 2.*pixel
        xy = np.rint((coords[:,:2]-low) / pixel).astype(np.int32)
        depth = np.full(xy.max(axis=0)+3,-1.e4,dtype=np.float32)
        np.maximum.at(depth,(xy[:,0],xy[:,1]),coords[:,2])
        views.append((axes,low,pixel,maximum_filter(depth,size=3)))
    return views


def ambient(xyz, n, views):
    illum = np.zeros(len(n))
    total = np.full(len(n),.15)
    for axes,low,pixel,depth in views:
        w = n@axes[:,2]
        see = w>.05
        p = xyz[see] @ axes
        xy = np.rint((p[:,:2]-low)/pixel).astype(np.int32).clip(0,np.asarray(depth.shape)-1)
        occlusion = (depth[xy[:,0],xy[:,1]]-p[:,2]) / pixel
        weight = w[see]
        total[see] += weight
        illum[see] += weight*np.clip(occlusion*weight-.94,0.,1.)
    return np.clip(1.-.52*illum/total,.48,1.)


def assemble(group, views):
    p, f, paint = group
    tris = p[f]
    face_n = np.cross(tris[:,1]-tris[:,0],tris[:,2]-tris[:,0])
    size = np.linalg.norm(face_n, axis=1)
    keep = size>1.e-8
    f, paint, raw = f[keep], paint[keep], face_n[keep]
    n = raw / size[keep,None]
    # Planar UVs use actual metres; separate charts at hard angles preserve
    # the brushed direction and keep bolts independent of the parent span.
    dominant = np.abs(n).argmax(axis=1)
    u = np.where(dominant==0,1,0)
    v = np.where(dominant==2,1,2)
    corner = f.ravel()
    vert = p[corner]
    uv = np.stack([vert[np.arange(len(vert)),np.repeat(i,3)] for i in (u,v)],axis=-1)
    normal = n.repeat(3,axis=0)
    # Cast stone stays angular but snow and wind-sculpted rocks transition
    # smoothly across irregular triangular tessellation.
    earth = np.isin(paint[:,3]//16,[8,9,10])
    if np.any(earth):
        accum = np.zeros_like(p)
        for j in range(3):
            np.add.at(accum,f[earth,j],n[earth])
        smooth_n = accum[corner]
        smooth_n /= np.maximum(np.linalg.norm(smooth_n,axis=1,keepdims=True),.001)
        blend = np.einsum("ij,ij->i",normal,smooth_n)>.65
        a = np.where(np.repeat(paint[:,3]//16,3)==9,.91,.49)
        normal[blend] += (smooth_n[blend]-normal[blend])*a[blend,None]
        normal /= np.linalg.norm(normal,axis=1,keepdims=True)
    normals = (normal @ TO_GL.T).round(6)
    color = paint.repeat(3,axis=0)
    # Merge only genuinely shared corners, including the finish family.
    attrs = np.column_stack([vert, normals, uv, color]).astype("<f4")
    unique, idx = np.unique(attrs.view(f"V{attrs.itemsize*attrs.shape[1]}").reshape(-1),
                            return_index=True,return_inverse=True)[1:]
    normals = normal[unique]
    vertices = vert[unique]
    ao = ambient(vertices,normals,views)
    profiles = color[unique,3]//16
    # Keep bevel response local to the coating family. Normals on horizontal
    # edges and arrises identify the polished outer bevels on a cast panel.
    wear = np.clip((1.-np.max(abs(normals),axis=1))*4.8,0.,1.)
    wear[~np.isin(profiles,[0,1,2,14])] = 0.
    return {
        "POSITION": (vertices @ TO_GL.T).astype("<f4"),
        "NORMAL": (normals @ TO_GL.T).astype("<f4"),
        "TEXCOORD_0": uv[unique].astype("<f4"),
        "TEXCOORD_1": np.column_stack((ao,wear)).astype("<f4"),
        "COLOR_0": color[unique].astype("u1"),
    }, idx.reshape(-1,1).astype("<u4" if len(unique)>=65536 else "<u2")


def write_glb(kit):
    """One indexed mesh per LOD/kinematic group. Keep every pivot at datum."""
    groups = {k:part.joined() for k,part in sorted(kit.parts.items())}
    views = occluders(groups)
    raw = bytearray()
    doc = {
        "asset":{"generator":"Falcon | Bob + Forma fieldworks","version":"2.0"},
        "scene":0,"scenes":[{"name":kit.name,"nodes":[]}],
        "meshes":[],"nodes":[],"bufferViews":[],"accessors":[],
        "materials":[{"name":"AirfieldFabric","pbrMetallicRoughness":{
            "baseColorFactor":[1,1,1,1],"metallicFactor":.18,"roughnessFactor":.68}}],
    }

    def field(array, indices=False):
        raw.extend(b"\0"*(-len(raw)%4))
        view = {"buffer":0,"byteLength":array.nbytes,"byteOffset":len(raw),"target":34963 if indices else 34962}
        accessor = {
            "componentType":{"<f4":5126,"<u4":5125,"<u2":5123,"|u1":5121}[array.dtype.str],
            "type":{1:"SCALAR",2:"VEC2",3:"VEC3",4:"VEC4"}[array.shape[1]],
            "bufferView":len(doc["bufferViews"]),"count":len(array),
        }
        if array.dtype==np.uint8:
            accessor["normalized"] = True
        if array.shape[1]==3:
            accessor["min"] = array.min(axis=0).tolist()
            accessor["max"] = array.max(axis=0).tolist()
        assert np.isfinite(array).all()
        doc["bufferViews"].append(view)
        doc["accessors"].append(accessor)
        raw.extend(array.tobytes())
        return len(doc["accessors"])-1

    tri_count = {}
    for k,group in groups.items():
        attributes, index = assemble(group, views)
        p = {"attributes":{k:field(v) for k,v in attributes.items()},
             "indices":field(index,True),"mode":4,"material":0}
        doc["scenes"][0]["nodes"].append(len(doc["nodes"]))
        doc["nodes"].append({"name":k,"mesh":len(doc["meshes"])})
        doc["meshes"].append({"name":k,"primitives":[p]})
        tri_count[k] = len(index)//3
    raw.extend(b"\0"*(-len(raw)%4))
    doc["buffers"] = [{"byteLength":len(raw)}]
    data = json.dumps(doc,separators=(",",":")).encode()
    data += b" "*(-len(data)%4)
    binary = struct.pack("<4sIII4s",b"glTF",2,28+len(data)+len(raw),len(data),b"JSON")
    binary += data + struct.pack("<I4s",len(raw),b"BIN\0") + raw
    target = GAME / (kit.name+".glb")
    if not target.exists() or target.read_bytes()!=binary:
        target.write_bytes(binary)
    print(f"{kit.name:18} {len(binary)/1.e6:6.2f} MB {sum(tri_count.values()):6d} triangles  {tri_count}")
    return target

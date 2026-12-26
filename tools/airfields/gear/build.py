"""Compile articulated aircraft components. Run 'python -B build.py'."""

import argparse
import ast
import io
import json
import os
import re
import shutil
import struct
import subprocess
import tempfile
from collections import defaultdict
from math import sin, cos, sqrt, radians, degrees, atan2
from pathlib import Path

for var in ("RAYON_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS", "OMP_NUM_THREADS"):
    os.environ[var] = "1"

import numpy as np
from PIL import Image
import trimesh as tm
from parts import Mill, FINISH

SRC = Path(__file__).resolve().parent
OUT = SRC.parents[2] / "game" / "airfields" / "gear"


def rig_dimensions():
    source = (OUT / "gear.gd").read_text(encoding="utf8")
    names = ["HEIGHT", "TRAVEL", "RADIUS", "NOSE_Z", "MAIN_Z", "TRACK"]
    return [ast.literal_eval(re.search(rf"^const {name}\s*=\s*(\[.+?\])", source, re.M)[1]) for name in names]


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1.e-12)


def surface_maps(n):
    """Bake one deterministic 4x4 material atlas with padding for mipmaps."""
    rgb, orm, normal = (np.zeros((4*n, 4*n, 3), dtype=float) for _ in range(3))
    y, x = np.mgrid[:n, :n] / n
    for i, (name, (color, rough, metal, wear)) in enumerate(FINISH.items()):
        rng = np.random.default_rng(20701+i)
        patch = np.s_[i//4*n:(i//4+1)*n, i%4*n:(i%4+1)*n]
        base = np.asarray(list(bytes.fromhex(color)), float) / 255.
        grain = rng.normal(0., 1., (n, n))
        brush = rng.normal(0., 1., (n, 1))
        # Drag scratches and irregular grease stains in machined recesses.
        scuff = np.zeros_like(x)
        for _ in range(n//2):
            u, v = rng.random(2)
            line = y-v+(x-u)*rng.normal(0., .17)
            scuff += np.exp(-((x-u)*rng.uniform(8., 43.))**2 - (line*n*1.75)**2)
        pools = np.zeros_like(x)
        for _ in range(9):
            u, v = rng.random(2)
            pools += np.exp(-((x-u)*rng.uniform(5., 15.))**2-((y-v)*rng.uniform(8., 18.))**2)
        lip = np.clip((.115-np.minimum.reduce([x, y, 1.-x, 1.-y]))*21., 0., 1.)
        polish = np.clip(1.8*scuff + lip*(.32+.1*grain), 0., 1.)*wear
        oil = np.clip(.51*pools, 0., 1.) * wear
        variation = (grain*.066 + brush*.031) * wear - oil*.39
        rubber = name in ("tread", "rubber", "cavity", "carbon")
        abrasion = np.array([.34,.34,.32] if rubber else [.82,.84,.85])
        rgb[patch] = (1.+variation[..., None])*base + (abrasion-base)*polish[..., None]
        orm[patch] = np.stack([1.-.37*oil-.057*lip, rough+variation-.21*polish,
                               metal+(.0 if rubber else .40)*polish-.17*oil], -1)
        relief = wear*(.058*grain + .029*brush - .38*scuff + .065*lip)
        dy, dx = np.gradient(relief)
        normal[patch] = .5 + .5*unit(np.stack([-dx,-dy,np.ones_like(x)], -1))
    for matrix in (rgb, orm, normal):
        stream = io.BytesIO()
        Image.fromarray(np.rint(np.clip(matrix, 0., 1.)*255).astype("u1")).save(stream, format="PNG")
        yield stream.getvalue()


def transform(v, n, uv, f, m):
    a = m[:3,:3]
    # Forma and the assembled scenes both reuse meshes with signed scale.
    return (v @ a.T + m[:3,3], unit(n @ np.linalg.inv(a)), uv,
            f[:,::-1] if np.linalg.det(a) < 0 else f)


def combine(parts):
    v, n, uv, f = zip(*parts)
    offsets = np.cumsum([0]+[len(p) for p in v])
    return (np.concatenate(v), np.concatenate(n), np.concatenate(uv),
            np.concatenate([face+index for face,index in zip(f, offsets)]))


def vertices(solid):
    """Split UV seams by dominant face axis, preserving CAD shoulder normals."""
    tile = list(FINISH).index(solid.visual.material.name)
    axis = np.argmax(abs(solid.face_normals), axis=1)
    keys, inverse = np.unique(3*solid.faces+axis[:,None], return_inverse=True)
    vertex, plane = keys//3, keys%3
    v, n = solid.vertices[vertex], solid.vertex_normals[vertex]
    local = (v-solid.bounds[0])/np.maximum(solid.extents, 1.e-6)
    uv = np.take_along_axis(local, (plane[:,None]+[1,2])%3, 1)
    uv = (uv*.84 + .08 + [tile%4,tile//4])/4.
    return v, n, uv, inverse.reshape(-1,3)


def machine(forma, coarse, temp):
    path = temp / ("coarse.glb" if coarse else "fine.glb")
    program = Mill(coarse).write()
    result = subprocess.run([forma, "eval", "--strict", "--scene", "--out", str(path)],
                            input=program, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError(result.stderr + result.stdout)
    raw = tm.load_scene(path, process=False)
    prepared = {name: vertices(geo) for name,geo in raw.geometry.items()}
    groups = defaultdict(list)
    for part in sorted(raw.graph.nodes_geometry):
        m, geo = raw.graph[part]
        groups[part.split("_")[0]].append(transform(*prepared[geo], m))
    print(f"Forma {'coarse' if coarse else 'fine'} : {len(raw.graph.nodes_geometry)} solids, {len(groups)} mesh groups")
    return {name: combine(items) for name, items in groups.items()}


class GLB:
    """glTF 2.0 writer preserving shared mesh, material and joint identities."""

    def __init__(self, name, tile_size):
        self.name, self.bin = name, bytearray()
        self.doc = {
            "asset":{"version":"2.0","generator":"Falcon | Forma landing gear"},
            "scene":0, "scenes":[{"name":name,"nodes":[]}], "nodes":[], "meshes":[],
            "accessors":[], "bufferViews":[], "images":[], "textures":[],
            "materials":[{"name":name+"_PBR", "pbrMetallicRoughness":{
                "baseColorTexture":{"index":0}, "metallicRoughnessTexture":{"index":1}},
                "occlusionTexture":{"index":1}, "normalTexture":{"index":2}}],
        }
        for i, data in enumerate(surface_maps(tile_size)):
            tag = name + "_" + ("Color", "ORM", "Normal")[i]
            self.doc["images"].append({"name":tag,"mimeType":"image/png","bufferView":self.view(data)})
            self.doc["textures"].append({"name":tag,"source":i})

    def view(self, data, target=0):
        entry = {"buffer":0, "byteOffset":len(self.bin), "byteLength":len(data)}
        if target:
            entry["target"] = target
        self.doc["bufferViews"].append(entry)
        self.bin.extend(data)
        self.bin.extend(bytes((-len(self.bin))%4))
        return len(self.doc["bufferViews"])-1

    def acc(self, arr, pos=False):
        arr = np.ascontiguousarray(arr)
        typ = {"<f4":5126,"<u2":5123,"<u4":5125}[arr.dtype.str]
        entry = {"count":len(arr), "componentType":typ,
                 "type":"SCALAR" if arr.ndim==1 else f"VEC{arr.shape[1]}",
                 "bufferView":self.view(arr.tobytes(), 34962 if typ==5126 else 34963)}
        if pos:
            entry.update(min=arr.min(axis=0).tolist(),max=arr.max(axis=0).tolist())
        self.doc["accessors"].append(entry)
        return len(self.doc["accessors"])-1

    def mesh(self, name, geometry):
        v, n, uv, faces = geometry
        attrs = {"POSITION":self.acc(v.astype("<f4"),True), "NORMAL":self.acc(n.astype("<f4")),
                 "TEXCOORD_0":self.acc(uv.astype("<f4"))}
        indices = self.acc(faces.flatten().astype("<u2" if len(v)<65536 else "<u4"))
        self.doc["meshes"].append({"name":name,"primitives":[{"attributes":attrs,"indices":indices,"material":0}]})
        return len(self.doc["meshes"])-1

    def node(self, name, m, parent=None, mesh=None):
        entry = {"name":name}
        if not np.array_equal(m, np.eye(4)):
            entry["matrix"] = m.T.flatten().tolist()
        if mesh is not None:
            entry["mesh"] = mesh
        idx = len(self.doc["nodes"])
        if parent is None:
            self.doc["scenes"][0]["nodes"].append(idx)
        else:
            self.doc["nodes"][parent].setdefault("children", []).append(idx)
        self.doc["nodes"].append(entry)
        return idx

    def save(self):
        self.doc["buffers"] = [{"byteLength":len(self.bin)}]
        header = json.dumps(self.doc, separators=(",",":"), allow_nan=False).encode()
        header += b" "*((-len(header))%4)
        data = struct.pack("<4sIII4s", b"glTF", 2, 28+len(header)+len(self.bin),len(header),b"JSON")
        data += header + struct.pack("<I4s", len(self.bin), b"BIN\0") + self.bin
        (OUT/(self.name+".glb")).write_bytes(data)
        print(f"{self.name}.glb : {len(data):,} bytes, {len(self.doc['meshes'])} unique meshes")

def tr(x=0.,y=0.,z=0.):
    m = np.eye(4)
    m[:3,3] = (x,y,z)
    return m


def rx(a):
    m = np.eye(4)
    m[1:3,1:3] = [[cos(a),-sin(a)],[sin(a),cos(a)]]
    return m


def rz(a):
    m = np.eye(4)
    m[:2,:2] = [[cos(a),-sin(a)],[sin(a),cos(a)]]
    return m


def scale(x=1.,y=1.,z=1.):
    return np.diag([x,y,z,1.])


def mount(a,b,length=1.):
    d = b-a
    return tr(*a) @ rx(atan2(-d[1],d[2])) @ scale(z=length)


def ram(parts, name, barrel, rod, a, b, length=1.):
    first = mount(a, b, length)
    end = first.copy()
    end[:3,3] = b
    parts[name+"Cylinder"] = barrel,first
    parts[name+"Piston"] = rod,end


def location(m):
    return m[:3,3]


def leg(nose, side, frame, dims):
    height, _, radius, nose_z, main_z, track = [a[frame] for a in dims]
    prefix = "Nose" if nose else "Main"
    if nose:
        station = tr(0.,-.304,nose_z)
        radius = .274
    else:
        station = tr(side*(track-.245),-.58,main_z) @ scale(side)
    length = height-radius+station[1,3]
    axle = tr(0.,-length,0.)
    parts = {"Crown":(prefix+"Crown",tr()), "Sleeve":(prefix+"Piston",axle),
             "Axle":(prefix+"Axle",axle)}
    factor = radius/.385
    if nose:
        well = tr(0.,-.141-.072*(nose_z+4.5)-.009*(frame==2),0.) @ rx(.073)
        parts["Well"] = "NoseWell",well
        for s,label in [(-1,"Inner"),(1,"Outer")]:
            parts[label] = "NoseDoor",well @ tr(s*.343,-.025,0.) @ scale(s)
        for s,label in [(-1,"WheelL"),(1,"Wheel")]:
            parts[label] = "Roll",axle @ tr(s*.137) @ scale(s*factor,factor,factor)
    else:
        parts["Well"] = "MainWell",tr()
        parts["Inner"] = "MainInner",tr(-.445,-.310,0.) @ rz(radians(-84))
        parts["Outer"] = "MainOuter",tr(.426,.032,0.) @ rz(radians(82))
        parts["Wheel"] = "Roll",axle @ tr(.245) @ scale(factor,factor,factor)
    if nose:
        for label in ("Inner","Outer"):
            parts[label] = "NoseDoor",parts[label][1] @ rz(radians(78))
    upper = np.array([0.,-.927 if nose else -.694,.107])
    lower = np.array([0.,(.340 if nose else .172)-length,.107])
    center = (upper+lower)*.5
    center[2] += sqrt(.397**2-((upper[1]-lower[1])*.5)**2)
    parts["Upper"] = "TopLink",mount(upper,center)
    parts["Lower"] = "FootLink",mount(lower,center)
    a = np.array([0.,-.303,2.107] if nose else [0.,-.247,-1.680])
    b = np.array([0.,-.810,.110] if nose else [0.,-.648,-.110])
    ram(parts,"Drag","DragCylinder","DragRod",a,b,1.235 if nose else 1.)
    return station,parts


def assembly(frame, dims):
    stations = {}
    for key,side in (("Port",-1),("Star",1),("Nose",0)):
        stations[key] = leg(side==0,side,frame,dims)
    deck = rx(.125)
    spoiler = {"Deck":("AirDeck",deck), "Panel":("AirPanel",deck)}
    ram(spoiler,"Lift","BrakeBarrels","BrakeRods",
        location(deck @ tr(0.,-.095,.679)),location(deck @ tr(0.,-.097,1.32)))
    stations["Speed"] = tr(0.,1.09,.06),spoiler
    angle = rx(-.215)
    hook = {"Bed":("TailMount",tr()), "Arm":("HookArm",angle),
            "Point":("HookPoint",angle @ tr(0.,0.,2.345))}
    ram(hook,"Pull","HookCylinder","HookRod",np.array([.103,.035,.65]),
        location(angle @ tr(.103,0.,1.129)))
    stations["Hook"] = tr(0.,-.721,2.85),hook
    # Along the measured trailing edges. VX09 needs split leaves because of
    # the intervening fairing. NF's FlapL / FlapR are already movable.
    if frame != 0:
        strips = [(2.94,.008,4.667,2.80)] if frame==1 else [
            (3.42,-.036,5.58,1.74),(6.32,-.137,4.537,2.07)]
        u = unit(np.array([1.,-.0208,.239] if frame==1 else [1.,-.036,-.796]))
        w = unit(np.cross(u,[0.,1.,0.]))
        for i,(x,y,z,span) in enumerate(strips):
            pivot = tr(x,y,z)
            pivot[:3,:3] = np.stack([u*span/2.80,np.cross(w,u),w],axis=1)
            for side,s in [("L",-1),("R",1)]:
                stations[f"Fowler{side}{i}"] = scale(s) @ pivot, {
                    "Guide":("FlapGuide",tr()), "Panel":("FlapPanel",tr())}
    return stations


def package(geo, name, dims, tile_size, parked=False):
    glb = GLB(name,tile_size)
    meshes = {} if parked else {label:glb.mesh(label,item) for label,item in geo.items()}
    for frame in range(3):
        arrangement = assembly(frame,dims)
        offset = tr((frame-1)*20.)
        if parked:
            parts = [transform(*geo[key],station @ matrix)
                     for station,items in arrangement.values() for key,matrix in items.values()]
            label = f"Park{frame}"
            glb.node(label,offset,mesh=glb.mesh(label,combine(parts)))
        else:
            root = glb.node(f"Kit{frame}",offset)
            for key,(matrix,items) in arrangement.items():
                label = key+str(frame)
                joint = glb.node(label,matrix,root)
                for part,(ref,local) in items.items():
                    glb.node(label+part,local,joint,meshes[ref])
    glb.save()


def cad_placement(matrix):
    """Convert a rigid glTF instance to explicit editable Forma commands."""
    change = np.array([[1.,0.,0.],[0.,0.,-1.],[0.,1.,0.]])
    basis = change @ matrix[:3,:3] @ change.T
    stretch = np.linalg.norm(basis,axis=0)
    if np.linalg.det(basis)<0:
        stretch[0] *= -1
    r = basis/stretch
    angles = [atan2(r[2,1],r[2,2]),atan2(-r[2,0],np.linalg.norm(r[2,1:])),atan2(r[1,0],r[0,0])]
    shift = change @ matrix[:3,3]*1000
    result = ""
    def cmd(label, values):
        return " | "+label+"("+",".join(f"{v:.9f}".rstrip("0").rstrip(".") for v in values)+")"
    if not np.allclose(stretch,1.):
        result += cmd("scale",stretch)
    for d,angle in enumerate(angles):
        if abs(angle)>1.e-8:
            result += cmd("rot",np.eye(3)[d]*degrees(angle))
    return result+cmd("move",shift)


def cad_source(forma, frame, dims):
    """Save an assembled editable copy. KX27 includes every part family."""
    defs = defaultdict(list)
    for line in Mill().write().splitlines()[1:]:
        label,expr = line.split(" = ")
        group,part = label.split("_",1)
        defs[group].append((part,expr.split(" | group(")[0]))
    rows = ["# Falcon / " + ["Nightfalcon", "KX27", "VX09"][frame] + " landing systems",
            "# Ground datum z=0. Native editable service assembly. Rebuild using parts.py and build.py.",
            'units("mm")']
    for joint,(mounting,items) in assembly(frame,dims).items():
        for leaf,(shape,local) in items.items():
            pose = cad_placement(tr(y=dims[0][frame]) @ mounting @ local)
            name = joint+"_"+leaf
            rows.append("\n# "+name)
            for part,expr in defs[shape]:
                rows.append(f'{name}_{part} = {expr}{pose} | group("{name}")')
    source = "\n".join(rows)+"\n"
    run = subprocess.run([forma,"eval","--scene","--strict","--json"],input=source, text=True, capture_output=True)
    if run.returncode:
        raise RuntimeError(run.stderr + run.stdout[:1000])
    solids = json.loads(run.stdout)["parts"]
    assert all(g["watertight"] and g["consistent_winding"] for g in solids.values())
    assert abs(min(g["bbox_min"][2] for g in solids.values()))<.01
    print(f"assembly.forma : {len(solids)} assembled watertight components")
    (SRC/"assembly.forma").write_text(source,encoding="utf8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--forma",default=os.getenv("FORMA_BIN") or shutil.which("forma")
                        or str(Path.home()/"Apps"/"Forma"/"forma.exe"))
    parser.add_argument("--cad",type=int,choices=(0,1,2),help="Generate only the native Forma service assembly")
    args = parser.parse_args()
    dims = rig_dimensions()
    if args.cad is not None:
        cad_source(args.forma,args.cad,dims)
        return
    cad_source(args.forma,1,dims)
    with tempfile.TemporaryDirectory(dir=SRC) as temp:
        fine = machine(args.forma,False,Path(temp))
        package(fine,"gear",dims,128)
        coarse = machine(args.forma,True,Path(temp))
        package(coarse,"gear_lite",dims,64)
        package(coarse,"parked",dims,48,True)


if __name__=="__main__":
    main()

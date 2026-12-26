"""Asset-only tests. Never starts the game, captures frames or touches saves."""
from collections import Counter
import json
import struct
import numpy as np
from PIL import Image
import trimesh
from fabricate import GAME


def attributes(path):
    # Inspect secondary UVs directly. General scene readers often discard
    # extra texture charts if the portable glTF material uses only channel 0.
    data = path.read_bytes()
    sig, version, length, size, kind = struct.unpack_from("<4sIII4s",data)
    assert (sig,version,length,kind)==(b"glTF",2,len(data),b"JSON")
    doc = json.loads(data[20:20+size])
    assert len(doc["materials"])==1
    binary = memoryview(data)[28+size:]

    def read(key):
        a = doc["accessors"][key]
        v = doc["bufferViews"][a["bufferView"]]
        dtype = {5126:"<f4",5125:"<u4",5123:"<u2",5121:"u1"}[a["componentType"]]
        n = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        return np.frombuffer(binary,dtype=dtype,count=n*a["count"],
                             offset=v["byteOffset"]).reshape((-1,n))

    seen = set()
    for node in doc["nodes"]:
        assert all(k not in node for k in ("matrix","translation","rotation","scale"))
        assert node["name"] not in seen
        seen.add(node["name"])
        mesh = doc["meshes"][node["mesh"]]
        assert len(mesh["primitives"])==1
        part = mesh["primitives"][0]
        attrs = {k:read(v) for k,v in part["attributes"].items()}
        count = len(attrs["POSITION"])
        assert all(len(v)==count and np.isfinite(v).all() for v in attrs.values())
        assert read(part["indices"]).max()<count
        assert len(read(part["indices"]))%3==0
        assert np.allclose(np.linalg.norm(attrs["NORMAL"],axis=1),1.,atol=.001)
        assert attrs["TEXCOORD_1"][:,0].min() > .47
        assert attrs["TEXCOORD_1"].max()<=1.00001
        assert np.all(attrs["COLOR_0"][:,3]%16==8)
    return seen


def readback(name):
    file = GAME/(name+".glb")
    scene = trimesh.load_scene(file,process=False)
    nodes = attributes(file)
    assert nodes == set(scene.geometry)
    assert {"Mass","Trim"}<=nodes
    total = 0
    for tag, mesh in scene.geometry.items():
        assert len(mesh.vertices) > 0
        assert mesh.area_faces.min() > 1.e-12, (name,tag,"zero area")
        normal = mesh.vertex_normals[mesh.faces]
        assert np.min((normal * mesh.face_normals[:,None,:]).sum(-1))>.64, (name,tag,"normal")
        # Only discard discontinuous chart normals for the topology test.
        # Keep texture and normal seams intact in the actual game assets.
        welded = mesh.copy()
        welded.merge_vertices(merge_tex=True,merge_norm=True)
        assert welded.unique_faces().all(), (name,tag,"duplicate faces")
        assert welded.is_volume, (name,tag,"open edge or winding")
        total += len(mesh.faces)
    print(f"{name:14} {len(nodes):2d} groups  {total:5d} triangles  "
          f"{np.round(scene.bounds[:,1],2).tolist()} m Y")
    return scene, total


def overlap(triangles, low, high):
    """Exact triangle vs rectangular flight corridor, including sloping faces."""
    low, high = np.asarray(low), np.asarray(high)
    possible = ((triangles.max(axis=1)>=low) & (triangles.min(axis=1)<=high)).all(axis=1)
    for i in np.flatnonzero(possible):
        polygon = triangles[i]
        for j in range(3):
            for sign,limit in ((1,low[j]),(-1,high[j])):
                output = []
                prev = polygon[-1]
                a = (prev[j]-limit)*sign
                for p in polygon:
                    b = (p[j]-limit)*sign
                    if (a>=0)!=(b>=0):
                        output.append(prev+(p-prev)*(a/(a-b)))
                    if b>=0:
                        output.append(p)
                    prev, a = p,b
                polygon = output
                if not output:
                    break
            if not polygon:
                break
        if polygon:
            return np.asarray(polygon).mean(axis=0)
    return None


def void(name,triangles,low,high):
    contact = overlap(triangles,low,high)
    assert contact is None, (name,"obstruction at",contact)


def check_shelter(assets, ice):
    vault = assets["PolarVault" if ice else "MesaVault"]
    cap = assets["PolarBerms" if ice else "MesaButtes"]
    span = 19.2 if ice else 17.2
    spacing = 114. if ice else 92.
    x0 = 124. if ice else 120.
    assert x0 - cap.bounds[0,2] < 200.
    assert {"Code0","Code1","Code2"}<=set(vault.geometry)
    speed = {"Inner":1.,"Outer":.5,"StageA":1./3.,"StageB":2./3.}
    for track in speed:
        for side in ("L","R"):
            assert track+side in vault.geometry
    open_bay = []
    for node,m in vault.geometry.items():
        tris = m.triangles.copy()
        if node[:-1] in speed:
            sign = -1 if node.endswith("L") else 1
            tris[:,:,0] += sign*span*speed[node[:-1]]
            if node.startswith("Inner"):
                assert overlap(m.triangles,(-.24,1.,-.8),(.24,6.,0.)) is not None
        open_bay.append(tris)
    clear = np.vstack(open_bay)
    void("open aperture",clear,(-16.,.2,-34.),(16.,8.57,3.))
    void("crane lane",clear,(-9.,.2,-48.),(9.,8.42,3.))
    overburden = np.vstack([g.triangles for g in cap.geometry.values()])
    for c in (-spacing,.0,spacing):
        void("earth cover",overburden,(c-19.,.2,-50.),(c+19.,10.,5.))


def verify():
    names = ("MesaVault","MesaButtes","MesaTower","PolarVault","PolarBerms",
             "PolarTower","Spur04","IceStation","Azimuth")
    assets, stats = {}, Counter()
    for name in names:
        scene, count = readback(name)
        assets[name] = scene
        stats["triangles"] += count
        stats["groups"] += len(scene.geometry)
        if name!="Azimuth":
            assert scene.bounds[0,1]<-.12
    check_shelter(assets,False)
    check_shelter(assets,True)
    passage = np.vstack([g.triangles for g in assets["Spur04"].geometry.values()])
    void("194m through-bore",passage,(-24.5,.55,-195.),(24.5,20.,1.))
    void("liner soffit",passage,(-12.,.55,-195.),(12.,25.93,1.))
    assert assets["Spur04"].bounds[0,0]-116. > -200.
    assert assets["IceStation"].bounds[0,0]-127. > -200.
    drive = assets["Azimuth"]
    assert -.05 < drive.bounds[0,1] <= 0.
    for key,axis in (("MesaTower",(-7.75,39.,-1.5)),("PolarTower",(6.8,42.60,-2.2)),
                     ("IceStation",(13.,51.086,-4.))):
        body = assets[key].geometry["Mass"].vertices
        near = np.linalg.norm(body[:,[0,2]]-np.asarray(axis)[[0,2]],axis=1)<1.32
        assert abs(body[near,1].max()-axis[1])<.03, key
    tex = np.asarray(Image.open(GAME/"runoff.png"))
    assert tex.shape==(512,512,4)
    assert np.min(np.std(tex,axis=(0,1)))>5.
    print(f"OK / {len(assets)} GLBs, {stats['groups']} welded volumes, "
          f"{stats['triangles']} unique asset triangles, clear doors and bore.")

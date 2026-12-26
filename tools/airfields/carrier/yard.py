"""Native CAD to Godot. All dimensions in metres. +Y up, -Z forward.

Bob and Forma work in XY/+Z. Conversion is isolated here. Each tool generates
full, closed parts. The packer only combines materials and draw groups, leaving
moving assemblies in pivot-local coordinates and repeated parts unexpanded.
"""
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

import numpy as np
from scipy.spatial.transform import Rotation

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parents[2] / "game" / "airfields" / "carrier"

# Enamel, bare metal and glass use the same identifiers on all subassemblies.
# name: sRGB, exposed metal fraction, microfacet roughness, static AO, luminosity
FINISH = {
    "bottom": ("782f2d", .28, .75, .86),
    "boot": ("252b2f", .18, .66, .93),
    "battleship": ("6a7b86", .33, .60, .96),
    "light": ("9caeb5", .27, .51, .97),
    "trim": ("c2cecf", .31, .51, .96),
    "deck": ("4a5155", .23, .79, 1),
    "girder": ("52616f", .45, .61, .80),
    "rib": ("82959c", .41, .55, .94),
    "weld": ("393f42", .45, .54, .69),
    "slab": ("384955", .38, .58, .84),
    "black": ("232a30", .31, .7, .64),
    "tread": ("283338", .47, .66, .79),
    "rubber": ("21282c", .07, .85, .85),
    "glass": ("1a3f4d", .51, .17, .94),
    "brass": ("b99657", .82, .35, .9),
    "steel": ("8e9fa4", .76, .37, .97),
    "chrome": ("c3ced2", .87, .25, 1),
    "ivory": ("e0e3d8", .13, .62, 1),
    "warning": ("e7a734", .18, .57, .94),
    "tow": ("ffc330", .18, .46, .98),
    "red": ("bd4029", .18, .53, .99),
    "rescue": ("db5438", .21, .52, .94),
    "cold": ("a3e8ff", .12, .26, 1, 3.3),
    "lit": ("ffdb9c", .06, .24, 1, 3.6),
    "marker": ("ff3724", .09, .21, 1, 4),
    "caution": ("ff9528", .07, .23, .97, 3.2),
    "green": ("50fdda", .14, .3, .99, 3.3),
    "star": ("f1feff", .14, .24, 1, 4.0),
}


def fmt(x):
    return f"{x:.6f}".rstrip("0").rstrip(".") or "0"


def vec(s):
    return "(" + ",".join(map(fmt, s)) + ")"


def pt(v):
    x, y, z = v
    return vec((x, -z, y))


def xy(vertices):
    return "[" + ",".join(vec((x, -z)) for x, z in vertices) + "]"


def line(a, b, r, n=8):
    return f"tube([{pt(a)},{pt(b)}],r={fmt(r)},segs={n})"


def box(size, at, bevel=0, kind="all", turns=None, sides=1):
    w, h, d = size
    shape = f"box{vec((w, d, h))}"
    if bevel:
        shape += f" | bevel({kind},{fmt(bevel)},{sides})"
    if turns:
        shape += " | rot" + pt(turns)
    return shape + " | move" + pt(at)


def tube(points, r, n=8):
    return f"tube([{','.join(pt(p) for p in points)}],r={fmt(r)},segs={n})"


def drum(r, length, at, axis="y", n=16):
    return (f"cyl({fmt(r)},{fmt(length)},axis=" + dict(x="x", y="z", z="y")[axis]
            + f",segs={n},at={pt(at)})")


def prism(contour, low, high):
    return f"extrude2d({xy(contour)},h={fmt(high-low)}) | move(0,0,{fmt(low)})"


def loft(levels):
    stations = [f"({fmt(y)},{xy(outline)})" for y, outline in levels]
    n = len(levels[0][1])
    assert all(len(o) == n for _, o in levels)
    return f"loft([{','.join(stations)}],segs={n},align=false)"


def chamfer(cx, cz, width, depth, cut=1.):
    x, z = width*.5, depth*.5
    return [(cx+a, cz+b) for a, b in (
        (-x+cut, -z), (-x, -z+cut), (-x, z-cut), (-x+cut, z),
        (x-cut, z), (x, z-cut), (x, -z+cut), (x-cut, -z))]


def native_tool(name):
    exe = shutil.which(name)
    if exe:
        return exe
    home = Path.home()
    default = home/".local"/"bin"/"bob.exe" if name == "bob" else home/"Apps"/"Forma"/"forma.exe"
    if not default.is_file():
        raise FileNotFoundError(f"Install {name} on PATH to rebuild the ship.")
    return str(default)


class Cad:
    def __init__(self, name, tool="bob"):
        self.name, self.tool = name, tool
        self.parts = {}
        self.lines = [
            "# CV-18. Native Z up, +Y towards the bow. Metres.",
            "# Assembly names precede the first underscore. Each line is a CAD solid.",
            "# Use the named marine finishes from yard.py for packed Godot materials.",
        ]

    def add(self, group, mat, geometry, tag=""):
        if mat not in FINISH:
            raise KeyError(mat)
        name = f"{group}_{tag + '_' if tag else ''}{len(self.parts):04d}"
        self.parts[name] = (group, mat)
        rgb, metal, rough, *_ = FINISH[mat]
        color = vec([x/255 for x in bytes.fromhex(rgb)])
        self.lines.append(f'{name} = {geometry} | mat("{mat}",color={color},metallic={metal},roughness={rough})')

    def part(self, group, mat, size, at, bevel=0, kind="all", turns=None, sides=1, tag=""):
        self.add(group, mat, box(size, at, bevel, kind, turns, sides), tag)

    def strut(self, group, mat, a, b, r, n=8):
        self.add(group, mat, line(a, b, r, n))

    def cylinder(self, group, mat, r, length, at, axis="y", n=16):
        self.add(group, mat, drum(r, length, at, axis, n))

    def evaluate(self, temp, groups, preserve=None, editable=None):
        suffix = ".pipe" if self.tool == "bob" else ".forma"
        entry = temp / (self.name + suffix)
        artifact = temp / (self.name + ".glb")
        source = "\n".join(self.lines) + "\n"
        pieces = self.parts
        if editable:
            source = (editable / entry.name).read_text(encoding="utf-8-sig")
            pieces = {}
            required = {group for group, _ in self.parts.values()}
            for line_number, statement in enumerate(source.splitlines(), start=1):
                match = re.match(r'^\s*(\w+)\s*=.*\|\s*mat\(\s*"(\w+)"',statement)
                if not match:
                    continue
                key, finish = match.groups()
                group = key.split("_",1)[0]
                if key in pieces or group not in required or finish not in FINISH:
                    raise ValueError(f"{entry.name}:{line_number} invalid name or material {key}/{finish}")
                pieces[key] = (group,finish)
            missing = required - {group for group, _ in pieces.values()}
            if missing:
                raise ValueError(f"Missing assemblies in {entry.name}: {missing}")
        entry.write_text(source, encoding="utf-8")
        if preserve:
            preserve.mkdir(parents=True, exist_ok=True)
            (preserve / entry.name).write_text(source, encoding="utf-8")
        command = [native_tool(self.tool), "eval", "--strict", "--scene", "--out", artifact, entry]
        proc = subprocess.run(command, capture_output=True, text=True, errors="replace")
        if proc.returncode != 0:
            problems = [x for x in (proc.stdout+proc.stderr).splitlines()
                        if any(s in x.lower() for s in ("err", "warn", "fail", "nm=1", "wt=no"))]
            print("\n".join(problems[:12]))
            raise ValueError(f"Native CAD call failed: {self.name} " + (proc.stdout+proc.stderr)[-550:])
        data = unpack(artifact)
        if set(data) != pieces.keys():
            raise ValueError(f"Changed native parts: {set(data) ^ set(pieces)}")
        for key, (group, mat) in pieces.items():
            positions, normals, faces, *_ = data[key]
            groups.setdefault(group, []).append((positions, normals, faces, mat))
        print(f"{self.tool:5s} {self.name:21s} {len(data):4d} solids", flush=True)


def unpack(path):
    raw = path.read_bytes()
    length, = struct.unpack_from("<I", raw, 12)
    meta = json.loads(raw[20:20+length])
    payload = memoryview(raw)[28+length:]

    def attribute(index):
        acc = meta["accessors"][index]
        view = meta["bufferViews"][acc["bufferView"]]
        n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
        fmt = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]]
        assert "byteStride" not in view
        return np.frombuffer(payload, dtype=fmt, count=acc["count"]*n,
            offset=view.get("byteOffset", 0) + acc.get("byteOffset", 0)).reshape(-1, n)

    parts = {}
    for node in meta["nodes"]:
        if "mesh" not in node:
            continue
        assert "matrix" not in node and "children" not in node
        piece, = meta["meshes"][node["mesh"]]["primitives"]
        attrs = piece["attributes"]
        geom = [attribute(attrs[key]) for key in ("POSITION", "NORMAL")]
        geom.append(attribute(piece["indices"]).reshape(-1, 3))
        # Forma shares the same primitive under multiple affine instances.
        # Bake each local transform and apply its normal matrix exactly once.
        if {"rotation", "translation", "scale"} & node.keys():
            basis = Rotation.from_quat(node.get("rotation", [0,0,0,1])).as_matrix()
            basis *= np.asarray(node.get("scale", [1.,1.,1.]))[None,:]
            geom[0] = (geom[0] @ basis.T + node.get("translation", [0.,0.,0.])).astype(np.float32)
            n = geom[1] @ np.linalg.inv(basis)
            geom[1] = (n / np.linalg.norm(n, axis=1)[:,None]).astype(np.float32)
            if np.linalg.det(basis) < 0:
                geom[2] = geom[2][:,::-1]
        geom.extend(attribute(attrs[key]) for key in ("COLOR_0", "TEXCOORD_0", "TEXCOORD_1") if key in attrs)
        parts[node["name"]] = geom
    return parts


def srgb8(rgb):
    col = np.array(list(bytes.fromhex(rgb)), dtype=np.float32) / 255
    lin = np.where(col <= .04045, col/12.92, ((col+.055)/1.055)**2.4)
    return np.round(lin*255).astype(np.uint8)


def write_scene(path, groups):
    """One draw per functional batch; native CAD pivots are never recentered.
    Vertex colors are linear sRGB, UV = metal / roughness, UV2 = AO / lumens.
    The in-engine metal shader adds normal, oxide, salt and rain variations.
    """
    data = bytearray()
    views, accessors, meshes, nodes = [], [], [], []
    refs = [views, accessors, meshes, nodes]
    scene = {"asset": {"version": "2.0", "generator": "Falcon / Tideway shipyard"},
             **dict(zip(("bufferViews","accessors","meshes","nodes"), refs)),
             "materials": [{"name": "MarineEnamel", "pbrMetallicRoughness": {
                 "baseColorFactor": [1.,1.,1.,1.], "metallicFactor": .31, "roughnessFactor": .6}}]}

    def stream(arr, component=5126, bounds=False, normalized=False):
        arr = np.ascontiguousarray(arr, {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[component])
        kind = ["", "SCALAR", "VEC2", "VEC3", "VEC4"][arr.shape[1]]
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": arr.nbytes,
                      "target": 34963 if kind == "SCALAR" else 34962})
        data.extend(arr.tobytes())
        data.extend(b"\0" * (-len(data) % 4))
        acc = {"bufferView": len(views)-1, "componentType": component, "count": len(arr), "type": kind}
        if normalized:
            acc["normalized"] = True
        if bounds:
            acc.update(min=arr.min(axis=0).tolist(), max=arr.max(axis=0).tolist())
        accessors.append(acc)
        return len(accessors)-1

    total = 0
    for key, parts in groups.items():
        counts = [len(piece[0]) for piece in parts]
        starts = np.cumsum([0]+counts[:-1])
        points = np.concatenate([part[0] for part in parts])
        normals = np.concatenate([part[1] for part in parts])
        faces = np.concatenate([part[2].astype(np.int32)+offset for offset, part in zip(starts, parts)])
        assert np.isfinite(points).all() and np.isfinite(normals).all()
        assert faces.max() < len(points) and faces.min() >= 0
        area = np.linalg.norm(np.cross(points[faces[:,1]]-points[faces[:,0]],
                                       points[faces[:,2]]-points[faces[:,0]]), axis=1)
        faces = faces[area > 1e-10]
        total += len(faces)
        pigments = []
        metric = []
        for *_, material in parts:
            color, metal, rough, ao, *lum = FINISH[material]
            pigments.append([*srgb8(color),255])
            metric.append((metal, rough, ao, lum[0] if lum else 0.))
        colors = np.repeat(pigments, counts, axis=0)
        shape = np.repeat(metric, counts, axis=0)
        attributes = {
            "POSITION": stream(points, bounds=True), "NORMAL": stream(normals),
            "COLOR_0": stream(colors, 5121, normalized=True),
            "TEXCOORD_0": stream(shape[:,:2]), "TEXCOORD_1": stream(shape[:,2:])}
        index = stream(faces.reshape(-1,1), 5123 if len(points)<=65535 else 5125)
        draw = {"attributes": attributes, "indices": index, "material": 0, "mode": 4}
        nodes.append({"name": key, "mesh": len(meshes)})
        meshes.append({"name": key, "primitives": [draw]})

    scene["scenes"] = [{"name": path.stem, "nodes": list(range(len(nodes)))}]
    scene["scene"] = 0
    scene["buffers"] = [{"byteLength": len(data)}]
    header = bytearray(json.dumps(scene, separators=(",",":")).encode("utf8"))
    header.extend(b" " * (-len(header) % 4))
    size = 28 + len(header) + len(data)
    OUT.mkdir(parents=True, exist_ok=True)
    payload = (struct.pack("<4s4I", b"glTF", 2, size, len(header), 0x4E4F534A) + header
               + struct.pack("<2I", len(data), 0x004E4942) + data)
    if not path.exists() or path.read_bytes() != payload:
        path.write_bytes(payload)
    print(f"{path.name}: {len(nodes)} batches, {total:,} tris, {size/1048576:.2f} MiB")
    checked = unpack(path)
    assert set(checked) == set(groups)
    for name, (verts, normals, triangles, color, material, light) in checked.items():
        if not np.isclose(np.linalg.norm(normals, axis=1), 1, atol=2e-4).all():
            raise ValueError(f"{name} has invalid normals")
        assert np.isfinite(verts).all() and triangles.max() < len(verts)
        assert np.all((material >= 0.) & (material <= 1.)) and light.min() >= 0


def compile_parts(target, modules, preserve=None, editable=None):
    groups = {}
    with tempfile.TemporaryDirectory(prefix="Tideway-") as temp:
        for mod in modules:
            mod.evaluate(Path(temp), groups, preserve, editable)
    write_scene(OUT / (target+".glb"), groups)

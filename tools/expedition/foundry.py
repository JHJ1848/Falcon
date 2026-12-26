"""Bake metre-scale, Y-up expedition assets from editable Bob and Forma stock.

Call 'python tools/expedition/sites.py'. No project import, renderer or network
is required. The survey grade lives in res://expedition/reserve.gd.
"""
import json
import os
import shutil
import struct
import subprocess
import tempfile
from collections import defaultdict
from math import cos, sin, pi, radians
from pathlib import Path

for key in ("OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS", "OMP_NUM_THREADS", "RAYON_NUM_THREADS"):
    os.environ[key] = "1"

import numpy as np
import trimesh

HERE = Path(__file__).resolve().parent
DEST = HERE.parents[1] / "game" / "expedition"
UP = np.array((0., 1., 0.))
IDENTITY = np.eye(3)
STOCK = {}


def stock():
    """The two modellers export in the same GLB axes. No negative scales."""
    bob = shutil.which("bob") or Path.home() / ".local/bin/bob.exe"
    forma = shutil.which("forma") or Path.home() / "Apps/Forma/forma.exe"
    with tempfile.TemporaryDirectory() as tmp:
        for tool, src in ((bob, "fabric.pipe"), (forma, "mechanical.forma")):
            dest = Path(tmp) / (src + ".glb")
            report = subprocess.run([str(tool), "eval", "--strict", "--scene",
                                     "--out", str(dest), str(HERE / src)],
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            if report.returncode:
                raise RuntimeError(report.stdout.decode("utf-8", "replace"))
            scene = trimesh.load_scene(dest, process=False)
            for node in scene.graph.nodes_geometry:
                mat, key = scene.graph[node]
                part = scene.geometry[key].copy().apply_transform(mat)
                assert part.volume > 0 and part.is_winding_consistent, node
                STOCK[node] = (np.asarray(part.vertices), np.asarray(part.vertex_normals),
                               np.asarray(part.faces, dtype=int))


def rx(deg):
    a = radians(deg)
    return np.array([[1, 0, 0], [0, cos(a), -sin(a)], [0, sin(a), cos(a)]])


def ry(deg):
    a = radians(deg)
    return np.array([[cos(a), 0, sin(a)], [0, 1, 0], [-sin(a), 0, cos(a)]])


def rz(deg):
    a = radians(deg)
    return np.array([[cos(a), -sin(a), 0], [sin(a), cos(a), 0], [0, 0, 1]])


def unit(v):
    return v / np.linalg.norm(v)


def toward(up):
    u = unit(up)
    x = unit(np.cross(u, (0., 0., 1.) if abs(u[2]) < .95 else (1., 0., 0.)))
    return np.stack([x, u, np.cross(x, u)], axis=1)


# sRGB and the analytic surface class in industrial.gdshader. Tiling is in
# absolute metres so neighbouring truss sections share the same weathering.
COLORS = {
    "paint": ("D8D2B9", 0), "fog": ("8D9D99", 0), "unit": ("BDC3B6", 0),
    "hazard": ("F1AE25", 0), "ochre": ("DA6521", 0), "ember": ("C44023", 0),
    "teal": ("348089", 0), "navy": ("334C55", 0), "blue": ("4A7E9D", 0),
    "leaf": ("6A775D", 0), "lichen": ("A19674", 0), "signal": ("FF6412", 0),
    "enamel": ("EDF2F1", 0), "slate": ("445264", 0),
    "alloy": ("828E92", 1), "steel": ("47535B", 1), "iron": ("333D41", 1),
    "alum": ("B8C6C6", 1), "wire": ("1F262D", 1),
    "oxide": ("91482D", 2), "rust": ("693927", 2), "burnt": ("504239", 2),
    "pad": ("9D9991", 3), "darkpad": ("646567", 3), "sand": ("AD8F73", 3),
    "black": ("24282E", 4), "rubber": ("373D40", 4),
    "glass": ("476E77", 5), "frost": ("84A3AE", 5),
    "red": ("FF2B0F", 6), "nav": ("77F0F2", 6), "lane": ("FFCC6A", 6),
    "snow": ("DAE5EE", 7), "ice": ("98B8D4", 7),
    "tarmac": ("645F5D", 8), "strip": ("D6BE8E", 9), "stone": ("967463", 3)
}


class Site:
    def __init__(self, name):
        self.name = name
        self.groups = defaultdict(list)
        self.parts = 0

    def record(self, group, points, normals, faces, color):
        pigment, category = COLORS[color]
        rgb = np.array(list(bytes.fromhex(pigment))) / 255.
        # The GLB carries linear vertex paint for other viewers. The x
        # coordinate of UV0 doubles as an exact surface ID in the game.
        color_data = np.tile(np.where(rgb < .04045, rgb / 12.92,
                                      ((rgb + .055) / 1.055) ** 2.4), (len(points), 1))
        uv = np.column_stack((category + .45 + .12 * normals[:, 0], .5 + normals[:, 2] * .23))
        if group.startswith("Rock"):
            # relief.gdshader expects signed cross-track metres + cavity.
            # Keep the old riverbed / service roads off the summit.
            uv[:, 0] = 875. + points[:, 0]
            uv[:, 1] = .68 + .23 * normals[:, 1]
        self.groups[group].append((points, normals, color_data, uv, faces))
        self.parts += 1

    def p(self, form, center, size, color, group="Plant", axes=IDENTITY):
        verts, normals, faces = STOCK[form]
        size = np.broadcast_to(size, (3,))
        assert np.all(size > .00001) and np.linalg.det(axes) > .99, (form, center, size)
        normals = (normals / size) @ axes.T
        normals /= np.linalg.norm(normals, axis=1)[:, None]
        self.record(group, (verts * size) @ axes.T + center, normals, faces, color)

    def mesh(self, group, points, triangles, color):
        mesh = trimesh.Trimesh(points, triangles, process=False)
        assert min(mesh.area_faces) > .000001, group
        self.record(group, mesh.vertices, mesh.vertex_normals, mesh.faces, color)

    def bar(self, first, end, diameter, color, group="Plant", form="Rod"):
        a, b = np.asarray(first), np.asarray(end)
        vec = b - a
        h = np.linalg.norm(vec)
        if h <= .001:
            return
        self.p(form, (a+b)/2, (diameter, h, diameter), color, group, toward(vec))

    def split_bore(self, sources, targets, radius=18.):
        """Disjoint wall and soffit batches keep a clean centreline pass
        entirely outside their broad-phase collision boxes. No approximated
        colliders, hidden copies or duplicate rendering of cut triangles."""
        original = [chunk for group in sources for chunk in self.groups.pop(group)]
        for p, n, rgb, uv, faces in original:
            x = p[faces, 0]
            left, right = x.max(axis=1) < -radius, x.min(axis=1) > radius
            for key, mask in zip(targets, (left, ~(left | right), right)):
                if not mask.any():
                    continue
                ix, tri = np.unique(faces[mask].ravel(), return_inverse=True)
                self.groups[key].append((p[ix], n[ix], rgb[ix], uv[ix], tri.reshape(-1, 3)))

    def write(self):
        doc = {"asset": {"version": "2.0", "generator": "Falcon | Bob + Forma"},
               "buffers": [{}], "bufferViews": [], "accessors": [], "meshes": [],
               "nodes": [], "scene": 0, "scenes": [{"nodes": []}],
               "materials": [{"name": "Anodized",
                              "pbrMetallicRoughness": {"metallicFactor": .18, "roughnessFactor": .61}}]}
        data = bytearray()

        def push(array, dtype, kind, target=34962, bounds=False):
            material = np.ascontiguousarray(array, dtype=dtype)
            assert np.isfinite(material).all()
            view = {"buffer": 0, "byteOffset": len(data), "byteLength": material.nbytes, "target": target}
            data.extend(material.tobytes())
            data.extend(b"\x00" * (-len(data) % 4))
            acc = {"bufferView": len(doc["bufferViews"]), "count": len(material), "type": kind,
                   "componentType": {"<f": 5126, "<H": 5123, "<I": 5125}[dtype]}
            if bounds:
                acc["min"] = material.min(axis=0).tolist()
                acc["max"] = material.max(axis=0).tolist()
            doc["bufferViews"].append(view)
            doc["accessors"].append(acc)
            return len(doc["accessors"])-1

        triangle_count = 0
        for group, items in self.groups.items():
            columns = list(zip(*items))
            p, n, rgb, uv = [np.concatenate(field) for field in columns[:4]]
            offsets = np.cumsum([0] + [len(v) for v in columns[0]])
            f = np.concatenate([face+offset for face, offset in zip(columns[-1], offsets)]).reshape(-1)
            assert f.min() >= 0 and f.max() < len(p) and np.abs(np.linalg.norm(n, axis=1)-1).max() < 1e-5
            triangle_count += len(f)//3
            attrs = {"POSITION": push(p, "<f", "VEC3", bounds=True),
                     "NORMAL": push(n, "<f", "VEC3"),
                     "COLOR_0": push(rgb, "<f", "VEC3"),
                     "TEXCOORD_0": push(uv, "<f", "VEC2")}
            primitive = {"attributes": attrs, "material": 0,
                         "indices": push(f, "<H" if len(p) < 65535 else "<I", "SCALAR", 34963)}
            doc["scenes"][0]["nodes"].append(len(doc["nodes"]))
            doc["nodes"].append({"name": group, "mesh": len(doc["meshes"])})
            doc["meshes"].append({"name": group, "primitives": [primitive]})
        doc["buffers"][0]["byteLength"] = len(data)
        header = json.dumps(doc, separators=(",", ":")).encode("utf-8")
        header += b" " * (-len(header) % 4)
        payload = (struct.pack("<III", 0x46546C67, 2, len(header)+len(data)+28)
                   + struct.pack("<II", len(header), 0x4E4F534A) + header
                   + struct.pack("<II", len(data), 0x004E4942) + data)
        out = DEST / (self.name+".glb")
        # Validate the complete stream before replacing an existing asset.
        import io
        scene = trimesh.load_scene(io.BytesIO(payload), file_type="glb", process=False)
        assert len(scene.graph.nodes_geometry) == len(self.groups)
        assert np.isfinite(scene.bounds).all() and min(scene.extents) > .05
        if not out.is_file() or out.read_bytes()!=payload:
            out.write_bytes(payload)
        print(f"{self.name:<9} {self.parts:4} pieces | {triangle_count:6} tri | "
              f"{len(self.groups)} batches | {len(payload)//1024:4} KiB | {scene.bounds.round(1).tolist()}")

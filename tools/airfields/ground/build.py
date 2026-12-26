"""Pack one native-CAD parts library for the Falcon land airfields.

Run from any directory with Python 3.10+, numpy, scipy, Bob and Forma.
Metres, Z up in CAD and Y up in the GLB. The CAD files are the masters.
Each named rigid assembly gets a single draw surface. The Godot shader
reads linear base colour + baked cavity from COLOR, and reads the metal
or optical class and folded roughness from TEXCOORD_0. All attributes are
ordinary glTF 2.0 vertex streams. No external textures or object links.
"""
from __future__ import annotations

import json
import os
import shutil
import struct
import subprocess
import tempfile
from collections import defaultdict
from pathlib import Path

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "game" / "airfields" / "ground" / "apron.glb"
COMPILERS = {
    ".pipe": shutil.which("bob") or Path.home() / ".local/bin/bob.exe",
    ".forma": shutil.which("forma") or Path.home() / "Apps/Forma/forma.exe",
}

# UV.x in [0,1] is physical metalness. Larger values flag special surfaces.
# The short palette and tri-planar wear keep tiled, mirrored assemblies cheap.
CODES = {
    "lamp": 2, "beacon": 3, "race": 4, "threshold": 5,
    "papi": 6, "taxi": 7, "edge": 8, "fabric_red": 9, "fabric_white": 9,
    "backlit": 10, "approach": 11, "bank": 12,
    "runway": 16, "apron": 17, "tunnel": 18, "utility": 19, "patrol": 20,
}
# Large section geometry is kept instead of replacing entire vehicles by boxes.
# Godot also generates index LODs inside both near and far sets.
DISTANT = {
    "Tug": "Tub Beam Stem Stern Deck Engine Foot Visor Crown Beacon Jaw Heads Stop",
    "Tender": "Frame Nose Footwell Rocker RubRail Vision Roof Blinkers Top Pod Locker HiVis Gun Pintle Fender Beam Eyes",
    "Sprayer": "Truck Bed Front Glazing Roof Fluid Service Saddle Arm Extension Basket BasketGlass UpperRoof Beacons",
    "Tank": "Raft Body Band Crown Rim Fitting Manway Lid Downpipe Load",
    "Bund": "Outer Inner HeaderTop HeaderBase Cradles Takeoff Return",
    "Pump": "Platform Foot Drives Turbines In Out Stanchions Canopy Edging",
    "Power": "Shims Skids Shell Lid Doors Vents Service Stack",
    "Flood": "Base Pole Channel Truss Pods Face",
}
DTYPE = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def streams(raw: bytes):
    magic, version, size, jsize, jname = struct.unpack_from("<4sIII4s", raw)
    assert magic == b"glTF" and version == 2 and size == len(raw) and jname == b"JSON"
    graph = json.loads(raw[20:20+jsize])
    bsize, kind = struct.unpack_from("<I4s", raw, 20+jsize)
    start = 28+jsize
    assert kind == b"BIN\0" and bsize == len(raw) - start

    def array(i: int):
        desc = graph["accessors"][i]
        view = graph["bufferViews"][desc["bufferView"]]
        assert "byteStride" not in view and "sparse" not in desc
        offset = start + desc.get("byteOffset", 0) + view.get("byteOffset", 0)
        width = WIDTH[desc["type"]]
        data = np.frombuffer(raw, DTYPE[desc["componentType"]], desc["count"] * width, offset)
        return data.reshape((-1, width))

    return graph, array


def read_parts(path: Path):
    graph, array = streams(path.read_bytes())
    for node in graph["nodes"]:
        assert node.keys() <= {"name", "mesh", "scale", "translation"}, node
        unit, part = node["name"].split("_", 1)
        scale = np.array(node.get("scale", (1., 1., 1.)))
        assert np.all(scale > 0)
        for prim in graph["meshes"][node["mesh"]]["primitives"]:
            attrs = prim["attributes"]
            xyz = array(attrs["POSITION"]) * scale + np.array(node.get("translation", (0., 0., 0.)))
            normals = array(attrs["NORMAL"]) / scale
            normals /= np.maximum(1.e-7, np.linalg.norm(normals, axis=1, keepdims=True))
            key = graph["materials"][prim["material"]]
            mat = key["pbrMetallicRoughness"]
            tint = mat["baseColorFactor"][:3]
            metal = CODES.get(key["name"], mat["metallicFactor"])
            # Fold about 0.5 so tools flipping UV.y leave the same roughness.
            rough = mat["roughnessFactor"] * .46
            packed = np.column_stack((xyz, normals, np.tile([*tint, metal, rough], (len(xyz), 1))))
            faces = array(prim["indices"]).astype(np.int32).reshape((-1, 3))
            yield unit, part, packed, faces


def bake_cavities(xyz, normals, faces):
    """Bake short-range ambient occlusion on the assembly, not on isolated bolts."""
    extent = np.ptp(xyz, axis=0)
    grid = max(.012, extent.max() / 88.)
    coords = (xyz - xyz.min(axis=0)) / grid + 10
    volume = np.zeros((np.ceil(extent/grid).astype(int) + 21).tolist(), dtype=np.float32)
    a, b, c = coords[faces].transpose(1, 0, 2)
    area = np.linalg.norm(np.cross(b-a, c-a), axis=1) * .5
    rng = np.random.default_rng(4368)
    pick = rng.choice(len(faces), min(215000, int(4*area.sum())+1), p=area/area.sum())
    uv = rng.random((len(pick), 2))
    uv[uv.sum(axis=1)>1] = 1 - uv[uv.sum(axis=1)>1]
    sample = a[pick] + uv[:, 0:1]*(b-a)[pick] + uv[:, 1:2]*(c-a)[pick]
    volume[tuple(np.rint(np.vstack((coords, sample))).astype(int).T)] = 1.
    occlusion = np.zeros(len(xyz))
    for blur, offset, weight in [(1., 2., 1.43), (2., 3.9, 1.93)]:
        density = gaussian_filter(volume, blur)
        traced = map_coordinates(density, (coords+normals*offset).T, order=1)
        occlusion += np.maximum(0., traced - .064 / blur) * weight
    return 1. - np.minimum(.57, occlusion)


class Library:
    def __init__(self):
        self.binary = bytearray()
        self.data = {
            "asset": {"version": "2.0", "generator": "Falcon | Bob + Forma apron kit"},
            "scene": 0, "scenes": [{"nodes": []}],
            "nodes": [], "meshes": [], "bufferViews": [], "accessors": [],
            "materials": [{"name": "ApronPalette", "pbrMetallicRoughness":
                          {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": .22, "roughnessFactor": .63}}],
        }
        self.faces = 0

    def write(self, data, layout, value_type, *, position=False, normalized=False):
        count = data.shape[0]
        raw = np.asarray(data, dtype=DTYPE[value_type]).tobytes()
        view = {"buffer": 0, "byteOffset": len(self.binary), "byteLength": len(raw),
                "target": 34963 if layout=="SCALAR" else 34962}
        accessor = {"bufferView": len(self.data["bufferViews"]), "componentType": value_type,
                    "count": count, "type": layout}
        self.binary.extend(raw)
        self.binary.extend(b"\0" * (-len(self.binary) % 4))
        if position:
            accessor["min"] = data.min(axis=0).tolist()
            accessor["max"] = data.max(axis=0).tolist()
        if normalized:
            accessor["normalized"] = True
        self.data["bufferViews"].append(view)
        self.data["accessors"].append(accessor)
        return len(self.data["accessors"])-1

    def assembly(self, name, components):
        placed, faces = [], []
        base = 0
        for _, vertex, triangles in components:
            placed.append(vertex)
            faces.append(triangles+base)
            base += len(vertex)
        assert base > 0, name
        v, mapping = np.unique(np.vstack(placed).astype("<f4").round(6), axis=0, return_inverse=True)
        tri = mapping.reshape(-1)[np.vstack(faces)]
        positions, normals = v[:, :3], v[:, 3:6]
        assert np.isfinite(v).all()
        assert np.allclose(np.linalg.norm(normals, axis=1), 1., atol=.0001), name
        if name in {"Pavement", "RedDeck", "IceDeck", "Grate", "Drift", "DriftB"} or name.endswith("Far"):
            cavity = np.ones(len(v))
        else:
            cavity = bake_cavities(positions, normals, tri)
        # 16-bit colour prevents bands in dark blue glass and vulcanized rubber.
        color = np.rint(np.column_stack((v[:, 6:9], cavity)).clip(0., 1.)*65535)
        attrs = {"POSITION": self.write(positions, "VEC3", 5126, position=True),
                 "NORMAL": self.write(normals, "VEC3", 5126),
                 "COLOR_0": self.write(color, "VEC4", 5123, normalized=True),
                 "TEXCOORD_0": self.write(v[:, 9:], "VEC2", 5126)}
        indices = self.write(tri.ravel(), "SCALAR", 5123 if len(v) < 65535 else 5125)
        prim = {"mode": 4, "attributes": attrs, "indices": indices, "material": 0}
        index = len(self.data["meshes"])
        self.data["meshes"].append({"name": name, "primitives": [prim]})
        self.data["nodes"].append({"name": name, "mesh": index})
        self.data["scenes"][0]["nodes"].append(index)
        self.faces += len(tri)

    def export(self):
        self.data["buffers"] = [{"byteLength": len(self.binary)}]
        graph = json.dumps(self.data, separators=(",", ":"), allow_nan=False).encode()
        graph += b" " * (-len(graph)%4)
        total = 28 + len(graph) + len(self.binary)
        header = struct.pack("<4sIII4s", b"glTF", 2, total, len(graph), b"JSON")
        return header + graph + struct.pack("<I4s", len(self.binary), b"BIN\0") + self.binary


def verify(raw):
    graph, array = streams(raw)
    measured = {}
    for mesh in graph["meshes"]:
        prim, = mesh["primitives"]
        xyz = array(prim["attributes"]["POSITION"])
        face = array(prim["indices"]).reshape((-1, 3))
        assert face.max() < len(xyz)
        a, b, c = xyz[face].transpose(1, 0, 2)
        area_normal = np.cross(b-a, c-a)
        area = np.linalg.norm(area_normal, axis=1)
        assert np.all(area > 0.), (mesh["name"], np.sum(area == 0))
        normals = array(prim["attributes"]["NORMAL"])[face].mean(axis=1)
        assert np.all(np.sum(area_normal * normals, axis=1) > 0.), mesh["name"]
        measured[mesh["name"]] = (xyz.min(axis=0), xyz.max(axis=0))
    np.testing.assert_allclose(measured["Pavement"], [[-28.8,-.39,-5],[28.8,0,5]], atol=.0001)
    np.testing.assert_allclose(measured["Wheel"][0][1], -.626, atol=.0001)
    for part in ("RedDeck", "IceDeck"):
        assert abs(measured[part][1][1]) < .0001
    assert measured["Sock"][1][0] > 5.55
    for part in ("Wheel", *DISTANT):
        assert part+"Far" in measured
    return len(measured)


def run():
    grouped = defaultdict(list)
    quantity = 0
    with tempfile.TemporaryDirectory(prefix="forge-", dir=HERE) as tmp:
        for ext, compiler in COMPILERS.items():
            for source in sorted(HERE.glob("*"+ext)):
                compiled = Path(tmp) / (source.stem+".glb")
                result = subprocess.run([compiler, "eval", "--scene", "--strict", "--out", compiled, source],
                                        cwd=tmp, capture_output=True, encoding="utf-8", errors="replace")
                if result.returncode:
                    raise SystemExit(result.stdout+result.stderr)
                for unit, part, vertices, triangles in read_parts(compiled):
                    grouped[unit].append((part, vertices, triangles))
                    quantity += 1
    # Integrate the engraved type into the enclosure in one draw per sign.
    base = grouped.pop("Sign")
    for code, glyph in zip(("A1", "A2", "K1", "K2"), "ABKL"):
        grouped["Sign"+code] = base+grouped.pop("Mark"+glyph)
    lib = Library()
    for name, parts in sorted(grouped.items()):
        lib.assembly(name, parts)
        if name in DISTANT:
            wanted = set(DISTANT[name].split())
            assert wanted.issubset({item[0] for item in parts}), name
            lib.assembly(name+"Far", [item for item in parts if item[0] in wanted])
    raw = lib.export()
    verify(raw)
    OUT.parent.mkdir(exist_ok=True, parents=True)
    if not OUT.exists() or OUT.read_bytes()!=raw:
        OUT.write_bytes(raw)
    print(f"{quantity} CAD parts | {verify(OUT.read_bytes())} assemblies | {lib.faces:,} triangles | {len(raw):,} bytes")


if __name__ == "__main__":
    run()

"""Bake static parking variants from Falcon's production split-pivot GLBs.

A parked jet needs neither the engine internals nor 100+ animated components.
Preserve UVs, normals and material zones for the same in-game livery shader.
Godot generates the mesh LODs at import. No transformation of the originals.
"""
from collections import defaultdict
from pathlib import Path
import copy

import numpy as np
import trimesh as tm

GAME=Path(__file__).resolve().parents[2]/'game'
OUT=GAME/'airfields'/'ramp'

def bake(model,index):
    src=tm.load(GAME/(model+'.glb'),force='scene',process=False)
    grouped=defaultdict(list)
    for node in sorted(src.graph.nodes_geometry):
        transform,ref=src.graph.get(node)
        mesh=src.geometry[ref].copy().apply_transform(transform)
        tag=mesh.visual.material.name
        if node.startswith(('SM_Turbine','SM_Fan')) or tag=='MAT_Plasma':
            continue
        zone=next((z for z in ['Rudder','Spine','Wing'] if node.startswith('SM_'+z)),'Shell')
        if tag not in {'MAT_Skin','MAT_Titanium','MAT_Flash','MAT_Graphene'}:
            zone='Shell'
        grouped[zone,tag].append(mesh)
    dst=tm.Scene()
    for i,((zone,tag),meshes) in enumerate(grouped.items()):
        mat=copy.deepcopy(meshes[0].visual.material)
        if tag=='MAT_Ion':
            mat.emissiveFactor=np.zeros(3)
        name=f'SM_{zone}_{i}'
        offsets=np.cumsum([0]+[len(m.vertices) for m in meshes])
        uv=np.vstack([m.visual.uv if m.visual.uv is not None else np.zeros((len(m.vertices),2)) for m in meshes])
        geom=tm.Trimesh(np.vstack([m.vertices for m in meshes]),
                        np.vstack([m.faces+o for m,o in zip(meshes,offsets)]),
                        vertex_normals=np.vstack([m.vertex_normals for m in meshes]),
                        visual=tm.visual.TextureVisuals(uv=uv,material=mat),process=False)
        dst.add_geometry(geom,geom_name=name,node_name=name)
    assert np.max(abs(dst.bounds-src.bounds)) < .1
    OUT.mkdir(exist_ok=True,parents=True)
    out=OUT/f'parked_{index}.glb'
    out.write_bytes(tm.exchange.gltf.export_glb(dst,include_normals=True))
    print(model,len(src.geometry),'->',len(dst.geometry),'draw groups',sum(len(m.faces) for m in dst.geometry.values()),'triangles')

if __name__=='__main__':
    for i,name in enumerate(['Nightfalcon','menu/KX27','menu/VX09']):
        bake(name,i)

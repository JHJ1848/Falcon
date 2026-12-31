"""Preserve the smooth, closed Bob canopy as a separate optical object."""
import bpy,os,sys,math
from pathlib import Path
here=Path(__file__).resolve().parent
root=here.parents[1]
out=Path(os.environ.get('FALCON_STUDIO',root/'work/cabin_lab'))/'pilot'
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
vs=[];fs=[]
for line in (out/'canopy.obj').read_text().splitlines():
 if line.startswith('v '):vs.append(tuple(float(s)*.001 for s in line.split()[1:]))
 if line.startswith('f '):fs.append(tuple(int(s.split('/')[0])-1 for s in line.split()[1:]))
me=bpy.data.meshes.new("CanopyOptics");me.from_pydata(vs,[],fs)
assert not me.validate()
me.update()
for p in me.polygons:p.use_smooth=True
ob=bpy.data.objects.new("SM_Transparency",me);bpy.context.collection.objects.link(ob)
bpy.context.view_layer.objects.active=ob;ob.select_set(True)
ma=bpy.data.materials.new("MAT_ClearAcrylic")
ma.use_nodes=True
bs=ma.node_tree.nodes['Principled BSDF']
bs.inputs["Transmission Weight"].default_value=.99
bs.inputs["IOR"].default_value=1.49
bs.inputs["Roughness"].default_value=.016
me.materials.append(ma)
bpy.data.texts.load(str(here/'canopy.pipe'))
bpy.ops.wm.save_as_mainfile(filepath=str(out/'canopy.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(out/'canopy.glb'),export_format='GLB',use_selection=True,export_yup=True,export_materials='NONE',export_animations=False)

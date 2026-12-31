"""A self-contained Blender inspection scene. No game GLB comes from this scene."""
import json
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector

here = Path(__file__).resolve().parent
root = here.parents[1]
lab = Path(os.environ.get("FALCON_STUDIO", root / "work/cabin_lab"))
pilot = lab / "pilot"
shell = lab / "shell"
library = root / "source/masters/BlackSuit"
library.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(pilot/"pilot.blend"), load_ui=False, use_scripts=False)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
sys.path.insert(0,str(here))
from stitch import finish_glove
finish_glove()
surfaces=root/"game/career/cockpit/surfaces"
def finish_map(name):
    tex=bpy.data.images.load(str(surfaces/(name+".jpg")),check_existing=True)
    tex.colorspace_settings.name="Non-Color"
    return tex

def surface_relief(m,kind,strength):
    graph=m.node_tree
    bs=graph.nodes.get("Principled BSDF")
    tex=graph.nodes.new("ShaderNodeTexImage")
    tex.image=finish_map(kind+"_normal")
    tex.location=(-745,-365)
    norm=graph.nodes.new("ShaderNodeNormalMap")
    norm.location=(-420,-365)
    norm.inputs["Strength"].default_value=strength
    graph.links.new(tex.outputs[0],norm.inputs["Color"])
    graph.links.new(norm.outputs[0],bs.inputs["Normal"])
    rough=graph.nodes.new("ShaderNodeTexImage")
    rough.location=(-745,-20)
    rough.image=finish_map(kind+("_rough" if kind!="touch" else "_mask"))
    level=graph.nodes.new("ShaderNodeMath")
    level.location=(-405,10)
    level.operation="MULTIPLY_ADD"
    level.inputs[1].default_value=.22 if kind!="touch" else .11
    level.inputs[2].default_value=bs.inputs["Roughness"].default_value*(1. if kind=="touch" else .8)
    graph.links.new(rough.outputs[0],level.inputs[0])
    graph.links.new(level.outputs[0],bs.inputs["Roughness"])
def textile_finish(mat, strap=False):
    # Avoid the default white fabric sheen lifting black cotton to grey
    # under a large softbox. The actual GGX lobe still responds to light.
    graph=mat.node_tree
    bs=graph.nodes["Principled BSDF"]
    bs.inputs["Specular IOR Level"].default_value=.34 if strap else .255
    bs.inputs["Sheen Tint"].default_value=(.19,.226,.266,1.)
    if mat.name.startswith("GS-FRP-2"):
        return
    bs.inputs["Sheen Weight"].default_value=.052 if strap else .086
    if strap:
        rate=graph.nodes.new("ShaderNodeMath")
        rate.operation="SUBTRACT"
        rate.location=(-180,-94)
        rate.inputs[1].default_value=.16
        origin=bs.inputs["Roughness"].links[0].from_socket
        graph.links.new(origin,rate.inputs[0])
        graph.links.new(rate.outputs[0],bs.inputs["Roughness"])
    # Read each cut's dye from the authored attribute, including thigh
    # pockets, which share a material with the adjacent garment.
    dye=graph.nodes.new("ShaderNodeVertexColor")
    dye.layer_name="Dye"
    dye.location=(-1170,710)
    dye.label="Panel swatch"
    decode=graph.nodes.new("ShaderNodeGamma")
    decode.location=(-965,710)
    decode.inputs[1].default_value=2.18
    graph.links.new(dye.outputs[0],decode.inputs[0])
    tint=graph.nodes.new("ShaderNodeMixRGB")
    tint.location=(-741,710)
    tint.blend_type="MULTIPLY"
    tint.inputs[0].default_value=1.
    tint.inputs[2].default_value=(1.42,1.42,1.42,1.)
    graph.links.new(decode.outputs[0],tint.inputs[1])
    cloth=bs.inputs["Base Color"].links[0].from_node
    graph.links.new(tint.outputs[0],cloth.inputs[1])
    if mat.name!="MAT_Welt":return
    uv=graph.nodes.new("ShaderNodeUVMap")
    uv.uv_map="Weave"
    uv.location=(-1490,1030)
    axis=graph.nodes.new("ShaderNodeSeparateXYZ")
    axis.location=(-1290,1030)
    graph.links.new(uv.outputs[0],axis.inputs[0])
    # Same metric spacing as the runtime thread. No extra geometry.
    prev=axis.outputs[1]
    for i,(op,num,bias) in enumerate([("MULTIPLY",74.*math.tau,0.),("SINE",0.,0.),("MULTIPLY_ADD",.34,.60)]):
        node=graph.nodes.new("ShaderNodeMath")
        node.operation=op
        node.location=(-1080+i*194,1030)
        node.inputs[1].default_value=num
        node.inputs[2].default_value=bias
        graph.links.new(prev,node.inputs[0])
        prev=node.outputs[0]
    graph.links.new(prev,tint.inputs[2])

for mt in list(bpy.data.materials):
    if mt.name.startswith("GS-FRP-2") or mt.name in ["MAT_"+x for x in ("Cloth","Webbing","Welt","Velcro","Tab","Hem")]:
        textile_finish(mt,mt.name in ("MAT_Webbing","MAT_Tab"))
for label in ["Grip","Graphite","Pedestal","Boot","Rim","Steel"]:
    bare=label in ["Steel","Rim"]
    surface_relief(bpy.data.materials["MAT_"+label],"alloy" if bare else "resin",.72 if bare else .9)
bpy.ops.file.pack_all()
bpy.data.texts.load(str(here/"stitch.py"))
(library/"pilot").mkdir(exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(library/"pilot/pilot.blend"),compress=True,copy=True)

# The master carries the hidden high-poly and all original editable Bob work.
with bpy.data.libraries.load(str(shell/"housing.blend"), link=False) as (src, dest):
    dest.collections = list(src.collections)
for col in dest.collections:
    scene.collection.children.link(col)
with bpy.data.libraries.load(str(lab/"lap/lap.blend"),link=False) as (src,dest):
    dest.objects=["PilotLap"]
legs=dest.objects[0]
bpy.data.objects["ARM_FlightCrew"].users_collection[0].objects.link(legs)
# Assign the same woven material family as the sleeves. Preserve seam IDs.
part=legs.data
part.materials.clear()
finishes=[(.03,"Cloth"),(.05,"Hem"),(.07,"Welt"),(.09,"Velcro"),(.11,"Webbing"),(.78,"Graphite"),(.84,"Steel")]
for code,name in finishes:
    part.materials.append(bpy.data.materials["MAT_"+name])
uv1=part.uv_layers["BakedAO_Surface"].data
for face in part.polygons:
    value=uv1[face.loop_start].uv.y
    face.material_index=min(range(len(finishes)),key=lambda i:abs(value-finishes[i][0]))
body = bpy.data.objects["ShellBody"]
mount = bpy.data.objects["OpticalMount"]
optical = bpy.data.collections.new("COL_Optics · optional combiner and canopy")
scene.collection.children.link(optical)
for col in list(mount.users_collection):
    col.objects.unlink(mount)
optical.objects.link(mount)
mount.hide_viewport = mount.hide_render = True
with bpy.data.libraries.load(str(pilot/"canopy.blend"), link=False) as (src, dest):
    dest.objects = ["SM_Transparency"]
cap = dest.objects[0]
optical.objects.link(cap)
cap.hide_viewport = cap.hide_render = True
cap["inspection"] = "Closed optical envelope. Enable in isolation. Runtime scatter and Fresnel reflections are in Godot."
# Unpack the game palette as real named BSDFs only in the editable master.
palette = json.loads((shell/"palette.json").read_text())
names = list(palette)
mesh = body.data
mesh.materials.clear()
for k, (r,g,b,kind) in palette.items():
    m = bpy.data.materials.new("Shell · " + k)
    m.use_nodes = True
    node = m.node_tree.nodes["Principled BSDF"]
    m.diffuse_color = node.inputs["Base Color"].default_value = (r**2.05,g**2.05,b**2.05,1.)
    metal = max(0.,min(1.,(kind-.49)/.29)) if kind < .9 and k != "Glass" else 0.
    node.inputs["Metallic"].default_value = metal*.91
    node.inputs["Roughness"].default_value = .14 if k=="Glass" else .64-metal*.29
    if k not in ("Glass", "Lens", "Green", "Amber"):
        surface_relief(m,"alloy" if metal>.65 else "resin",.84 if metal>.65 else .61)
    mesh.materials.append(m)
swatch = {tuple(round(x,3) for x in col):i for i,col in enumerate(palette.values())}
attributes = mesh.color_attributes["Finish"].data
for face in mesh.polygons:
    face.material_index = swatch[tuple(round(x,3) for x in attributes[face.vertices[0]].color)]
# Match active area and eye position to structure.gd. A live frame is packed
# into the master as a modelling reference; the runtime always uses a viewport.
depth = .508*477.736/520.
top = -.508*193/520.
rect = bpy.data.meshes.new("PCD | clear aperture")
rect.from_pydata([(-.254,depth,top),(-.254,depth,top-.2032),(.254,depth,top-.2032),(.254,depth,top)],[],[(0,1,2,3)])
uv = rect.uv_layers.new(name="ActiveArea")
for i,xy in enumerate([(0,1),(0,0),(1,0),(1,1)]):
    uv.data[i].uv = xy
panel = bpy.data.objects.new("PCD · inspection still",rect)
optical.objects.link(panel)
screen = bpy.data.materials.new("PCD · Godot capture")
screen.use_nodes = True
screen.diffuse_color = (.009,.022,.025,1.)
bsdf = screen.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (.004,.008,.012,1.)
bsdf.inputs["Roughness"].default_value = .18
bsdf.inputs["Emission Strength"].default_value = 1.25
surface_relief(screen,"touch",.035)
capture=root/"work/suit/review/atlas.png"
if not capture.is_file():capture=pilot/"pcd.png"
if capture.exists():
    image = screen.node_tree.nodes.new("ShaderNodeTexImage")
    image.location = (-440,160)
    image.image = bpy.data.images.load(str(capture))
    screen.node_tree.links.new(image.outputs[0],bsdf.inputs["Emission Color"])
rect.materials.append(screen)

def lamp(name, kind, point, target, energy, tint, size):
    data = bpy.data.lights.new(name,kind)
    data.color = tint
    data.energy = energy
    if kind=="AREA":
        data.shape = "DISK"
        data.size = size
    else:
        data.angle = math.radians(size)
    ob = bpy.data.objects.new(name,data)
    scene.collection.objects.link(ob)
    ob.location = point
    ob.rotation_euler = (Vector(target)-Vector(point)).to_track_quat("-Z","Y").to_euler()
lamp("Sky softbox","AREA",(-.24,.08,.58),(.15,.34,-.3),7.4,(.78,.9,1.),.82)
lamp("Sun · right shoulder","SUN",(.75,-.21,.65),(0,.4,-.24),2.7,(1.,.86,.69),2.5)
lamp("PCD spill","AREA",(0,.39,-.27),(0.,.11,-.3),.23,(.45,.71,.84),.34)
world = bpy.data.worlds.new("Overcast studio")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (.51,.63,.76,1.)
world.node_tree.nodes["Background"].inputs[1].default_value = .36
scene.world = world
scene.camera.rotation_euler = (math.radians(57.),0.,0.)
scene.camera.data.lens = 12./math.tan(math.radians(37.))
# Second inspection camera stays at the design eye. It never enters the GLB.
study=scene.camera.copy()
study.data=scene.camera.data.copy()
study.name="Side stick | detail"
study.data.lens=12./math.tan(math.radians(17.))
study.rotation_euler=Vector((.307,.252,-.258)).to_track_quat("-Z","Y").to_euler()
scene.camera.users_collection[0].objects.link(study)
scene.view_settings.view_transform="AgX"
scene.view_settings.look="AgX - Medium High Contrast"
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 12
scene.cycles.max_bounces = 3
scene.cycles.use_denoising = True
scene.render.resolution_percentage = 100
scene.render.threads_mode = "FIXED"
scene.render.threads = 2
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = "//station.png"
scene["reference"] = "Training equipment and publicly photographed components. See SOURCES.md."
scene["artwork"] = "Select the armature in COL_Geo. Fittings and arms use a common eye origin. Hidden objects are the manufacture and inspection layers."
for area in bpy.context.screen.areas:
    if area.type=="VIEW_3D":
        view = area.spaces.active
        view.region_3d.view_perspective="CAMERA"
        view.overlay.show_overlays=False
        view.shading.color_type="MATERIAL"
        view.shading.show_cavity=True
        view.shading.cavity_type="WORLD"
        view.clip_start=.005
for fn in [*sorted(shell.glob("*.pipe")),here/"canopy.pipe",lab/"lap/lap.pipe",here/"lap/build.py",here/"lap/finish.py",here/"shell/REFERENCES.md",here/"finishes.json",here/"SOURCES.md",here/"surfaces.json",here/"shell/build.py",here/"shell/finish.py",here/"shell/verify.py",here/"assemble.py"]:
    if fn.is_file():
        bpy.data.texts.load(str(fn))
for text in bpy.data.texts:
    text.filepath=""
bpy.ops.file.pack_all()
assert all(i.packed_file for i in bpy.data.images if i.source=="FILE")
assert len(next(o for o in scene.objects if o.type=="ARMATURE").data.bones)==39
target = library/"Nightfalcon.blend"
bpy.ops.wm.save_as_mainfile(filepath=str(target),compress=True)
bpy.ops.wm.open_mainfile(filepath=str(target),load_ui=False,use_scripts=False)
assert len([t for t in bpy.data.texts if t.name.endswith(".pipe")])==11
assert all(i.packed_file for i in bpy.data.images if i.source=="FILE")
report = dict(blender=bpy.app.version_string,source=target.name,
    bones=[b.name for b in next(o for o in bpy.context.scene.objects if o.type=="ARMATURE").data.bones],
    bob_files=sorted(t.name for t in bpy.data.texts if t.name.endswith(".pipe")),
    packed=sorted(i.name for i in bpy.data.images if i.source=="FILE" and i.packed_file),
    objects=len(bpy.context.scene.objects),
    active_width_mm=round(bpy.data.objects["PCD · inspection still"].dimensions.x*1000,2))
assert report["active_width_mm"]==508 and len(report["bones"])==39 and len(report["packed"])>=15
(library/"assembly.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
print("ASSEMBLY READY",target,len(bpy.context.scene.objects),len(bpy.data.images),flush=True)
if os.environ.get("FALCON_PROOF")=="1":
    scene=bpy.context.scene
    scene.render.resolution_percentage=75
    scene.render.filepath=str(library/"station.png")
    bpy.ops.render.render(write_still=True)
    scene.camera=bpy.data.objects["Side stick | detail"]
    scene.render.filepath=str(library/"glove.png")
    bpy.ops.render.render(write_still=True)

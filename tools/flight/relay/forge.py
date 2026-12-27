"""Original relay miniatures. Blender 5.3 --background --factory-startup -t 6
--python tools/flight/relay/forge.py -- path/to/parts.png [path/to/source.blend]
A single orthographic sheet. Each collection is an editable assembly, in
the same order as the explicit art indexes in career/relay/catalog.gd.
"""
import math
import os
import sys
from math import pi, sin, cos, tau
from pathlib import Path
from functools import lru_cache
import bpy
import bmesh
from mathutils import Vector, Euler

args = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 14
scene.cycles.max_bounces = 4
scene.cycles.use_adaptive_sampling = True
scene.cycles.adaptive_threshold = .05
scene.cycles.use_denoising = True
scene.cycles.use_light_tree = True
scene.render.resolution_x = 544 * 6
scene.render.resolution_y = 336 * 6
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGBA'
scene.render.filepath = os.path.abspath(args[0])
scene.render.use_persistent_data = False
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'
scene.view_settings.exposure = .32
scene.world = bpy.data.worlds.new("Cold test bay")
scene.world.use_nodes = True
world = scene.world.node_tree
bg = world.nodes.get('Background')
tex = world.nodes.new('ShaderNodeTexCoord')
sep = world.nodes.new('ShaderNodeSeparateXYZ')
world.links.new(tex.outputs['Normal'], sep.inputs[0])
ramp = world.nodes.new('ShaderNodeValToRGB')
ramp.color_ramp.elements[0].color = (.14,.2,.31,1)
ramp.color_ramp.elements[1].color = (1.1,1.2,1.35,1)
ramp.color_ramp.elements.new(.63).color = (.02,.035,.054,1)
world.links.new(sep.outputs['Y'],ramp.inputs[0])
world.links.new(ramp.outputs[0],bg.inputs['Color'])
bg.inputs['Strength'].default_value=.56

def material(title, rgb, metal=.77, rough=.32, glow=0):
    m=bpy.data.materials.new(title)
    m.diffuse_color=(*rgb,1)
    m.use_nodes=True
    tree=m.node_tree
    p=tree.nodes.get("Principled BSDF")
    p.inputs['Metallic'].default_value=metal
    p.inputs['Base Color'].default_value=(*rgb,1)
    p.inputs['Roughness'].default_value=rough
    if glow:
        p.inputs['Emission Color'].default_value=(*rgb,1)
        p.inputs['Emission Strength'].default_value=glow
    elif metal>.4:
        noise=tree.nodes.new('ShaderNodeTexNoise')
        noise.inputs['Scale'].default_value=67
        noise.inputs['Detail'].default_value=2
        remap=tree.nodes.new("ShaderNodeMapRange")
        remap.inputs['To Min'].default_value=rough-.1
        remap.inputs['To Max'].default_value=rough+.16
        tree.links.new(noise.outputs['Fac'],remap.inputs['Value'])
        tree.links.new(remap.outputs[0],p.inputs['Roughness'])
        bump=tree.nodes.new('ShaderNodeBump')
        bump.inputs['Strength'].default_value=.14
        bump.inputs['Distance'].default_value=.005
        tree.links.new(noise.outputs['Fac'],bump.inputs['Height'])
        tree.links.new(bump.outputs[0],p.inputs['Normal'])
    return m

steel=material("Blasted titanium",(.42,.49,.58))
silver=material("Milled edge",(.76,.8,.82),.92,.22)
blue=material("Blued steel",(.073,.115,.15),.8,.27)
coal=material("Phosphate",(.026,.035,.051),.61,.4)
black=material("Graphite",(.006,.011,.019),.23,.54)
rubber=material("Seal",(.015,.02,.028),.05,.65)
white=material("Ceramic",(.75,.81,.82),.27,.33)
red=material("Safety",(.74,.059,.011),.42,.3)
brass=material("Anodized bronze",(.62,.277,.072),.8,.23)
copper=material("Armature",(.62,.139,.055),.81,.24)
gold=material("Gold contacts",(.95,.57,.145),.85,.21)
teal=material("G10 laminate",(.025,.175,.176),.53,.34)
glass=material("Coated optic",(.03,.13,.32),.68,.09)
light=material("Ice emitter",(.08,.68,1.),.2,.21,4.0)
amber=material("Afterburn", (1.,.22,.024),.2,.22,5.0)
mint=material("Recovery",(.07,1.,.52),.18,.24,3.1)
uv=material("Ionization",(.44,.12,1.),.3,.21,4.4)
hot=material("Ceramic core",(1.,.84,.45),.39,.28,4.7)

# Machine the shared stock once. Repeated bolts and collars share meshes.
@lru_cache(None)
def stock(key, mat, bevel):
    mesh=bpy.data.meshes.new(str(key[0])+" / "+mat.name)
    if key[0]=="ring":
        _,r,h,ri,n,start,end=key
        closed=abs(end-start-tau)<.00001
        pts=[]
        faces=[]
        def wall(i,j):
            for a,b in [(0,1),(1,2),(2,3),(3,0)]:
                faces.append((4*i+a,4*j+a,4*j+b,4*i+b))
        for i in range(n+int(not closed)):
            a=start+(end-start)*i/n
            for rad,z in [(r,-h/2),(r,h/2),(ri,h/2),(ri,-h/2)]:
                pts.append((cos(a)*rad,sin(a)*rad,z))
            if i:wall(i-1,i)
        if closed:wall(n-1,0)
        else:faces += [(0,1,2,3),(4*n,4*n+3,4*n+2,4*n+1)]
    else:
        _,outline,h=key
        n=len(outline)
        pts=[(x,y,z) for z in (-h/2,h/2) for x,y in outline]
        faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]
        faces+=[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    mesh.from_pydata(pts,[],faces)
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel>0.0002:
        edges=[e for e in bm.edges if e.calc_face_angle(0)>.39]
        bmesh.ops.bevel(bm,geom=edges,offset=bevel,segments=2,affect='EDGES',clamp_overlap=True)
    for f in bm.faces:
        f.smooth=True
    for e in bm.edges:
        if e.calc_face_angle(0)>.6:e.smooth=False
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    mesh.update()
    return mesh

def item(mesh,loc,rot=(0,0,0),name="Part"):
    obj=bpy.data.objects.new(name,mesh)
    col.objects.link(obj)
    obj.location=loc
    obj.rotation_euler=rot
    obj.parent=root
    return obj

def ring(r,h,z,mat=steel,ri=.003,n=56,x=0,y=0,rot=(0,0,0),angles=(0,tau),b=.012):
    inner=min(ri,r*.98)
    return item(stock(("ring",r,h,inner,n,*angles),mat,min(b,.24*h,.21*(r-inner))),
                (x,y,z),rot,'Collar' if ri>.04 else 'Boss')

def plate(points,h,z,mat,loc=(0,0),rot=(0,0,0),b=.017):
    return item(stock(("plate",tuple(points),h),mat,min(b,h*.23)),(*loc,z),rot,"Plate")

def box(x,y,z,a,b,c,m=steel,cut=.0,rot=(0,0,0),bev=.016):
    w=a/2
    h=b/2
    f=min(cut,w*.8,h*.8)
    poly=((-w,-h),(w,-h),(w,h),(-w,h)) if f==0 else (
        (-w+f,-h),(w-f,-h),(w,-h+f),(w,h-f),(w-f,h),(-w+f,h),(-w,h-f),(-w,-h+f))
    return plate(poly,c,z,m,(x,y),rot,bev)

def radial(r,n,z,dx,dy,dz,m,phase=0,slope=0,twist=0,x=0,y=0,cut=0):
    for i in range(n):
        a=tau*i/n+phase
        box(x+r*cos(a),y+r*sin(a),z,dx,dy,dz,m,cut,(slope,0,a+twist))

def bolts(r,n,z,s=.05,x=0,y=0):
    for i in range(n):
        a=tau*(i+.5)/n
        at=(x+r*cos(a),y+r*sin(a))
        ring(s,.035,z,silver,.002,6,*at,b=.005)
        ring(s*.48,.007,z+.021,black,.001,6,*at,b=0)

def cable(points,thick,m):
    cr=bpy.data.curves.new("Braided lead","CURVE")
    cr.dimensions='3D'
    cr.resolution_u=7
    cr.bevel_depth=thick
    cr.bevel_resolution=2
    spl=cr.splines.new("BEZIER")
    spl.bezier_points.add(len(points)-1)
    for p,v in zip(spl.bezier_points,points):
        p.co=v
        p.handle_left_type=p.handle_right_type='AUTO'
    cr.materials.append(m)
    return item(cr,(0,0,0),name="Conduit")

def dial(x,y,z,r,lamp=light):
    for rad,h,d,m,ri in [(1,.19,.0,coal,.1),(.97,.07,.106,silver,.84),(.84,.04,.106,black,.05),
                          (.78,.035,.132,lamp,.705),(.61,.05,.135,glass,.01),(.39,.05,.16,blue,.01),
                          (.23,.04,.188,lamp,.01)]:
        ring(r*rad,h,z+d,m,r*ri,44,x,y)
    radial(.885*r,12,z+.148,.091*r,.046*r,.03,coal,x=x,y=y)

def flange(r,z,lamp,bracket=True):
    ring(r,.145,z,blue,r*.68)
    ring(r*.98,.045,z+.075,silver,r*.90)
    ring(r*.90,.038,z+.072,coal,r*.77)
    ring(r*.77,.036,z+.09,lamp,r*.727)
    bolts(r*.847,12,z+.103,r*.037)
    if bracket:
        radial(r*1.01,6,z,.14,.21,.23,brass,cut=.041)

def jet(k,lamp):
    # Afterburner feathers, a gimballed nozzle, a bypass turbine, ramjet and eclipse.
    for i in range(9):
        m=[coal,steel,copper,blue,blue,steel,coal,brass,steel][i]
        ring(.83+i*.019,.155,-.76+i*.151,m,.71)
    radial(.935,24,-.21,.056,.082,.88,steel,twist=.08)
    radial(.92,8,-.12,.114,.136,1.06,blue)
    flange(1.09,.46,lamp)
    ring(.80,.66,.2,black,.63)
    radial(.49,22,.19,.6,.118,.07,brass if k==4 else steel,twist=.43,slope=-.5)
    ring(.24,.26,.25,coal)
    ring(.19,.18,.4,silver,0.003,24)
    ring(.118,.048,.5,lamp)
    ring(.657,.018,.33,lamp,.596)
    if k==0:
        radial(.831,20,.79,.095,.223,.57,blue,cut=.03)
        radial(.886,20,.834,.023,.148,.40,silver)
        radial(.83,20,1.053,.103,.112,.042,copper)
    if k==1:
        for s in [-1,1]:
            ring(.39,.47,.14,steel,.07,36,s*1.16,0,(0,pi/2,0))
            ring(.31,.49,.14,coal,.16,36,s*1.23,0,(0,pi/2,0))
            ring(.18,.52,.14,brass,.12,36,s*1.24,0,(0,pi/2,0))
            cable([(s*.74,-.53,.22),(s*1.25,-.51,-.19),(s*.89,-.3,-.85)],.049,red)
        ring(1.39,.12,.09,steel,1.27,64,rot=(.33,0,0))
        radial(.84,14,.65,.12,.315,.28,steel,twist=.07)
    if k==2:
        ring(1.26,.2,-.8,blue,.78)
        ring(1.25,.07,-.71,brass,1.18)
        for i in range(5):
            ring(.86,.058,.67+i*.142,light if i==2 else steel,.706)
        radial(.84,8,.96,.12,.12,.80,coal)
        for s in (-1,1):
            cable([(s*.79,-.31,.87),(s*1.165,-.53,.34),(s*1.16,-.43,-1.15)],.066,copper)
    if k>=3:
        for i in range(3):
            ring(1.13-.065*i,.09,.6+i*.17,brass if k==3 else copper,.715)
            ring(.886,.05,.66+i*.17,lamp,.706)
        radial(1.12,12,.37,.103,.208,1.45,blue,cut=.04)
        radial(1.18,12,.63,.032,.113,.64,gold)
        radial(1.12,12,1.05,.123,.145,.09,hot)
        ring(.61,.64,.56,lamp,.5)
        ring(.42,.53,.53,brass,.2)
        if k==4:
            for s in [-1,1]:
                ring(1.51,.065,.54,red,1.39,64,rot=(0,s*.43,0))
                ring(1.37,.04,.56,amber,1.33,64,rot=(0,s*.43,0))

def canister(k,lamp):
    # Auxiliary tanks, cryogenics and capacitor banks.
    count=[1,2,3,2,1][k]
    rad=.66 if count==1 else (.46 if count==2 else .34)
    length=2.28 if k in [0,4] else 1.8
    for i in range(count):
        x=(i-(count-1)*.5)*rad*2.39
        ring(rad*.95,length,0,[steel,teal,blue,white,blue][k],.01,42,x)
        for j in (-1,1):
            t=length*.5*j
            ring(rad*1.05,.18,t,coal,.07,42,x)
            ring(rad*.93,.11,t+j*.12,steel,.05,42,x)
            ring(rad*.65,.17,t+j*.21,brass,.08,42,x)
            ring(rad*.38,.08,t+j*.303,lamp,.05,42,x)
            ring(rad,.066,.71*t,brass if k!=3 else red,.06,42,x)
            ring(rad,.031,.6*t,lamp,.06,42,x)
        radial(rad*.98,10,0,.046,.053,length*.62,silver,x=x)
        box(x,-rad,0,.31,.08,length*.55,coal,.024)
        for j in range(6):
            box(x,-rad-.05,(j-2.5)*.135,.196,.036,.056,lamp if j<5 else blue)
    for j in [-1,1]:
        box(0,.26,j*.47,2.4*rad*count,.33,.27,blue,.077)
    if k in [0,4]:
        for s in [-1,1]:
            cable([(0,0,1.41),(s*.81,.0,1.32),(s*.9,.0,.41),(s*.85,.0,-.85),(0,0,-1.31)],
                  .078,copper if k==0 else silver)
    if k==4:
        radial(.85,10,0,.287,.22,1.13,white,cut=.045)
    if k==1 or k==3:
        cable([(-.53,0,1.16),(-.53,.03,1.5),(.53,.03,1.5),(.53,0,1.16)],.079,coal)
        dial(0,-.48,0,.4,lamp)

def radiator(k,lamp):
    plate([(-1.35,-.6),(-1.2,-.85),(.98,-.85),(1.39,-.5),(1.39,.52),(.97,.86),(-1.1,.86),(-1.35,.51)],.32,0,blue)
    box(.0,0,.2,2.6,1.55,.12,steel,.166)
    box(0,.0,.29,2.45,1.412,.086,black,.131)
    for i in range(16):
        x=(i-7.5)*.141
        box(x,0,.43,.071,1.25,.34,silver if k==1 else copper,.02)
    if k==0:
        for x in [-.6,.6]:
            box(x,0,.6,1.08,1.15,.125,coal,.21)
            radial(.28,9,.79,.403,.1,.05,steel,slope=.37,twist=.39,x=x)
            ring(.481,.13,.74,steel,.448,48,x)
            dial(x,0,.86,.172,lamp)
    if k==1:
        for y in [-.53,.53]:
            box(0,y,.623,2.37,.155,.13,coal,.047)
            box(0,y,.7,1.63,.056,.033,lamp)
        for s in [-1,1]:
            cable([(s*.3,.81,.3),(s*1.44,.82,.45),(s*1.53,0,.54),(s*1.22,-.71,.44)],.064,copper)
    if k==2:
        radial(.63,16,.68,.18,.186,.1,brass)
        dial(0,0,.71,.56,lamp)
        for s in [-1,1]:
            box(s*.93,0,.63,.32,1.12,.21,white,.1)
            box(s*.93,0,.75,.12,.76,.032,red)

def wing(k,lamp):
    for s in (-1,1):
        span=[1.75,1.68,1.44,1.96][k]
        tip=[-.52,-.12,.75,-.88][k]
        pts=[(.11,-.55),(span,tip-.27),(span,tip+.12),(.72,1.05),(.1,1.28)]
        def flap(scale,z,m,side=s):
            plate([(side*x*scale,y*scale) for x,y in pts],.13,z,m)
        flap(1,0,coal)
        flap(.971,.131,[white,steel,blue,brass][k])
        flap(.78,.229,blue)
        a=math.atan2(tip-.28+.55,span-.11)
        box(s*(span+.11)*.5,(tip-.82)*.5,.202,span-.05,.069,.046,lamp,.019,(0,0,s*a))
        for j in range(4):
            box(s*(.45+.151*j),.54-j*.107,.316,.089,.402-.04*j,.052,silver,0,(0,0,-s*.28))
        if k==0:
            box(s*1.65,-.32,.23,.07,.68,.51,red,.028,(0,s*.33,0))
        elif k in [1,3]:
            for j in range(3):
                box(s*(1.07+.18*j),-.12-j*.107,.239,.126,.697,.169,coal,.055,(0,0,-s*.2))
        else:
            dial(s*.89,.4,.31,.46,lamp)
    box(0,.13,.286,.55,2.59,.45,steel,.22)
    box(0,.22,.541,.248,1.441,.1,black,.109)
    box(0,.21,.6,.064,.89,.053,lamp)
    if k==3:
        dial(0,0,.64,.48,hot)
        ring(1.19,.07,.03,amber,1.138)

def circuit(k,lamp):
    base=teal if k in [0,2,5] else blue
    box(0,0,0,2.8,1.93,.32,coal,.23)
    box(0,0,.18,2.688,1.825,.166,silver,.185)
    box(0,0,.28,2.55,1.69,.128,base,.141)
    for s in (-1,1):
        for t in (-1,1):
            ring(.082,.064,.35,steel,.03,6,1.163*s,.713*t)
        for i in range(14):
            x=(i-6.5)*.151
            box(x,.882*s,.34,.071,.29,.067,gold)
            box(x,.573*s,.36,.021,.308,.027,brass)
        for j in range(6):
            box(s*1.1,(j-2.5)*.181,.413,.243,.103,.13,black)
            box(s*1.1,(j-2.5)*.181,.48,.13,.066,.018,lamp if j<3 else steel)
    if k in [0,1,4,5]:
        for x in [-.45,.45] if k in [1,5] else [0]:
            dim=.803 if k in [1,5] else 1.14
            box(x,0,.43,dim,dim,.23,coal,.12)
            box(x,0,.558,dim*.824,dim*.824,.082,brass if k==4 else silver,.1)
            box(x,0,.608,dim*.658,dim*.658,.07,blue,.05)
            if k==1:dial(x,0,.68,.23,lamp)
            elif k==5:box(x,0,.677,.288,.288,.069,lamp,.02,(0,0,pi/4))
            else:
                for j in range(5):
                    box(x-.22+.11*j,0,.657,.059,.44-.08*abs(j-2),.05,lamp)
        if k==4:
            for i in range(3):
                for s in [-1,1]:
                    ring(.144,.096,.431,gold,.05,20,s*.78,(i-1)*.36)
    if k==2:
        dial(0,0,.415,.687,lamp)
        for i in range(4):
            a=i*pi/2
            ring(.96,.084,.52,white,.829,14,angles=(a+.36,a+1.21))
    if k==3:
        for i in range(3):
            x=(i-1)*.577
            box(x,0,.49,.484,1.23,.317,coal,.087)
            for j in range(7):
                box(x,.136*(j-3),.671,.34,.084,.064,steel if j>=5-i else lamp)
    if k==6:
        box(0,0,.52,1.68,1.135,.37,brass,.093)
        box(0,0,.738,1.362,.77,.134,blue,.11)
        for i in range(5):
            box((i-2)*.232,0,.854,.111,.53,.13,gold)
        for i in [-1,1]:
            box(0,i*.5,.78,.95,.036,.032,lamp)

def timepiece(k,lamp):
    ring(.925,.57,0,blue,.378)
    ring(.987,.151,-.237,steel,.38)
    flange(1.073,.33,lamp,k!=1)
    for j in range(3):
        ring(.69-.089*j,.145,.39+.075*j,[steel,coal,brass][j],.6-.089*j)
    radial(.51,30,.61,.146,.026,.054,silver)
    dial(0,0,.545,.405,lamp)
    if k==0:
        box(.057,.25,.789,.078,.564,.058,white,.032,(0,0,-.29))
        box(-.19,-.01,.802,.513,.09,.065,red,.038)
    if k==1 or k==3:
        for j in range(3):
            a=j*tau/3
            ring(1.328,.103,.273,brass,1.16,26,angles=(a,a+1.823))
            ring(1.37,.051,.327,lamp,1.315,25,angles=(a+.18,a+1.75))
        radial(1.24,3,.33,.31,.197,.23,white,.04,cut=.05)
    if k>=2:
        for s in (-1,1):
            ring(1.44,.075,.434,gold if k==3 else silver,1.357,64,rot=(s*.92,.27,0))
            ring(1.33,.045,.43,lamp,1.305,64,rot=(s*.92,.27,0))
        radial(.47,6,.626,.235,.076,.082,gold)

def armor(k,lamp):
    sides=6 if k in [0,2] else 8
    for i,m in enumerate([black,steel,blue,white if k==1 else steel,coal]):
        ring(1.23-.065*i,.143,i*.134,m,.016,sides)
    for j in range(sides):
        a=tau*j/sides+pi/sides
        r=.887
        box(r*cos(a),r*sin(a),.646,.274,.52,.24,brass if j%2 else steel,.069,(0,0,a))
        box(r*cos(a),r*sin(a),.777,.081,.226,.033,lamp,.021,(0,0,a))
    dial(0,0,.694,.619,lamp)
    if k==1:
        for a in (0,pi/2):
            box(0,0,1,.768,.212,.136,white,.04,(0,0,a))
            box(0,0,1.078,.675,.143,.051,red,.023,(0,0,a))
    if k==2 or k==3:
        for s in (-1,1):
            for j in range(3):
                plate([(s*.63,-.453+j*.328),(s*(1.17+.21*j),.018+j*.398),(s*(1.22+.23*j),.477+j*.42),(s*.639,.058+j*.33)],
                      .201,.4-.066*j,brass if k==2 else white)
    if k==3:
        ring(1.464,.101,.376,lamp,1.404,8)
        radial(1.175,4,.33,.527,.331,.637,blue,cut=.057)
        bolts(1.18,4,.71,.105)

def coil(k,lamp):
    # Inductive recovery, flux coupler, energy shield and vortex loop.
    flange(1.03,.0,lamp,False)
    ring(.763,.242,0,black,.41)
    for j in range(4 if k==0 else 6):
        a=j*tau/(4 if k==0 else 6)
        for s in range(6):
            ang=a+s*.116
            box(.785*cos(ang),.785*sin(ang),.21,.483,.079,.361,copper if k!=3 else gold,.026,(0,0,ang))
    dial(0,0,.295,.387,lamp)
    if k==1:
        for sign in [-1,1]:
            box(0,sign*.942,.46,1.832,.302,.23,blue,.075)
            box(0,sign*.942,.59,1.682,.083,.075,lamp)
    if k==2:
        ring(1.262,.33,.21,steel,1.143,6)
        ring(1.228,.076,.41,lamp,1.176,6)
    if k==3:
        for j in [-1,1]:
            ring(1.51,.123,.224,brass,1.389,52,x=j*.459,rot=(.1,j*.53,0))
            ring(1.366,.083,.224,lamp,1.296,52,x=j*.459,rot=(.1,j*.53,0))

def radar(k,lamp):
    box(0,0,-.34,1.84,1.58,.34,steel,.221)
    ring(.746,.35,-.121,blue,.06)
    ring(.782,.078,.061,brass,.05)
    radial(.51,10,.142,.472,.09,.18,steel)
    ring(.45,.48,.28,coal)
    if k==0:
        ring(.862,.37,.606,blue,.622)
        flange(.9,.815,lamp)
        ring(.633,.053,.796,glass)
        ring(.488,.055,.83,lamp,.45)
        ring(.144,.07,.833,light)
        for s in (-1,1):
            box(s*.913,0,.57,.294,.62,.784,white,.13)
            for j in range(3):
                box(s*.907,(j-1)*.131,.974,.204,.057,.035,coal)
    else:
        for i in range(4):
            ring(.483+i*.17,.126,.47+i*.096,white,.2+i*.165)
        ring(1.098,.08,.83,brass,.979)
        ring(.061,1.3,.987,steel)
        ring(.16,.196,1.604,lamp)
        radial(.57,4,.923,1.07,.056,.061,steel)
        for i in range(3):
            ring(1.032-i*.196,.044,.939-i*.083,lamp,.971-i*.196,23,angles=(-.47,1.21))

def crate(k,lamp):
    box(0,0,-.1,2.9,1.79,.677,coal,.174)
    box(0,0,.273,2.92,1.821,.15,brass,.17)
    box(0,0,.453,2.875,1.812,.268,blue,.159)
    for x in [-1.058,1.058]:
        box(x,0,.143,.345,1.969,1.28,steel,.063)
        box(x,0,.8,.13,1.651,.042,black,.052)
        box(x,-1.012,.33,.251,.15,.379,brass,.038)
    for i in (-1,1):
        box(0,i*.643,.632,1.472,.153,.12,coal,.04)
        box(0,i*.643,.696,1.341,.033,.026,lamp)
    for i in range(4):
        box((i-1.5)*.39,0,.619,.217,.766,.05,brass,.01,(0,0,-.404))

parts=[
    ('Thrust',jet,0,amber,62,51),('Vector',jet,1,light,47,-32),('Tank',canister,0,mint,66,-43),
    ('Redline',radiator,0,amber,43,-17),('Foil',wing,0,light,43,19),('Regen brake',coil,0,mint,49,37),
    ('Accumulator',canister,2,light,51,54),('Cruise',canister,1,mint,43,-39),('Magnet',coil,1,light,54,-33),
    ('Ground effect',wing,1,light,48,-21),('Skim',wing,2,mint,29,21),('Gate pulse',jet,2,light,60,53),
    ('Shield',armor,0,light,36,34),('Repair',armor,1,mint,37,-23),('Phoenix',armor,2,amber,24,17),
    ('Tracker',radar,0,light,54,49),('Time',timepiece,0,uv,31,-43),('Reverse',timepiece,1,uv,47,33),
    ('Cooldown',circuit,0,mint,38,21),('Twin',circuit,1,amber,41,-21),('Discharge',circuit,3,uv,37,-19),
    ('Wind',radar,1,light,63,-37),('Thermal',radiator,1,light,33,25),('Ultralight',radiator,2,amber,41,-25),
    ('Credit',circuit,6,amber,38,19),('Depot',crate,0,amber,37,-17),('Duplicate',circuit,5,uv,41,25),
    ('Hydrogen',canister,4,light,66,48),('Force field',coil,2,mint,47,11),('Contract',circuit,2,amber,29,16),
    ('Ramjet',jet,3,hot,61,-53),('Closed loop',coil,3,mint,37,21),('Razor',wing,3,amber,19,-20),
    ('Chronos',timepiece,3,uv,41,27),('Watch',armor,3,light,36,-16),('Eclipse',jet,4,hot,53,48),
]
span_x=7.4
span_y=span_x*336/544
for index,(label,maker,variant,lamp,tilt,spin) in enumerate(parts):
    title=f"{index:02d} {label}"
    col=bpy.data.collections.new(title)
    scene.collection.children.link(col)
    root=bpy.data.objects.new(title,None)
    col.objects.link(root)
    maker(variant,lamp)
    root.rotation_euler=Euler((math.radians(tilt),math.radians(9),math.radians(spin)),'XYZ')
    bpy.context.view_layer.update()
    all_points=[obj.matrix_world @ Vector(v) for obj in col.objects if obj.type!='EMPTY' for v in obj.bound_box]
    minimum=Vector(min(p[i] for p in all_points) for i in range(3))
    maximum=Vector(max(p[i] for p in all_points) for i in range(3))
    extent=maximum-minimum
    ratio=min(span_x*.935/extent.x,span_y*.94/extent.y)
    root.scale=(ratio,)*3
    root.location=Vector(((index%6-2.5)*span_x,(2.5-index//6)*span_y,0))-(maximum+minimum)*ratio*.5

def add_sun(name,pos,color,energy,radius):
    data=bpy.data.lights.new(name,'SUN')
    data.color=color
    data.energy=energy
    data.angle=radius
    obj=bpy.data.objects.new(name,data)
    scene.collection.objects.link(obj)
    obj.location=pos
    obj.rotation_euler=Vector(pos).to_track_quat('Z','Y').to_euler()

add_sun("Key",(-4,3,5),(.92,.96,1),5.2,.63)
add_sun("Warm edge",(3,2,-1),(1,.64,.29),5.,.46)
add_sun("Lower rim",(-3,-5,-2),(.16,.53,1),6.3,.57)
add_sun("Specular strip",(1,-3,3),(.67,.86,1),3.3,.28)
camera=bpy.data.cameras.new("Machining plate")
camera.type="ORTHO"
camera.ortho_scale=span_x*6
obj=bpy.data.objects.new("Orthographic atlas",camera)
scene.collection.objects.link(obj)
obj.location=(0,0,49)
scene.camera=obj
if len(args)>1:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args[1]),compress=True)
bpy.ops.render.render(write_still=True)

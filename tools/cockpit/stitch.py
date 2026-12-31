"""Blender equivalent of the signed seam mask in fabric.gdshader."""
import bpy

def finish_glove():
    body = bpy.data.objects["SM_Crew_Gloves_HOTAS"]
    mesh = body.data
    old = {m.name: i for i,m in enumerate(mesh.materials)}
    if "MAT_Jersey" not in old:
        return
    mat = bpy.data.materials.new("GS-FRP-2 | panel and edge")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    output = nodes.get("Material Output")
    shader.location=(1480,200)
    output.location=(1820,200)

    def node(kind,x,y,label):
        item = nodes.new("ShaderNode"+kind)
        item.location=(x,y)
        item.label=label
        return item

    def feed(sock,value):
        if isinstance(value,bpy.types.NodeSocket):
            links.new(value,sock)
        else:
            sock.default_value=value

    def scalar(op,a,b,x,y,label=""):
        item=node("Math",x,y,label)
        item.operation=op
        feed(item.inputs[0],a)
        feed(item.inputs[1],b)
        return item.outputs[0]

    def mix(t,a,b,x,y,op="MIX"):
        item=node("MixRGB",x,y,op)
        item.blend_type=op
        for j,v in enumerate((t,a,b)):
            feed(item.inputs[j],v)
        return item.outputs[0]

    uv=node("UVMap",-2300,980,"Continuous panel coordinate")
    uv.uv_map="BakedAO_Surface"
    split=node("SeparateXYZ",-2090,980,"Surface code")
    feed(split.inputs[0],uv.outputs[0])
    delta=scalar("SUBTRACT",split.outputs[1],.37,-1890,980)
    mm=scalar("MULTIPLY",delta,125.,-1700,980,"Distance to seam in mm")

    def ramp(value,start,end,x,y,label):
        item=node("MapRange",x,y,label)
        item.clamp=True
        item.interpolation_type="SMOOTHSTEP"
        for j,v in enumerate([value,start,end,0.,1.]):
            feed(item.inputs[j],v)
        return item.outputs[0]
    hide=ramp(mm,-.21,.21,-1490,1030,"Leather on the palm")

    def line(center,width,y):
        d=scalar("SUBTRACT",mm,center,-1490,y)
        distance=scalar("ABSOLUTE",d,0.,-1300,y)
        return ramp(distance,width,.11,-1110,y,"Thread" if center else "Welt")

    edge=line(0.,.77,1560)
    a=line(1.52,.43,1850)
    b=line(2.57,.36,2140)
    uv0=node("UVMap",-2300,2550,"Fabric")
    uv0.uv_map="Weave"
    dot=node("VectorMath",-2050,2550,"Stitch spacing")
    dot.operation="DOT_PRODUCT"
    feed(dot.inputs[0],uv0.outputs[0])
    feed(dot.inputs[1],(71.,56.8,0.))
    repeat=scalar("FRACT",dot.outputs[1],0.,-1810,2550)
    thread=scalar("GREATER_THAN",repeat,.28,-1610,2550)
    both=scalar("MAXIMUM",a,b,-850,2040)
    seam=scalar("MULTIPLY",thread,both,-580,2070)
    dark=scalar("MAXIMUM",edge,seam,-340,1810,"Stitch and welt")

    def scan(key,scale,tint,y):
        vec=node("VectorMath",-1980,y,key)
        vec.operation="SCALE"
        feed(vec.inputs[0],uv0.outputs[0])
        feed(vec.inputs["Scale"],scale)
        def texture(ch,offset):
            img=node("TexImage",-1720,y+offset,key+" "+ch)
            img.image=bpy.data.images[key+"_"+ch+".jpg"]
            feed(img.inputs[0],vec.outputs[0])
            return img.outputs[0]
        lum=node("RGBToBW",-1370,y,"Dye response")
        feed(lum.inputs[0],texture("albedo",0))
        c=mix(.53,tint,lum.outputs[0],-1120,y,"MULTIPLY")
        arm=node("SeparateXYZ",-1370,y-325,"Surface")
        feed(arm.inputs[0],texture("arm",-325))
        return c,arm.outputs[1],texture("normal",-660)
    fabric=scan("knit",.82,(.024,.029,.036,1.),550)
    leather=scan("hide",.89,(.014,.017,.022,1.),-550)
    dye=mix(hide,fabric[0],leather[0],-380,490)
    thread=mix(dark,dye,(.004,.005,.006,1.),195,610)
    feed(shader.inputs["Base Color"],thread)
    # Soft palm leather has a narrower highlight than the knit.
    coated=scalar("SUBTRACT",leather[1],.112,-690,85,"Dressed leather")
    feed(shader.inputs["Roughness"],mix(hide,fabric[1],coated,-310,125))
    feed(shader.inputs["Sheen Weight"],scalar("MULTIPLY",scalar("SUBTRACT",1.,hide,-680,315),.095,-320,315))
    normal=node("NormalMap",300,-190,"Micro relief")
    normal.inputs["Strength"].default_value=2.18
    feed(normal.inputs["Color"],mix(hide,fabric[2],leather[2],-230,-280))
    bump=node("Bump",990,-155,"Turned edge")
    bump.invert=True
    bump.inputs["Strength"].default_value=.37
    bump.inputs["Distance"].default_value=.00045
    feed(bump.inputs["Height"],dark)
    feed(bump.inputs["Normal"],normal.outputs[0])
    feed(shader.inputs["Normal"],bump.outputs[0])
    for name in ("MAT_Jersey","MAT_Hide"):
        slot=old[name]
        updated=mat if name=="MAT_Jersey" else mat.copy()
        updated.diffuse_color=mesh.materials[slot].diffuse_color
        updated.name="GS-FRP-2 | "+name[4:]
        mesh.materials[slot]=updated

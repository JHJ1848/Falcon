extends RefCounted
## Reference frame of a rail is +Y out of the skin, +Z aft. All mechanical
## centres were authored in this frame. The GLB surface groups keep one
## material, so level changes don't rebuild or import geometry.
const Ports=preload("res://fleet/ports.gd")
const OFFSETS={
	"Bed":Vector3(0.,-.14,0.),"Socket":Vector3(0.,.01,-.25),
	"Plug":Vector3(0.,.05,-.12),"Ram":Vector3(.18,.15,.17),
	"Block":Vector3(0.,.16,0.),"Brace":Vector3(.21,.31,0.),
	"Vanes":Vector3(.0,.52,.16),"Pivot":Vector3(.04,.32,.31),
	"Live":Vector3(-.18,.41,.12),"Loom":Vector3(-.37,.23,0.),
	"SocketMate":Vector3(.0,.04,-.22),"Rotor":Vector3(.0,.35,.0)}
var root:Node3D
var metal:ShaderMaterial
var casework:Dictionary={}
var slices:Array[MeshInstance3D]=[]
var drift:Array[Vector3]=[]
var degree:=0

func setup(parent:Node3D,packed:PackedScene,unit:String,frame:int,level:int,ghost:=false):
	root=packed.instantiate()
	root.name=unit+("_target" if ghost else "_station")
	parent.add_child(root)
	metal=Ports.material(frame,unit,level)
	metal.set_shader_parameter(&"preview",ghost)
	degree=level
	for child:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		child.material_override=metal
		child.lod_bias=1.5
		if ghost:child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var key:=String(child.name)
		if key.begins_with("Cowl") or key.begins_with("Lock") or (unit=="rail" and key in ["Ram","Plug"]):
			casework[key]=child
		elif not ghost:
			var displace:Vector3=OFFSETS.get(key,Vector3.ZERO)
			if key.begins_with("Level"):
				displace=Vector3(.0,.35+float(key.substr(5,1))*.081,-.12)
			if key.begins_with("Light"):displace=Vector3(.0,.25,.02)
			if not displace.is_zero_approx():
				slices.append(child)
				drift.append(displace)

func grade(level:int):
	if degree!=level:
		degree=level
		metal.set_shader_parameter(&"grade",float(level))

func drive(t:float,stroke:float,lock:float,powered:float,burst:float,explode:float,cut:float):
	if not root.visible:return
	metal.set_shader_parameter(&"motion",Vector4(stroke,sin(t*1.87)*stroke,t,powered))
	metal.set_shader_parameter(&"start",burst)
	metal.set_shader_parameter(&"isolate",cut)
	for n in slices.size():slices[n].position=drift[n]*explode
	if not casework.has("CowlR"):return
	# Hinges through the long brass pivot pins, jaws over the three
	# retaining tabs. Connection pins never move through the cover.
	for side in [-1.,1.]:
		var suffix:="L" if side<0. else "R"
		var hood:Node3D=casework["Cowl"+suffix]
		var pin:=Vector3(side*.313,.058,0.)
		var b:=Basis(Vector3.BACK,-side*(stroke*1.24+explode*.31))
		hood.transform=Transform3D(b,pin-b*pin+Vector3(.265*side,.10,0.)*explode)
		casework["Lock"+suffix].position=Vector3(side*(.07*lock+.39*explode),.023*lock,.0)
	casework.Ram.position=Vector3(0.,.0,.137*lock)
	casework.Plug.position=Vector3(0.,.0,-.078*lock-.19*explode)

func slide(amount:float):
	# First lift from the captive rails, then clear the airframe entirely.
	var lift:=smoothstep(.6,1.,amount)
	root.position=Vector3(.0,.026*amount+.48*lift,.88*smoothstep(.0,.85,amount)+lift*.34)

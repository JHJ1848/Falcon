extends Node3D
## Virtual reflectometry with a separate track-mounted deposition head. Power
## stages control incidence, scattering, attenuation and the return trace.
const FAB:=preload("res://menu/hangar/fabrication.gd")
const PLAN:=preload("res://menu/hangar/aero_plan.gd")
const FIELD:=preload("res://menu/hangar/anechoic.gdshader")
var sample_at:Vector3
var strength:=0.
var attenuation:=0.
var phase:=0.
var angle:=0.
var return_ratio:=0.
var _frame:int
var _level:int
var _span:float
var _backscatter:float
var _bridge:Node3D
var _shoe:Node3D
var _field:MeshInstance3D
var _material:ShaderMaterial
var _collector:MeshInstance3D
var _enamel:StandardMaterial3D

func setup(_ship:Node3D, frame:int, _slot:int, level:int, palette:Array, _jobs=null) -> void:
	set_meta("no_scan",true)
	_frame=frame
	_level=level
	_span=[8.75,7.65,11.63][frame]
	_backscatter=1.-float(Profile.catalog[frame].parts[7].levels[level-1].stats[0].current)/100.
	var liner:=FAB.metal(Color("26313b"),.79,.34)
	var cast:=FAB.metal(Color("939692"),.76,.31)
	var cap:=FAB.metal(Color("d8ae63"),.63,.381)
	var piston:=FAB.metal(Color("b4c4cc"),.93,.18)
	_enamel=FAB.metal(Color(palette[1]).lightened(.17),.49,.38)
	_bridge=FAB.hinge(self,Vector3.ZERO)
	_shoe=FAB.hinge(_bridge,Vector3(0.,-.12,0.))
	# Twin suspended traverses descend from the overhead bridge crane.
	for side in [-1.,1.]:
		var x:float=side*_span*.7
		FAB.beam(_bridge,Vector3(x,.08,0.),Vector3(x,7.,0.),.038,piston)
		FAB.beam(_bridge,Vector3(x,.25,0.),Vector3(x,1.08,0.),.082,liner)
		FAB.block(_bridge,Vector3(x,.03,0.),Vector3(.5,.34,.43),_enamel,.052)
		FAB.block(_bridge,Vector3(x,.17,0.),Vector3(.49,.037,.41),cap,.011)
		FAB.block(_shoe,Vector3(side*_span,0.,0.),Vector3(.12,.19,.27),cap,.018)
	for z in [-.108,.108]:
		FAB.beam(_bridge,Vector3(-_span,.0,z),Vector3(_span,.0,z),.03,piston)
	FAB.block(_bridge,Vector3.ZERO,Vector3(_span*2.,.13,.16),liner,.027)
	var jets:=[]
	var diffusers:=[]
	for n in 40:
		var x:=float(n-19.5)*_span/20.
		jets.append(Transform3D(Basis.IDENTITY,Vector3(x,0.,0.)))
		diffusers.append(Transform3D(Basis.IDENTITY,Vector3(x,-.09,0.)))
	var slot:=BoxMesh.new()
	slot.size=Vector3(_span/21.,.1,.173)
	FAB.batch(_shoe,slot,cast,jets)
	var diffuser:=CylinderMesh.new()
	diffuser.height=.087
	diffuser.radial_segments=12
	diffuser.bottom_radius=.071
	diffuser.top_radius=.046
	FAB.batch(_shoe,diffuser,liner,diffusers)
	_material=ShaderMaterial.new()
	_material.shader=FIELD
	# The test site is a surveyed, rigid section of the pressure surface.
	# The first three ribs share their stations across all wing grades.
	var ribs:=PLAN.wing(frame,1,-1.)
	var root:=2 if frame==2 else 1
	var foil:=ribs[root].between(ribs[root+1],.57)
	sample_at=foil.point(.345,1.)
	_material.set_shader_parameter("grade",Profile.Design.trim(level))
	_field=FAB.mesh_node(self,_web(false),_material,sample_at)
	_field.custom_aabb=AABB(Vector3(-9.,-1.,-9.),Vector3(18.,9.,18.))
	_field.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_collector=FAB.mesh_node(_shoe,_web(true),_material,Vector3(0.,-.123,0.))
	_collector.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bridge.hide()
	_field.hide()

func repaint(palette:Array) -> void:
	_enamel.albedo_color=Color(palette[1]).lightened(.17)

func _web(mist:bool) -> ArrayMesh:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if mist:
		for i in 40:
			var x:float=(i-19.5)*_span/20.
			for point in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
				var t:float=point.y
				var width:=lerpf(.006,.34,t)
				surface.set_uv(Vector2(point.x,2.))
				surface.add_vertex(Vector3(x+(point.x-.5)*width,-t*2.55,.02*t))
	else:
		# Three timed fronts, two waveguide marks and a measured section.
		# The shader displaces each along the same ray used by the surface.
		for beam in 2:
			for feature in 6:
				for i in 56:
					for step in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
						var u:float=(i+step.x)/56.
						surface.set_uv(Vector2(u,beam))
						surface.add_vertex(Vector3(u*2.-1.,step.y-.5,feature))
	return surface.commit()

func drive(_dt:float, activity:float, power:float, cycle:float, fitting:float) -> void:
	strength=activity
	angle=([.63,.87,.51][_frame] as float)+(.245+.028*_level)*sin(cycle*(1.125+_frame*.14))
	phase=fposmod(cycle*(.635+_level*.042),1.)
	var absorption:=smoothstep(.46,.74,power)
	return_ratio=clampf(_backscatter*(.73+.24*cos((angle-.49)*3.))+.12*(1.-absorption),.032,.84)
	attenuation=1.-return_ratio
	_field.visible=activity>.001
	if _field.visible:
		_material.set_shader_parameter("strength",strength)
		_material.set_shader_parameter("angle",angle)
		_material.set_shader_parameter("attenuation",attenuation)
		_material.set_shader_parameter("phase",phase)
		_material.set_shader_parameter("power",power)
	_bridge.visible=fitting>=.0 and fitting<.972
	if _bridge.visible:
		var pass_t:=smoothstep(.26,.82,fitting)
		_bridge.position.z=lerpf(-11.,8.,pass_t)
		var track:=smoothstep(.025,.27,fitting)*(1.-smoothstep(.791,.973,fitting))
		var clearance:=smoothstep(1.,4.1,_bridge.position.z)*(1.-smoothstep(5.5,7.,_bridge.position.z))
		_bridge.position.y=lerpf(14.,2.74+clearance*[.92,1.12,.05][_frame],track)
		_shoe.position.y=-.12-.088*track
		_material.set_shader_parameter("phase",fitting)
		_material.set_shader_parameter("coating",track)

extends RefCounted
## All measurements come from the Bob/Blender bind pose, in metres.
## The two controllers are independent roots in one skinned mesh. Each
## wrist is a socket on its controller. No stretching or frame-by-frame
## vertex edits, even at opposite ends of the two control travels.
const CREW=preload("res://career/cockpit/pilot.glb")
const SHADER=preload("res://career/cockpit/fabric.gdshader")
var skeleton:Skeleton3D
var mesh:MeshInstance3D
var mat:ShaderMaterial
var left:Arm
var right:Arm
var _axes:=Vector2.ZERO
var _power:=0.
var _snap:=true

class Arm:
	var rig:Skeleton3D
	var upper:int
	var lower:int
	var palm:int
	var lever:int
	var a:Transform3D
	var b:Transform3D
	var w:Transform3D
	var c:Transform3D
	var far:float
	var near:float
	var pole:Vector3
	var socket:Vector3
	var fingers:Array[int]=[]
	var rotation:Array[Quaternion]=[]
	var axis:Array[Vector3]=[]

	func _init(s:Skeleton3D,side:String):
		rig=s
		upper=s.find_bone(side+"_upper")
		lower=s.find_bone(side+"_lower")
		palm=s.find_bone(side+"_hand")
		lever=s.find_bone(side+"_handle")
		a=s.get_bone_global_rest(upper)
		b=s.get_bone_global_rest(lower)
		w=s.get_bone_global_rest(palm)
		c=s.get_bone_global_rest(lever)
		far=b.origin.distance_to(a.origin)
		near=w.origin.distance_to(b.origin)
		pole=(b.origin-a.origin).slide((w.origin-a.origin).normalized()).normalized()
		for digit in ["index","middle","ring","little","thumb"]:
			for i in 3:
				var index:=s.find_bone(side+"_"+digit+str(i))
				fingers.append(index)
				rotation.append(s.get_bone_rest(index).basis.get_rotation_quaternion())
				var hinge:=Vector3.UP if side=="R" else Vector3.LEFT
				if digit=="thumb":hinge=Vector3.RIGHT if side=="R" else Vector3.FORWARD
				axis.append((s.get_bone_global_rest(index).basis.inverse()*hinge).normalized())

	# The shortest-arc constructor may round sub-milliradian changes to
	# identity. In the normal reach envelope these rays are never opposed.
	func _arc(start:Vector3,finish:Vector3)->Basis:
		var a:=start.normalized()
		var b:=finish.normalized()
		var v:=a.cross(b)
		return Basis(Quaternion(v.x,v.y,v.z,1.+a.dot(b)).normalized())

	func pose(turn:Basis,pressure:float,thumb:float):
		socket=c.origin+turn*(w.origin-c.origin)
		var reach:=socket-a.origin
		var distance:=clampf(reach.length(),absf(far-near)+.00001,far+near-.00001)
		var ray:=reach.normalized()
		var along:float=(far*far-near*near+distance*distance)/(2.*distance)
		var bend:=sqrt(maxf(0.,far*far-along*along))
		var elbow:=a.origin+ray*along+pole.slide(ray).normalized()*bend
		var arm_turn:=_arc(b.origin-a.origin,elbow-a.origin)
		var fore_turn:=_arc(w.origin-b.origin,socket-elbow)
		# Local rotations preserve all rest lengths. Distribute pronation
		# between the radius and the glove without pulling the wrist off the grip.
		var u:=arm_turn*a.basis
		var axis_fore:=(socket-elbow).normalized()
		var swing:Quaternion=(turn*fore_turn.inverse()).get_rotation_quaternion()
		var twist:=2.*atan2(Vector3(swing.x,swing.y,swing.z).dot(axis_fore),swing.w)
		fore_turn=Basis(axis_fore,wrapf(twist,-PI,PI)*.58)*fore_turn
		var fore:=fore_turn*b.basis
		rig.set_bone_pose_rotation(lever,(turn*c.basis).get_rotation_quaternion())
		rig.set_bone_pose_rotation(upper,u.get_rotation_quaternion())
		rig.set_bone_pose_rotation(lower,(u.transposed()*fore).get_rotation_quaternion())
		rig.set_bone_pose_rotation(palm,(fore.transposed()*turn*w.basis).get_rotation_quaternion())
		for i in fingers.size():
			# Only residual knuckle pressure, never open a hand in flight.
			var angle:float=thumb*.028 if i>=12 else pressure*(.0035 if i%3==0 else .009)
			rig.set_bone_pose_rotation(fingers[i],rotation[i]*Quaternion(axis[i],angle))

func build(host:Node3D):
	var pilot=CREW.instantiate()
	host.add_child(pilot)
	skeleton=pilot.find_child("Skeleton3D",true,false)
	mesh=skeleton.find_children("*","MeshInstance3D",true,false)[0]
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	mesh.extra_cull_margin=.13
	mesh.lod_bias=.39 if Profile.low_fx() else 3.5
	mat=ShaderMaterial.new()
	mat.shader=SHADER
	for tex in ["hide","knit","weave"]:
		for channel in ["albedo","arm","normal"]:
			var key:String=tex+"_"+channel
			mat.set_shader_parameter(key,load("res://career/cockpit/surfaces/"+key+".jpg"))
	for channel in ["resin_normal","resin_rough"]:
		mat.set_shader_parameter(channel,load("res://career/cockpit/surfaces/"+channel+".jpg"))
	mat.set_shader_parameter("economy",Profile.low_fx())
	mesh.material_override=mat
	var lap:Node3D=preload("res://career/cockpit/lap.glb").instantiate()
	host.add_child(lap)
	for part:MeshInstance3D in lap.find_children("*","MeshInstance3D",true,false):
		part.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.material_override=mat
		part.lod_bias=.3 if Profile.low_fx() else 2.
	left=Arm.new(skeleton,"L")
	right=Arm.new(skeleton,"R")

func reset():
	_snap=true

func advance(p,dt:float):
	var command:=Vector2(p.request.x,p.request.y).clamp(-Vector2.ONE,Vector2.ONE)
	_axes=_axes.lerp(command,1. if _snap else 1.-exp(-dt*21.))
	_power=lerpf(_power,p.engine.demand,1. if _snap else 1.-exp(-dt*13.))
	_snap=false
	var strain:=clampf(absf(p.gforce-1.)*.23,0.,1.)
	var grip:=Vector2(.65*_power+.35*strain,clampf(_axes.length()*.7+strain*.3,0.,1.))
	right.pose(Basis(Vector3.BACK,-_axes.x*.135)*Basis(Vector3.RIGHT,_axes.y*.139),grip.y,_axes.y)
	left.pose(Basis(Vector3.RIGHT,lerpf(.218,-.204,_power)),grip.x,p.engine.burner)
	mat.set_shader_parameter("effort",grip)

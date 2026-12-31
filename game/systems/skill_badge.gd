extends TextureRect
## All surfaces share the same art, rim, radial timer and interaction envelope.
## The pilot remains the sole owner of charges, cooldown and effect duration.
const Skills=preload("res://systems/abilities.gd")
const SCHEDULER=preload("res://systems/avionics.gd").SCHEDULER
const Tuning=preload("res://pilot_log/calibration.gd")
const MATERIAL=preload("res://systems/skill_badge.gdshader")
const ART=[
	preload("res://systems/skills/nf_focus.webp"),
	preload("res://systems/skills/nf_pulse.webp"),
	preload("res://systems/skills/kx_return.webp"),
	preload("res://systems/skills/kx_limit.webp"),
	preload("res://systems/skills/vx_cruise.webp"),
	preload("res://systems/skills/vx_vector.webp")]
const READY=preload("res://sounds/feedback/ready.wav")
const CLOCK=preload("res://brand/NotoSansSC-Falcon.ttf")
var _mat:=ShaderMaterial.new()
var _id:=-1
var _rank:=-1
var _hover:=false
var _press:=false
var _motion:=Vector4.ZERO
var _shade:=Vector4(1.,0.,0.,0.)
var _last:=-1
var _pilot:=0
var _remaining:=-1.
var _extra:=0
var _key:=""
var _stage:=Control.new()
var _interactive:=false
var _dirty:=false

static func grade(frame:int,slot:int)->int:
	var map:int=Profile.logbook.fleet[frame].maps[Tuning.SKILL_Q+slot]
	return Profile.software[frame][SCHEDULER]+int(map!=0)

static func mount(parent:Node,frame:int,slot:int,rect:Rect2,cap:="",rank:=-1):
	var b=new()
	parent.add_child(b)
	b.equip(2*frame+slot,grade(frame,slot) if rank<0 else rank,cap)
	b.place(rect)
	b.watch(true)
	return b

# Hangar previews use the default career bindings. Special sorties supply
# their own context-dependent labels from the live flight session.
static func loadout_key(slot:int)->String:
	if Profile.pad_hint:return Profile.input_source.cap("RB" if slot==0 else "R3")
	return "" if Profile.touch_ui or Profile.touch_hint else "QE"[slot]

static func mount_loadout(parent:Node,frame:int,slot:int,rect:Rect2,rank:=-1):
	var b=mount(parent,frame,slot,rect,loadout_key(slot),rank)
	Profile.input_source.changed.connect(b._refresh_loadout)
	return b

func _refresh_loadout():
	equip(_id,_rank,loadout_key(_id%2))

func _init():
	name="SkillBadge"
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode=TextureRect.STRETCH_SCALE
	mouse_filter=MOUSE_FILTER_IGNORE
	_mat.shader=MATERIAL
	material=_mat
	_stage.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(_stage)
	_stage.draw.connect(_paint)
	resized.connect(_reshape)
	set_process(false)

func equip(id:int,rank:int,cap:=""):
	if _id==id and _rank==rank and _key==cap:return
	_id=id
	_key=cap
	_rank=rank
	texture=ART[id]
	accessibility_name=L10n.ui(Skills.KIT[id].title)
	_mat.set_shader_parameter(&"accent",Skills.KIT[id].color)
	_mat.set_shader_parameter(&"level",float(rank))
	_mat.set_shader_parameter(&"motion",.78 if Profile.low_fx() else 1.)
	_stage.queue_redraw()

func place(rect:Rect2,alpha:=1.):
	var d:=minf(rect.size.x,rect.size.y)
	size=Vector2.ONE*d
	position=rect.get_center()-size*.5
	modulate.a=alpha

func _reshape():
	pivot_offset=size*.5
	_stage.size=size
	_stage.queue_redraw()

func contains(point:Vector2)->bool:
	return is_visible_in_tree() and get_global_rect().has_point(point)

func watch(on:bool):
	if _interactive==on:return
	_interactive=on
	set_process(true)

func highlight(on:bool):
	if on==_hover:return
	_hover=on
	if on:
		_motion.x=.75
		_motion.y=0.
	_mat.set_shader_parameter(&"effects",_motion)
	set_process(true)

func press(on:bool):
	if _press==on:return
	_press=on
	_dirty=true
	set_process(true)

func update_state(fill:float,active:bool,cooling:bool,blocked:bool,seconds:float,extra:=0):
	var v:=Vector4(clampf(fill,0.,1.),float(active),float(cooling),float(blocked))
	if _shade!=v:
		_shade=v
		_mat.set_shader_parameter(&"state",v)
	var display:=ceilf(seconds*10.)*.1 if seconds>0. else 0.
	if _remaining!=display or extra!=_extra:
		_remaining=display
		_extra=extra
		_stage.queue_redraw()

func live(p,frame:int,slot:int,cap:=""):
	var skill:Skills=p.skills
	var id:=frame*2+slot
	if _pilot!=skill.get_instance_id():
		_last=-1
		_pilot=skill.get_instance_id()
		_motion=Vector4.ZERO
		scale=Vector2.ONE
		_mat.set_shader_parameter(&"effects",_motion)
	equip(id,grade(frame,slot),cap)
	var active:=skill.active==id
	var left:=skill.remaining if active else skill.cooldown[slot]
	var next:=2 if active else (1 if left>0. else 0)
	var extra:=skill.spare if slot==1 else 0
	var locked:bool=slot==1 and frame!=2 and p.systems.thermal_lock and not active
	var progress:=left/skill.duration(id) if active else 1.-left/maxf(.01,skill.reset_time(id))
	if next!=_last:
		if active:
			_motion.z=1.
			_motion.w=0.
			_apply()
		elif next==0 and _last>0:
			_motion.w=1.
			ScoreAudio.depart(READY,-15.5)
			_apply()
		_last=next
	update_state(progress,active,next==1,locked,left,extra)

func _apply():
	var recoil:=.19*_motion.z-.082*sin((1.-_motion.z)*PI)
	scale=Vector2.ONE*(1.+.058*_motion.x-recoil-.062*float(_press))
	_mat.set_shader_parameter(&"effects",_motion)
	set_process(true)

func _process(dt:float):
	if _interactive:
		highlight(is_visible_in_tree() and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED and get_rect().has_point(get_parent().get_local_mouse_position()))
	var next:=Vector4(move_toward(_motion.x,float(_hover),dt*10.),minf(1.,_motion.y+dt*2.57),
			maxf(0.,_motion.z-dt*4.3),maxf(0.,_motion.w-dt*1.72))
	var changed:=_motion!=next
	_motion=next
	if changed or _dirty:
		_apply()
		_dirty=false
	elif not _interactive:set_process(false)

func _number(at:Vector2,width:float,value:String,pt:int,hue:Color):
	_stage.draw_string_outline(CLOCK,at,value,HORIZONTAL_ALIGNMENT_CENTER,width,pt,3,Color(.005,.013,.02,.96))
	_stage.draw_string(CLOCK,at,value,HORIZONTAL_ALIGNMENT_CENTER,width,pt,hue)

func _paint():
	if _id<0 or size.x<20.:return
	var d:=size.x
	var hue:Color=Skills.KIT[_id].color
	if _remaining>0. and _shade.y==0.:
		var num:="%.1f"%_remaining if _remaining<3. else str(ceili(_remaining))
		_number(Vector2(0,d*.63),d,num,clampi(roundi(.36*d),12,29),Color.WHITE)
	if _key!="":
		var span:=clampf(d*.38,14.,24.)
		var pt:=roundi(span*(.79 if _key.length()==1 else .67))
		var width:=minf(d,maxf(span,CLOCK.get_string_size(_key,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x+4.))
		_stage.draw_rect(Rect2(0.,d-span,width,span),Color(.011,.046,.076,.93))
		_number(Vector2(0,d-span*.22),width,_key,pt,Color.WHITE)
	if _rank>0 and d>=32.:
		var count:=mini(4,_rank)
		for i in count:
			var p:=Vector2(d*.84-5.*i,.104*d)
			_stage.draw_line(p+Vector2(-2,4),p,Color("041321"),4.,true)
			_stage.draw_line(p+Vector2(-2,4),p,Color("ffda87"),2.,true)
	if _extra>0:_number(Vector2(.38*d,.87*d),d*.62,"+%d"%_extra,clampi(roundi(d*.24),11,20),hue)
	if _shade.w>.5:
		_stage.draw_texture_rect(preload("res://menu/icons/lock.svg"),Rect2(size*.29,size*.42),false,Color("ffb566"))

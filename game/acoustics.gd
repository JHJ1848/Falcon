extends Node
# Interactive sound for the playable build. The final edit has a separate 48 kHz mix.
const SOUNDS={
    "turbine":preload("res://sounds/turbine.ogg"),
    "wind":preload("res://sounds/airstream.ogg"),
    "body":preload("res://sounds/vibration.ogg"),
    "actuator":preload("res://sounds/hydraulic.ogg"),
    "lock":preload("res://sounds/lock.ogg"),
    "gate":preload("res://sounds/passage.ogg")
}
const Course=preload("res://course.gd")
var layers={}
var muted=false
var moving=0
var last_fold=0.
var next_gate=0
var master=0.
var flyby
func _ready():
    for name_id in SOUNDS:
        var p=AudioStreamPlayer.new()
        p.bus="Effects"
        add_child(p)
        var loop=name_id in ["turbine","wind","body"]
        p.stream=SOUNDS[name_id]
        p.stream.loop=loop
        p.volume_db=-78
        layers[name_id]=p
        if loop:p.play()
    if not Course.stage.is_empty():
        flyby=preload("res://career/flyby.gd").new()
        flyby.bind(self)
func reset():
    if flyby:flyby.reset()
    master=0.;moving=0;last_fold=0.;next_gate=0
    for k in ["gate","actuator","lock"]:layers[k].stop()
func set_layer(k,gain,pitch):
    var p=layers[k]
    p.pitch_scale=clampf(pitch,.58,1.57)
    p.volume_db=linear_to_db(maxf(.00001,gain*master))
func strike(k,volume,pitch):
    if muted:return
    set_layer(k,volume,pitch)
    layers[k].play()
func toggle():
    muted=not muted
    if muted:
        for p in layers.values():p.volume_db=-85.
        master=0.
func drive(p,dt,view):
    var target=0. if muted or p.failed or p.victory else .788
    master=move_toward(master,target,dt*(1.12 if target==0 else 2.9))
    if flyby:flyby.drive(p,dt,view)
    var speed=clampf((p.speed-145.)/122.,0.,1.05)
    var load_factor=clampf((p.gforce-.85)/6.,0.,1.)
    var roll=absf(p.roll_rate)*.46
    var tunnel=1.-smoothstep(327.,414.,p.d) if Course.stage.is_empty() and not p.navigating else 0.
    var nozzle=1. if view==0 else (.63 if view==2 else .79)
    set_layer("turbine",(.095+.034*speed+.04*tunnel+.02*load_factor)*nozzle*p.engine.n1,
              .71+.13*speed+.21*p.engine.n2)
    set_layer("wind",(.105+.124*speed+.066*roll+.092*load_factor)*(1.19 if view==3 else 1.),
              .819+.283*speed+.069*roll)
    set_layer("body",.09+.214*load_factor+.087*roll+.144*tunnel,.87+.17*speed+.084*load_factor)
    var move=int(signf(p.fold-last_fold))
    if move!=0 and move!=moving:strike("actuator",.35,1.03 if move==1 else .82)
    if moving!=0 and move==0 and (p.fold<.001 or p.fold>.999):strike("lock",.516,.86)
    last_fold=p.fold;moving=move
    var passed:bool=next_gate<p.passed if p.navigating else next_gate<Course.GATES.size() and p.d+p.speed*.14>=Course.GATES[next_gate]
    if passed:
        strike("gate",.63 if Course.stage.is_empty() and next_gate==Course.NARROW else .41,.83+.27*speed)
        next_gate+=1
func release_audio():
    for p in layers.values():
        p.stop()
        p.stream=null
    layers.clear()
func _exit_tree():
    release_audio()

extends RefCounted
# Samples are baked by running dynamics.gd. The controls, not these samples, drive the jet.
const FINISH_RADIUS := 150.
const NARROW=3
const SPANS=[7.9,6.8,10.8]
const POST_WIDTH=3.08
const POST_TOP=2.4
const BEAM_HEIGHT=1.
static var route=JSON.parse_string(FileAccess.get_file_as_string("res://route.json"))
static var GATES=route.gates
static var END=route.end
# The physical gate and its scoring plane must use the same opening.
static func half_gate(frame_id:int,narrow:bool)->float:
    return [6.78,8.05,12.05][frame_id] if narrow else 18.64
static func at(d:float,k:int)->float:
    var pts=route.points
    if d<=0:return pts[0][k]
    if d>=pts[-1][0]:return pts[-1][k]
    var a=0;var b=pts.size()-1
    while b-a>1:
        var j=(a+b)>>1
        if pts[j][0]<d:a=j
        else:b=j
    var u=(d-pts[a][0])/(pts[b][0]-pts[a][0])
    return lerpf(pts[a][k],pts[b][k],u)
static func axis(d:float)->float:
    if stage.is_empty():return at(d,1)
    var u=d*_frequency
    var bend=sin(u+_phase)-sin(_phase)
    # Alternate a broad headland with a short counter-turn. The long curve
    # offsets the two sets of peaks so that sightlines open gradually.
    var drift=sin(u*.43-_phase)-sin(-_phase)
    var cape=sin(1.94*u+.6*_phase)-sin(.6*_phase)
    return _radius*(bend+.67*drift+.123*cape)
static func altitude(d:float)->float:
    if stage.is_empty():return at(d,2)
    if stage.region==0:return 26.
    var u=d*_frequency
    return 41.+stage.region*11.+(7.+stage.region*5.)*sin(1.15*u+_phase)+3.5*sin(2.37*u)+stage.region*5.*sin(.71*u-_phase)
static func center(d:float)->Vector3:return Vector3(axis(d),altitude(d),-d)
static func direction(d:float)->Vector3:return (center(d+5)-center(d-5)).normalized()

# The baked guide is sampled at 30 Hz. Look up the local time from actual
# distance, so a faster or slower pilot gets the turn command at the right point.
static func path_time(d:float)->float:
    var pts=route.points
    if d<=0:return 0.
    var a=0;var b=pts.size()-1
    if d>=pts[b][0]:return b/30.
    while b-a>1:
        var j=(a+b)>>1
        if pts[j][0]<d:a=j
        else:b=j
    return (a+inverse_lerp(pts[a][0],pts[b][0],d))/30.

# Career scenery, optional scoring markers and demonstration paths.
static var stage:Dictionary={}
static var beacons:Array=[]
static var _offsets:Array[Vector2]=[]
static var _phase:=0.
static var _frequency:=0.
static var _radius:=0.
static var _spacing:=0.
static var _dive:=-1

# One knot per portal. Establish a rhythm before each change of direction.
# The first lesson introduces sidestepping before adding altitude changes.
const LINES=[
    [[0,0],[3,0],[21,1],[-16,5],[2,-4]],
    [[-3,0],[-19,2],[9,7],[21,1],[-10,-6],[-18,4]],
    [[5,0],[21,-4],[2,-7],[-21,3],[-13,8],[18,4],[4,-6]],
    [[-6,-1],[-20,-7],[15,-4],[21,8],[-16,5],[5,-8]],
    [[7,2],[22,6],[0,-3],[-23,-8],[-18,4],[20,8],[17,-6],[-12,2]],
    [[-7,1],[18,7],[22,-4],[-15,-8],[-24,4],[11,9],[23,-6],[-15,1],[3,9]],
    [[6,-3],[-21,-8],[-15,9],[22,4],[9,-9],[-23,-4],[6,9],[22,-4]],
    [[-8,3],[-24,-7],[12,-9],[22,8],[-19,6],[-22,-9],[20,-3],[-11,9],[14,-8]],
    [[9,-3],[24,9],[-18,5],[-24,-9],[17,-6],[23,9],[-20,-8],[11,7],[-23,4],[18,-9]]
]

static func setup(spec:Dictionary):
    stage=spec
    _offsets=[]
    beacons=[]
    if stage.is_empty() or stage.id<0:
        stage={}
        GATES=route.gates
        END=route.end
        return
    END=stage.length
    GATES=[]
    var rng=RandomNumberGenerator.new()
    rng.seed=stage.seed
    _phase=rng.randf_range(-PI,PI)
    _frequency=TAU/(2770.-56.*stage.rank+rng.randf_range(-150.,150.))
    _radius=[76.,125.,99.,108.,118.,114.,85.,111.,121.][stage.rank]
    if stage.get("free",false):
        _spacing=1.
        _dive=-1
        _offsets.append(Vector2.ZERO)
        return
    _spacing=(END-180.)/stage.gate_count
    _dive=3+stage.rank%3 if stage.rank>=3 else -1
    _offsets.append(Vector2.ZERO)
    for i in range(stage.gate_count):
        var knot:Vector2
        if stage.relay:
            var side=1. if i%4<2 else -1.
            knot=Vector2(side*rng.randf_range(10.,24.),rng.randf_range(-9.,9.))
            if i==0:knot*=.35
        else:
            var p=LINES[stage.rank][i]
            knot=Vector2(p[0],p[1])
        _offsets.append(knot)
        GATES.append((i+1)*_spacing)
        for j in [1,2,3]:
            beacons.append(guide((i+j*.25)*_spacing))

static func guide_offset(d:float)->Vector2:
    if stage.is_empty() or d<=0.:return Vector2.ZERO
    var t=d/_spacing
    var i=floori(t)
    if i>=_offsets.size()-1:return _offsets[-1]
    var u=t-i
    var offset=_offsets[i].lerp(_offsets[i+1],smoothstep(0.,1.,u))
    # A single low pass offers reheat energy and a skim bonus. Both the
    # entry and recovery have zero slope at their portal.
    if i==_dive or (stage.relay and i>=3 and posmod(i-_dive,7)==0):
        offset.y=lerpf(offset.y,-19.,sin(PI*u)**2)
    return offset

static func guide(d:float)->Vector3:
    if stage.is_empty():return center(d)
    var offset=guide_offset(d)
    return center(d)+Vector3(offset.x,offset.y,0.)

static func finish()->Vector3:
    return guide(END)

static func gate_center(i:int)->Vector3:
    return guide(GATES[i])

static func gate_axis(i:int)->Basis:
    var f=direction(GATES[i])
    if not stage.is_empty():f.y=0.
    return Basis.looking_at(f.normalized(),Vector3.UP)

static func gate_width(i:int,airframe:int)->float:
    if stage.is_empty():return half_gate(airframe,i==NARROW)
    # Reserve the open span of each model in addition to the steering window.
    return SPANS[airframe]+15.6-.96*stage.rank+(.9 if i==0 else 0.)

static func gate_height(i:int)->float:
    if stage.is_empty():return 10.42 if i==NARROW else 12.78
    return 14.3-.57*stage.rank+(.35 if i==0 else 0.)

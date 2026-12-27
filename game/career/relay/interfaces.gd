extends RefCounted
## Only the airframe actually flying supplies the buses. Take a snapshot at
## dispatch rather than walking the rack or allocating a dictionary per frame.
var exit_speed:=0.
var hot_speed:=0.
var fuel:=0.
var quench:=0.
var charges:=0
var _banked:=0.
var _stored:=false
var _until:=0.
var _armed_at:=0.
var _burn:=0.
var _live:=false
var _low:=0.
var _forward:=0.

func connect_to(d):
	var b=d.b
	exit_speed=b.stat("slipjet")
	hot_speed=b.stat("blackstart")
	fuel=b.stat("crossfeed")*.01
	quench=b.stat("cryobank")*.01
	charges=int(b.stat("divejet"))
	d.corridor.link(b.stat("guidelink"))

func thrust(d,p,dt:float)->float:
	var bonus:=0.
	if exit_speed>0.:
		var bank:=absf(wrapf(p.bank,-PI,PI))
		if p.clock>=_armed_at:
			if bank>=PI*.25 and bank<PI*.55:
				_banked+=dt
				if _banked>=.5:_stored=true
			else:
				_banked=0.
				if bank>=PI*.55:_stored=false
			if _stored and bank<.20:
				_stored=false
				_until=p.clock+3.
				_armed_at=_until+2.
				d.announce("矢量回弹   /   +%d m/s"%roundi(exit_speed),Color("62e5fd"),1.2,"ignite")
		if p.clock<_until:bonus+=exit_speed
	if hot_speed>0.:
		_burn=_burn+dt if p.burn_command and not p.systems.thermal_lock else 0.
		if not _live and _burn>=3.:
			d.announce("涡芯超频   /   +%d m/s"%roundi(hot_speed),Color("fdb45c"),1.15,"ignite")
		_live=_burn>=3.
		if _live:
			p.systems.heat=minf(1.,p.systems.heat+dt*.045)
			bonus+=hot_speed
	return bonus

func recover(d,p,dt:float,beacons:int,prior:int):
	if quench>0. and not p.burn_command and p.systems.heat>.03:
		p.skills.cooldown.x=maxf(0.,p.skills.cooldown.x-dt*quench)
	if fuel>0. and beacons/5>prior/5:
		var kg:float=p.endurance.refuel(p,fuel*(beacons/5-prior/5))
		if kg>.01:d.announce("信标配油    +%.0f kg"%kg,Color("76eede"),1.4,"link")
	if charges>0 and p.d>_forward:
		# Only distance on virgin course counts. A loop or rewind cannot
		# harvest the same valley floor twice.
		if d.agl<15. and d.agl>0.:
			_low+=p.d-_forward
			if _low>=500.:
				_low-=500.
				charges-=1
				p.skills.spare+=1
				d.announce("掠地脉冲    E 备用 +1",Color("b9ff83"),1.3,"link")
		_forward=p.d

extends SceneTree
## --headless --path game --script ../tools/flight/verify_fleet.gd -- --career-sim
var profile
var course
var stages
var Pilot
var fleet
var checks:=0
var failures:=0
func check(good:bool,name_:String):
	checks+=1
	if not good:
		failures+=1
		printerr("FAIL ",name_)

func _initialize():call_deferred("_test")

func _test():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(2)
		return
	course=load("res://course.gd")
	stages=load("res://career/stages.gd")
	Pilot=load("res://career/free/pilot.gd")
	fleet=profile.Design
	_store()
	profile._reset_defaults()
	_dynamics()
	_showroom()
	_flagship()
	print("FLEET ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

func _store():
	var save:="user://fleet_test_%d.cfg"%OS.get_process_id()
	var cfg:=ConfigFile.new()
	var legacy:=[5,4,2,1,3,2,5,3]
	cfg.set_value("pilot","active",2)
	cfg.set_value("pilot","credits",7000000)
	cfg.set_value("career","record_9",{"distance":7500.})
	cfg.set_value("VX-09","owned",true)
	cfg.set_value("VX-09","parts",legacy)
	check(cfg.save(save)==OK,"legacy fixture")
	profile.restore(save)
	check(is_equal_approx(profile.depot.distance,7500.),"legacy mileage carried once")
	check(profile.levels[2].slice(0,8)==legacy and profile.active==2,"keep old parts")
	check(profile.levels[2].slice(8)==[1,1,1,1,1,1] and profile.depot.stock[2].is_empty(),"new stations default")
	profile.owned[1]=true
	for i in 3:
		var maximum:int=fleet.max_level(i)
		check(profile.catalog[i].parts.size()==[8,10,14][i],"station count")
		for n in profile.levels[i].size():
			var monotone:=true
			while profile.levels[i][n]<maximum:
				var before:int=profile.credits
				var cost:int=profile.row(i,n).cr
				if cost<=0 or not profile.upgrade(i,n) or profile.credits!=before-cost:
					monotone=false
					break
			check(monotone and not profile.upgrade(i,n) and profile.row(i,n).cr==0,"upgrade cap %s %s"%[i,n])
	var shop=profile.depot
	var money:int=profile.credits
	check(not shop.trade(profile,0,"core","make") and not shop.trade(profile,2,"core","make") and profile.credits==money,"restrictions before debit")
	shop.earn(6,50000.,2)
	for id:String in ["bus","core","augment","compressor","survey","ir","puffer","radiator"]:
		check(shop.trade(profile,2,id,"make"),"purchase "+id)
	check(shop.trade(profile,2,"core","mount") and shop.trade(profile,2,"core","level"),"prototype installation")
	check(shop.trade(profile,2,"augment","mount") and not shop.trade(profile,2,"compressor","mount"),"incompatible chargers")
	check(shop.trade(profile,2,"radiator","mount") and shop.stats(2,profile.levels[2]).active.has("破云"),"pair resonance")
	check(shop.trade(profile,2,"bus","mount") and shop.racks[2].back=="bus" and shop.stock[2].has("radiator"),"replace to shelf")
	profile.career_records[9].distance=70000.
	var levels=profile.levels.duplicate(true)
	var stored=shop.stock.duplicate(true)
	var racks=shop.racks.duplicate(true)
	check(profile.save_to(save),"save")
	profile.restore(save)
	check(is_equal_approx(profile.depot.distance,57500.) and profile.record_for(9).distance==70000.,"partial distance not credited on reload")
	check(profile.levels==levels and profile.depot.stock==stored and profile.depot.racks==racks,"fleet round trip")
	check(profile.depot.trade(profile,2,"core","remove") and profile.depot.stock[2].core==2,"remove preserves level")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	if FileAccess.file_exists(save+".bak"):DirAccess.remove_absolute(ProjectSettings.globalize_path(save+".bak"))

func _plane(i:int,s:Dictionary):
	var p=Pilot.new()
	profile.configure(p,i)
	p.computer.enabled=true
	p.setup(s,profile.levels[i])
	return p

func _dynamics():
	var s:Dictionary=stages.get_stage(1)
	course.setup(s)
	var ranges:=[]
	for i in 3:
		var p=_plane(i,s)
		for n in 600:p.advance(1./120.,Vector4.ZERO)
		print("CRUISE ",i,"  kg/s ",snappedf(p.endurance.flow,.01),"  km ",snappedf(p.endurance.metres*.001,.1))
		ranges.append(p.endurance.metres)
		var cruise:float=p.endurance.flow
		for n in 450:p.advance(1./120.,Vector4(0.,0.,0.,1.))
		check(p.endurance.flow>2.*cruise,"wet consumption")
		p.engine.fuel_kg=0.
		var v:float=p.speed
		for n in 210:p.advance(1./120.,Vector4(0.,0.,0.,1.))
		check(not p.burn_command and p.engine.thrust==0. and p.speed<v and p.gamma<0. and p.endurance.alert==4,"unpowered glide")
	check(ranges[1]<ranges[0] and ranges[0]<ranges[2],"airframe economy order")
	var test=_plane(2,s)
	var clean=_plane(2,s)
	for n in 280:
		test.advance(1./120.,Vector4(.021*signf(sin(.33*n)),.018,0.,0.))
		clean.advance(1./120.,Vector4.ZERO)
	check(test.actual.is_equal_approx(clean.actual) and test.bank==clean.bank,"assisted jitter suppression")
	for n in 7:test.advance(1./120.,Vector4(-1.,1.,0.,0.))
	check(test.computer.yaw_rate<-.15 and test.computer.pitch_rate>.13,"independent intent response")
	for n in 340:test.advance(1./120.,Vector4.ZERO)
	check(test.actual.distance_to(course.guide(test.d))<1.5,"release and recapture")
	test.computer.toggle()
	check(test.computer.direct(test,Vector2(.6,-.25),.008)==Vector2(.6,-.25),"immediate manual handoff")
	var lead=_plane(2,s)
	lead.skills.trigger(2,0)
	var old:float=lead.skills.remaining
	lead.skills.precision()
	check(lead.skills.remaining>old and lead.skills.fuel_ratio()<.3,"VX cruise extension")
	lead.skills.trigger(2,1)
	old=lead.skills.remaining
	lead.skills.precision()
	lead.skills.precision()
	check(lead.skills.remaining==old+.75 and lead.skills.vector_gain()>1.6,"one vector chain per activation")

func _showroom():
	var test=load("res://fleet/mockup.gd").new(2)
	var request=load("res://fleet/order.gd")
	var before=profile.levels.duplicate(true)
	var balance:int=profile.credits
	var q=request.new()
	q.quote(2,-1,"core",test,3)
	check(q.execute(q.action) and test.inventory.stock[2].core==3,"try locked hardware")
	q=request.new()
	q.quote(2,8,"",test,7)
	check(q.execute(q.action) and test.levels[8]==7,"prototype trial")
	for id in ["compressor","augment"]:
		q=request.new()
		q.quote(2,-1,id,test,1)
		check(q.execute(q.action)==(id=="compressor"),"trial respects interlocks "+id)
	test.reset()
	check(test.inventory.racks[2].is_empty() and test.levels==before[2],"restore showroom")
	check(profile.credits==balance and profile.levels==before and not profile.owned[2] and profile.depot.stock[2].is_empty(),"no trial purchases")

func _flagship():
	# Exact, affordable seven-slot combination from the field guide.
	var shop=profile.depot
	profile.active=2
	profile.owned[2]=true
	profile.credits=21450
	var drop:Dictionary=shop.earn(5,57500.,1)
	check(drop.materials==6 and drop.prints.size()==7,"completed-leg materials and blueprints")
	var rack:=["radiator","ferry","fin","gimbal","ir","survey","core"]
	for unit in rack:
		check(shop.trade(profile,2,unit,"make") and shop.trade(profile,2,unit,"mount"),"field guide "+unit)
	var kit:Dictionary=shop.stats(2,profile.levels[2])
	check(profile.credits==0 and shop.alloy==0,"recipe debited once")
	check(kit.ids.size()==7 and kit.active.size()==3 and kit.error=="","all slots and three sets")
	check(kit.mass==582 and kit.power==54 and kit.heat==46,"physical budgets")
	var b=load("res://career/relay/loadout.gd").new(954)
	b.bay.start(2)
	var pool:Array=b._pool()
	for id:String in b.Data.INTERFACES:
		check(id in pool and b.online(id),"active recipe "+id)
	var t=load("res://menu/tuning.gd")
	var preview=t.pilot(2,profile.levels[2])
	check(is_equal_approx(b.bay.redline(2,b),t.redline(preview)),"dispatch and hangar match")
	check(is_equal_approx(preview.engine.fuel_kg*2.,1580.) and is_equal_approx(b.bay.estimate(2),preview.endurance.metres*.001),"fuel and cruise projection")
	print("VX-09  ",kit.mass," kg  ",kit.power," kW  ",kit.heat," kW  ",kit.active,"   range ",snappedf(b.bay.estimate(2),.1)," km")
	b.bay.wear[2]=.4
	b.bay.tanks[2]=.62
	b.bay.apply(preview)
	check(is_equal_approx(b.bay.estimate(2),preview.endurance.metres*.001),"initial fuel and wear accounted before launch")

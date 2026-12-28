extends SceneTree
## Asset pipeline. Originals live outside res://. The contact sheet uses the
## exported textures and the same ordering as the per-frame ability table.
const KEYS=["nf_focus","nf_pulse","kx_return","kx_limit","vx_cruise","vx_vector"]
func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	var base:=args[0].replace("\\","/")
	var folder:=base+"/artwork/skill-icons"
	DirAccess.make_dir_recursive_absolute(folder+"/1024")
	DirAccess.make_dir_recursive_absolute(base+"/game/systems/skills")
	for i in KEYS.size():
		var key:String=KEYS[i]
		var raw:=Image.load_from_file(folder+"/original/"+key+".png")
		if not raw or raw.get_width()!=raw.get_height() or raw.get_width()<1024:
			push_error("Square source missing: "+key)
			quit(3)
			return
		print(key,"  ",raw.get_size())
		raw.convert(Image.FORMAT_RGB8)
		raw.resize(1024,1024,Image.INTERPOLATE_LANCZOS)
		if raw.save_png(folder+"/1024/"+key+".png")!=OK:
			quit(4)
			return
		raw.resize(256,256,Image.INTERPOLATE_LANCZOS)
		if raw.save_webp(base+"/game/systems/skills/"+key+".webp",true,.935)!=OK:
			quit(5)
			return
	for side in [48,256]:
		var width:int=side+maxi(4,side/22)
		var sheet:=Image.create_empty(width*6+3*(width-side),side+2*(width-side),false,Image.FORMAT_RGB8)
		sheet.fill(Color("060f16"))
		for i in 6:
			var icon:=Image.load_from_file(base+"/game/systems/skills/"+KEYS[i]+".webp")
			icon.convert(Image.FORMAT_RGB8)
			if side<256:icon.resize(side,side,Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(icon,Rect2i(0,0,side,side),Vector2i(width*i+(width-side)*(1 if i<2 else (2 if i<4 else 3)),width-side))
		if sheet.save_png(folder+"/Falcon-skills-%d.png"%side)!=OK:
			quit(6)
			return
	quit(0)

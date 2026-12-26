extends SceneTree
## Rebuild the seamless four-channel material in linear space. This is an offline
## step, independent from the scene and save data. Run with --headless, the game
## project path and --script pointing to this file. Keep CPU noise off the menu.
func _initialize():
	# R rolled metal, G pigment mottling, B micro grain, A deposited dust.
	var maps:Array[PackedByteArray]=[]
	var size_px:=1024
	for c in 4:
		var noise:=FastNoiseLite.new()
		noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH if c!=2 else FastNoiseLite.TYPE_VALUE
		noise.fractal_octaves=3 if c!=2 else 1
		noise.seed=1886+c*97
		noise.frequency=[.018,.078,.75,.007][c]
		var layer:=noise.get_seamless_image(size_px,size_px)
		layer.convert(Image.FORMAT_R8)
		maps.append(layer.get_data())
	var data:=PackedByteArray()
	data.resize(size_px*size_px*4)
	for c in 4:
		var lane:=maps[c]
		for i in lane.size():data[i*4+c]=lane[i]
	var packed:=Image.create_from_data(size_px,size_px,false,Image.FORMAT_RGBA8,data)
	packed.generate_mipmaps()
	var err:=ResourceSaver.save(packed,"res://menu/hangar/alloy.res",ResourceSaver.FLAG_COMPRESS)
	if err!=OK:push_error(error_string(err))
	quit(err)

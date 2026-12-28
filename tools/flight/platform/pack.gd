extends SceneTree
# Run with the same toolchain as the Windows export. Direct paths are used because
# enumerating res:// after mounting a pack is not supported by every engine build.
func _init():
	var args := OS.get_cmdline_user_args()
	var plan = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for file in plan:
		var pack := PCKPacker.new()
		if pack.pck_start(file) != OK:
			printerr("Cannot create ",file)
			quit(1)
			return
		for item in plan[file]:
			if pack.add_file(item[0],item[1]) != OK:
				printerr("Cannot add ",item)
				quit(2)
				return
		if pack.flush() != OK:
			quit(3)
			return
		print("PCK OK ",file,"  ",plan[file].size())
	quit()

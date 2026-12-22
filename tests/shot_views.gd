extends SceneTree
## Screenshots of the field for layout work (not a test):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##     --resolution 1280x720 -s res://tests/shot_views.gd -- out=/tmp/views level=medium
## Saves: match.png (the wrestling camera), menu_*.png (menu orbit), top.png (from above), side views.

func _initialize() -> void:
	await process_frame
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out: String = args.get("out", "/tmp/views")
	root.get_node("HallApi").offline = true
	var gfx: Node = root.get_node("Gfx")
	gfx.level = gfx.NAMES.find(args.get("level", "medium"))
	var arena: Script = load("res://scripts/arena.gd")
	arena.set("show_menu", args.has("menu"))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in int(args.get("wait", "90")):
		await process_frame
	var cam: Camera3D = main.get_node("Camera3D")
	root.get_texture().get_image().save_png(out + "/match.png")
	for k in int(args.get("seq", "0")):          # a few more match frames, 0.25 s apart
		for i in 15:
			await process_frame
		root.get_texture().get_image().save_png(out + "/seq_%02d.png" % k)
	# fixed cameras for an overview (the follow camera is switched off)
	cam.set_process(false)
	var views := {
		"top": [Vector3(0, 140, -10), Vector3(0, 0, -11)],
		"high_back": [Vector3(0, 30, 40), Vector3(0, 0, -30)],
		"left": [Vector3(-60, 8, 10), Vector3(0, 2, -25)],
		"archers_close": [Vector3(-9, 2.6, -14), Vector3(-15.5, 1.2, -21)],
		"wall_close": [Vector3(13, 2.4, -15), Vector3(19, 0.7, -21)],
	}
	if args.has("extra"):
		var p: PackedStringArray = args["extra"].split(",")
		views["extra"] = [Vector3(float(p[0]), float(p[1]), float(p[2])), Vector3(float(p[3]), float(p[4]), float(p[5]))]
	for k in views:
		cam.global_position = views[k][0]
		cam.look_at(views[k][1], Vector3.UP if k != "top" else Vector3.FORWARD)
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png(out + "/" + k + ".png")
	quit()

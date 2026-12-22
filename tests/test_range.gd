extends SceneTree
## One Naadam field: the archery range behind the wrestling ring.
## Run:  godot --headless --fixed-fps 60 -s res://tests/test_range.gd   → prints RANGE OK

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func _initialize() -> void:
	await process_frame
	root.get_node("HallApi").offline = true
	var arena: Script = load("res://scripts/arena.gd")
	arena.set("show_menu", false)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	var field: Node3D = main.get_node("Field")
	var ar: Node3D = field.get_node("ArcheryRange")
	var R: Script = ar.get_script()
	check(ar._archers.size() >= 3, "archers on the line (%d)" % ar._archers.size())
	# the range is behind the ring, the camera side is free, nobody stands in the wrestling circle
	check(R.LANE_Z < -10.0 and R.LANE_Z > -20.0, "the lane is behind the ring")
	check(R.WALL_X - R.LINE_X >= 30.0, "a real distance to the wall (%.0f m)" % (R.WALL_X - R.LINE_X))
	for a in ar._archers:
		check(Vector2(a.pos.x, a.pos.z).length() > 12.0, "archer outside the wrestling area")
	# the grandstand stands behind the range; no rocks inside the grandstand or on the range
	var stands := 0
	for c in field.get_children():
		if c is MeshInstance3D and c.mesh == field._mesh.get("StandSegment"):
			stands += 1
			check(c.position.z < R.LANE_Z - 8.0, "grandstand behind the archery lane (z %.1f)" % c.position.z)
	check(stands >= 6, "grandstand segments: %d" % stands)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/env/scatter.json"))
	var placed := 0
	for r in data.rocks:
		if not field._keep_clear(Vector2(r[0], r[2])):
			placed += 1
	var clear_range := true
	for r in data.rocks:
		var p := Vector2(r[0], r[2])
		if p.x > R.LINE_X - 3 and p.x < R.WALL_X + 3 and absf(p.y - R.LANE_Z) < 5 and not field._keep_clear(p):
			clear_range = false
	check(clear_range, "no rocks on the archery range")
	# let them shoot for a while
	var max_h := 0.0
	var seen_fly := false
	for i in 60 * 40:
		await physics_frame
		for f in ar._flying:
			if f.state == "fly":
				seen_fly = true
				max_h = maxf(max_h, f.xf.origin.y)
				check(f.xf.origin.x > R.LINE_X - 1 and f.xf.origin.x < R.WALL_X + 8, "arrow stays over the range")
	check(ar.shots >= 8, "archers shoot in turns (%d shots in 40 s)" % ar.shots)
	check(seen_fly, "arrows fly")
	check(ar.hits >= 1, "some arrows knock a sur off (%d hits)" % ar.hits)
	check(max_h > 4.0 and max_h < 9.0, "a high arc you can see from the wrestling camera (%.1f m)" % max_h)
	var down := 0
	for s in ar._surs:
		if not s.alive:
			down += 1
			check(s.pos.y >= R.SUR_R - 0.01, "a knocked sur lies on the grass, not under it")
	print("archery range: %d shots, %d hits, highest arrow %.1f m, %d sur down now" % [ar.shots, ar.hits, max_h, down])
	print("RANGE OK" if fails == 0 else "RANGE FAILED (%d)" % fails)
	quit(1 if fails else 0)

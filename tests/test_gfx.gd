extends SceneTree
## Graphics levels: Low builds a lighter field (less grass and crowd, no shadows, no outlines),
## High keeps everything, and nothing leaks from one level into the next.
## Run:  godot --headless --fixed-fps 60 -s res://tests/test_gfx.gd   → prints GFX OK
## Speed:  xvfb-run godot --rendering-method gl_compatibility --rendering-driver opengl3 -s res://tests/test_gfx.gd -- bench

var fails := 0
var bench := false


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func instances(n: Node) -> int:
	var total := 0
	for m in n.find_children("*", "MultiMeshInstance3D", true, false):
		total += (m as MultiMeshInstance3D).multimesh.instance_count
	return total


func outlined(main: Node) -> bool:
	for mi in main.p1.find_children("*", "MeshInstance3D", true, false):
		var mesh_i := mi as MeshInstance3D
		if mesh_i.mesh == null:
			continue
		for i in mesh_i.mesh.get_surface_count():
			var m := mesh_i.get_surface_override_material(i)
			if m and m.next_pass != null:
				return true
	return false


func build(gfx: Node, level: int) -> Node:
	if current_scene:
		current_scene.free()
		current_scene = null
	gfx.level = level
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 8:
		await process_frame
	return main


func _initialize() -> void:
	await process_frame
	bench = "bench" in OS.get_cmdline_user_args()
	root.get_node("HallApi").offline = true
	var gfx: Node = root.get_node("Gfx")
	var counts := []
	var only_low := "low" in OS.get_cmdline_user_args()      # quick bench of Low only
	for level in ([gfx.LOW] if only_low else [gfx.LOW, gfx.MEDIUM, gfx.HIGH, gfx.LOW]):
		var main := await build(gfx, level)
		var field: Node = main.get_node("Field")
		var sun: DirectionalLight3D = main.get_node("Sun")
		var env: Environment = (main.get_node("WorldEnvironment") as WorldEnvironment).environment
		counts.append(instances(field))
		check(sun.shadow_enabled == (level >= gfx.MEDIUM), "shadows only on Medium and High (level %d)" % level)
		check(outlined(main) == (level >= gfx.MEDIUM), "ink outlines only on Medium and High (level %d)" % level)
		check(env.glow_enabled == (level >= gfx.MEDIUM), "glow only on Medium and High (level %d)" % level)
		var sky_light := env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY
		check(sky_light == (level >= gfx.MEDIUM), "sky lighting only on Medium and High (level %d)" % level)
		check(root.scaling_3d_scale <= 1.0 and root.scaling_3d_scale >= 0.5, "3D scale in range")
		if bench:
			await _bench(gfx.NAMES[level])
	if only_low:
		quit(0)
		return
	check(counts[0] < counts[1] and counts[1] < counts[2], "Low < Medium < High field size: %s" % [counts])
	check(counts[3] == counts[0], "Low again builds the same field (nothing left over from High)")
	print("field instances low/medium/high: ", counts.slice(0, 3))
	print("GFX OK" if fails == 0 else "GFX FAILED: %d" % fails)
	quit(0 if fails == 0 else 1)


## Average frame time with the real renderer (software GL under xvfb: slow, but fair between levels).
func _bench(name: String) -> void:
	for i in 20:
		await process_frame
	var t0 := Time.get_ticks_usec()
	var n := 60
	for i in n:
		await process_frame
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	if "shots" in OS.get_cmdline_user_args():
		root.get_texture().get_image().save_png("/tmp/gfx_%s.png" % name)
	print("BENCH %-6s %6.1f ms/frame  %5d draws  %8d triangles  %5.0f MB video memory  3D scale %.2f" % [name, ms, draws, prims, vram, root.scaling_3d_scale])

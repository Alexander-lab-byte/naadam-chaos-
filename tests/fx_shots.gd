extends SceneTree
## Close-up of the effects (dust, grass bits, shock ring, confetti) in the browser renderer.
## Run (needs a window):  godot --rendering-method gl_compatibility -s res://tests/fx_shots.gd -- <out_dir>
var out := "user://shots"

func frames(n: int) -> void:
	for i in n:
		await process_frame

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	root.size = Vector2i(1280, 720)
	await process_frame
	root.get_node("HallApi").offline = true
	var arena: Script = load("res://scripts/arena.gd")
	arena.set("show_menu", false)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.get_node("UI").visible = false
	var cam := Camera3D.new()
	main.add_child(cam)
	var mid: Vector3 = (main.p1.global_position + main.p2.global_position) * 0.5
	cam.look_at_from_position(mid + Vector3(0.0, 1.6, -4.6), mid + Vector3(0, 0.3, 0))
	cam.fov = 50
	cam.current = true
	await frames(15)
	await snap("fx0_close")
	var juice = root.get_node("Juice")
	juice.impact(main.p2.global_position, 1.2)
	await frames(4)
	await snap("fx1_impact")
	await frames(6)
	await snap("fx2_impact_later")
	juice.confetti(main.p1.global_position + Vector3.UP * 1.5)
	await frames(12)
	await snap("fx3_confetti")
	quit()

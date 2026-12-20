extends SceneTree
## Screenshots of every game screen (menu, how to play, match, pause, crowning).
## Run (needs a window, not headless):  godot -s res://tests/audit_shots.gd -- <out_dir>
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
	arena.set("show_menu", true)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(90)
	await snap("01_menu")
	var menu: Node = main.get_node("MainMenu")
	menu.show_panel("how")
	await frames(10)
	await snap("02_how")
	menu.show_panel("main")
	menu.press_button("1 player vs CPU")
	main.p1.is_cpu = true
	await frames(30)
	await snap("03_match_start")
	await frames(240)
	await snap("04_match_mid")
	await frames(240)
	await snap("05_match_later")
	paused = true
	menu.show_panel("pause")
	await frames(5)
	await snap("06_pause")
	menu.resume()
	main.p1.is_cpu = false
	main.p2.is_cpu = true
	while main._round_over:
		await process_frame
	main.scores = {"p1": 2, "p2": 1}
	main._end_round(main.p1, main.p2, "back")
	await frames(150)
	await snap("07_crown")
	quit()

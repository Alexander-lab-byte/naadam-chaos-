extends SceneTree
## Phone controls test on the real main scene: the stick, PUSH, GRAB, pause, REMATCH, MENU,
## two fingers at once, and the notch margins.
## Run:  godot --headless --fixed-fps 60 -s res://tests/test_touch.gd   → prints TOUCH OK

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func touch(i: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = pos
	e.pressed = down
	root.push_input(e, true)      # game coordinates (the headless window is only 64 px)
	await process_frame
	await process_frame


func drag(i: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = pos
	root.push_input(e, true)
	await process_frame
	await process_frame


func load_main(menu: bool) -> Node:
	var arena: Script = load("res://scripts/arena.gd")
	arena.set("show_menu", menu)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(5)
	return main


func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1688, 780)           # a phone on its side (844 x 390 at 2x) = 1558 x 720 game pixels
	await process_frame
	root.get_node("HallApi").offline = true   # never write test champions into the real Hall
	var gfx: Node = root.get_node("Gfx")
	gfx.touch = true                           # a phone
	gfx.touch_forced = true
	gfx.safe_override = Vector4(80, 0, 40, 20) # notch on the left, home bar at the bottom
	var main := await load_main(true)
	var menu: Node = main.get_node("MainMenu")
	var tc: Control = main.get_node("Touch").get_child(0)

	# --- in the menu ---
	check(not tc.visible, "no touch buttons over the main menu")
	check(menu._main_panel.offset_left == 120.0, "menu panel moves out of the notch (40 + 80): %s" % menu._main_panel.offset_left)
	check(menu._footer.text.begins_with("Touch"), "menu footer talks about touch")
	check(menu._two_players.text == "2 players (keyboard)", "2 players needs keys on a touch laptop")
	check(menu._score_chip.position == Vector2(100, 16), "score chip out of the notch: %s" % menu._score_chip.position)

	# --- match ---
	main.start_match(true)
	await frames(5)
	check(tc.visible, "touch buttons show in the match")
	check(main.controls_label.text.begins_with("Left thumb"), "controls strip explains touch")

	var size: Vector2 = tc.get_viewport_rect().size
	var push_pos: Vector2 = tc._buttons.push.pos
	var grab_pos: Vector2 = tc._buttons.grab.pos
	check(push_pos.x < size.x - 40 - 24 and push_pos.x > size.x * 0.6, "PUSH on the right, clear of the right margin")
	check(tc._stick_home.x > 80, "stick clear of the notch")

	# stick: thumb down on the left half, slide right
	var p0: Vector3 = main.p1.global_position
	await touch(0, Vector2(300, 500), true)
	check(tc._stick_finger == 0, "left thumb takes the stick")
	await drag(0, Vector2(300 + 92, 500))
	check(Input.is_action_pressed("p1_right") and Input.get_action_strength("p1_right") > 0.9, "stick right = p1_right")
	check(not Input.is_action_pressed("p1_left"), "not left")
	# a second finger presses PUSH while the stick is held
	await touch(1, push_pos, true)
	check(Input.is_action_pressed("p1_push"), "PUSH pressed with the second finger")
	await frames(1)
	await touch(1, push_pos, false)
	check(not Input.is_action_pressed("p1_push"), "PUSH released")
	check(Input.is_action_pressed("p1_right"), "stick still held while the other finger tapped")
	await frames(40)
	check(main.p1.global_position.distance_to(p0) > 0.4, "red wrestler walks with the stick (%.2f m)" % main.p1.global_position.distance_to(p0))
	# the stick follows a thumb that slides too far
	await drag(0, Vector2(300 + 400, 500))
	check(tc._stick_base.x > 300, "stick base follows the thumb")
	await touch(0, Vector2(700, 500), false)
	check(not Input.is_action_pressed("p1_right") and tc._stick_finger == -1, "thumb up = stop")
	# small moves are ignored (dead zone)
	await touch(0, Vector2(300, 500), true)
	await drag(0, Vector2(310, 500))
	check(not Input.is_action_pressed("p1_right"), "tiny move = no walk")
	await touch(0, Vector2(310, 500), false)

	# GRAB + a direction (technique)
	await touch(0, Vector2(300, 500), true)
	await drag(0, Vector2(300, 500 - 92))
	await touch(1, grab_pos, true)
	check(Input.is_action_pressed("p1_grab") and Input.is_action_pressed("p1_up"), "GRAB + up together")
	await touch(1, grab_pos, false)
	await touch(0, Vector2(300, 408), false)

	# a touch on the right side that misses the buttons does nothing
	await touch(2, Vector2(size.x * 0.75, 120), true)
	check(tc._stick_finger == -1 and not Input.is_action_pressed("p1_push"), "empty right side does nothing")
	await touch(2, Vector2(size.x * 0.75, 120), false)

	# --- pause button ---
	await touch(0, Vector2(300, 500), true)
	await drag(0, Vector2(392, 500))
	await touch(1, tc._buttons.pause.pos, true)
	await frames(2)
	check(paused, "II pauses")
	check(menu.panel_name() == "pause", "pause menu shows")
	await process_frame
	check(not tc.visible, "touch buttons hide under the pause menu")
	check(not Input.is_action_pressed("p1_right") and not Input.is_action_pressed("pause"), "nothing stays pressed while paused")
	await touch(1, tc._buttons.pause.pos, false)
	await touch(0, Vector2(392, 500), false)
	menu.resume()
	await frames(3)
	check(not paused and tc.visible, "resume: buttons back")

	# --- keyboard player on a touch laptop: buttons go away, a touch brings them back ---
	gfx.touch_forced = false
	tc.forced = false
	var k := InputEventKey.new()
	k.keycode = KEY_D
	k.physical_keycode = KEY_D
	k.pressed = true
	Input.parse_input_event(k)
	await frames(3)
	k = k.duplicate()
	k.pressed = false
	Input.parse_input_event(k)
	await frames(2)
	check(not tc.visible, "keys = no touch buttons")
	check(main.controls_label.text.begins_with("RED"), "controls strip back to keys")
	await touch(0, Vector2(300, 500), true)
	await touch(0, Vector2(300, 500), false)
	await frames(2)
	check(tc.visible, "a touch brings the buttons back")
	gfx.touch_forced = true
	tc.forced = true

	# --- end of the match: REMATCH and MENU ---
	main._crown(main.p1, main.p2, "Arslan (Lion)")
	for i in 400:                             # _crown waits 1.2 s (real time) before the end text
		if main.label.text.contains("Bayan Khodood comes back") or main.label.text.contains("rematch"):
			break
		await frames(1)
	await frames(2)
	check(main.match_done, "match done")
	check(main.label.text.contains("REMATCH"), "end text points at the REMATCH button: %s (touch %s)" % [main.label.text.c_escape(), gfx.touch])
	check(tc._active().has("rematch") and not tc._active().has("push"), "REMATCH and MENU instead of PUSH and GRAB")
	check(menu._msg_panel.offset_bottom <= -(64 + 20 + 96) + 1, "result card sits above the REMATCH button: %s" % menu._msg_panel.offset_bottom)
	await touch(0, tc._buttons.rematch.pos, true)
	await frames(8)
	check(current_scene != main and not current_scene.in_menu, "REMATCH starts a new match")
	check(not Input.is_action_pressed("restart"), "restart is not stuck after the reload")
	await touch(0, Vector2(10, 10), false)    # the finger lifts on the new scene
	main = current_scene
	tc = main.get_node("Touch").get_child(0)
	main.match_done = true
	await frames(2)
	var menu_pos: Vector2 = tc._buttons.menu.pos
	await touch(0, menu_pos, true)
	await frames(8)
	check(current_scene.in_menu, "MENU goes back to the main menu")
	await touch(0, menu_pos, false)

	# --- phone (touch only): no 2-player button, bigger buttons, the menu still fits ---
	gfx.phone = true
	current_scene.back_to_menu()
	await frames(8)
	menu = current_scene.get_node("MainMenu")
	check(not menu._two_players.visible and not menu._name_boxes[1].get_parent().visible, "phone: no 2-player game")
	var first: Button = menu._first_button(menu._panels.main)
	check(first.size.y >= 54, "phone: thumb-size buttons (%s)" % first.size.y)
	var bottom: float = menu._main_panel.get_global_rect().end.y
	check(bottom <= 720 - 20 + 1, "phone: menu fits on the screen (bottom %s)" % bottom)
	menu.show_panel("how")
	await process_frame
	var how_rect: Rect2 = menu._panels.how.get_child(0).get_child(0).get_global_rect()
	check(how_rect.position.y >= 0 and how_rect.end.y <= 720, "phone: how-to-play fits (%s)" % how_rect)
	menu.show_panel("main")
	gfx.phone = false

	# --- the drawing code runs without errors ---
	current_scene.start_match(true)
	await frames(5)
	tc = current_scene.get_node("Touch").get_child(0)
	tc.queue_redraw()
	await process_frame

	print("TOUCH OK" if fails == 0 else "TOUCH FAILED (%d)" % fails)
	quit(1 if fails else 0)

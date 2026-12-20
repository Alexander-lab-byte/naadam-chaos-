extends SceneTree
## Main menu + pause test on the real main scene.
## Run:  godot --headless --fixed-fps 60 -s res://tests/test_menu.gd   → prints MENU OK

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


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
	root.get_node("HallApi").offline = true   # never write test champions into the real Hall
	var main := await load_main(true)

	# --- menu state ---
	check(main.in_menu, "starts in the menu")
	check(main.p1.is_out and main.p2.is_out, "wrestlers frozen in the menu")
	check(main.get_node("Camera3D").orbit, "camera circles in the menu")
	check(not main.get_node("UI").visible, "game HUD hidden in the menu")
	var x0: float = main.p1.global_position.x
	Input.action_press("p1_right")
	await frames(40)
	Input.action_release("p1_right")
	check(absf(main.p1.global_position.x - x0) < 0.2, "P1 keys do nothing in the menu (typing a name)")

	# --- names ---
	main.get_script().set("names", {"p1": "BAT", "p2": ""})
	check(main._name(main.p1) == "BAT", "P1 uses the typed name")
	check(main._name(main.p2) == "Player 2", "empty name = Player 2")

	# --- start vs CPU ---
	main.start_match(true)
	await frames(5)
	check(not main.in_menu, "match started")
	check(main.p2.is_cpu, "P2 is the computer")
	check(main._name(main.p2) == "CPU", "computer is called CPU")
	check(not main.p1.is_out and not main.p2.is_out, "wrestlers can move")
	check(not main.get_node("Camera3D").orbit, "camera follows the wrestlers again")
	check(main.get_node("UI").visible, "HUD back")

	# --- menu UI: pause ---
	var menu: Node = main.get_node("MainMenu")
	Input.action_press("pause")
	await process_frame
	await process_frame
	Input.action_release("pause")
	check(paused, "Esc pauses the game")
	check(menu.panel_name() == "pause", "pause panel shows")
	menu.resume()
	await process_frame
	check(not paused, "resume unpauses")

	# --- pause really stops the bout: a round that ended must not restart behind the menu ---
	main._end_round(main.p1, main.p2, "back")
	check(main._round_over, "round is over after a fall")
	paused = true
	menu.show_panel("pause")
	await create_timer(3.5).timeout       # longer than the 2.6 s between rounds
	check(main._round_over, "next round waits while paused")
	menu.resume()
	await create_timer(3.0).timeout
	check(not main._round_over, "next round starts after resume")
	main.scores = {"p1": 0, "p2": 0}

	# --- HUD is in the felt theme ---
	check(not main.get_node("UI/Score").visible, "old white score label replaced by the felt chip")
	check(menu._score_names[0].text == "BAT", "score chip shows the red name")

	# --- match report for the backend (POST /api/matches): rounds agree with the score ---
	main.rounds_log = [{"winner": "p1", "how": "back", "mekh": "achikh", "sec": 12},
			{"winner": "p2", "how": "knee", "mekh": "", "sec": 8},
			{"winner": "p1", "how": "elbow", "mekh": "", "sec": 9},
			{"winner": "p1", "how": "back", "mekh": "khul_avakh", "sec": 15}]
	main.scores = {"p1": 3, "p2": 1}
	var rep: Dictionary = main.match_report(main.p1, main.p2, "Arslan (Lion)")
	check(rep.event == "bokh" and rep.title == "Arslan (Lion)", "report: event and title")
	check(rep.winner.name == "BAT" and rep.winner.score == 3 and rep.loser.score == 1, "report: both sides with scores")
	check(rep.rounds.size() == 4 and rep.rounds[1].winner == "loser" and rep.rounds[0].mekh == "achikh",
			"report: rounds told from the champion's side")
	var won := 0
	for r in rep.rounds:
		won += 1 if r.winner == "winner" else 0
	check(won == rep.winner.score and rep.rounds.size() - won == rep.loser.score, "report: rounds match the score (server checks this)")

	# --- crowning announces the champion (the title is saved by HallApi -> Express + MongoDB) ---
	var got := []
	main.match_over.connect(func(n, t): got.append(n))
	main._crown(main.p1, main.p2, "Arslan (Lion), Leg-Thief")
	await frames(90)                      # _crown waits 1.2 s before the loser struts
	check(got == ["BAT"], "match_over fires with the champion's name")
	check(main.match_done, "match is marked done")
	check(main.label.text.contains("Hall of Titles is offline"), "save result shown (offline in tests)")

	# --- R right after the crowning, while the title is still saving: no crash ---
	main.match_done = false
	main._save_title(main.p1, main.p2, "Arslan (Lion)")
	main.restart_match()
	await frames(8)
	check(current_scene != main and not current_scene.in_menu, "R / Restart skips the menu")

	# --- back to menu ---
	current_scene.back_to_menu()
	await frames(8)
	check(current_scene.in_menu, "Main menu button returns to the menu")
	check(not paused, "menu is not paused")

	# --- menu buttons ---
	menu = current_scene.get_node("MainMenu")
	check(menu.panel_name() == "main", "main panel shows")
	menu.show_panel("how")
	check(menu.panel_name() == "how", "how-to-play panel opens")
	menu.show_panel("main")
	# Enter in the BLUE name box = a friend is playing = 2 players
	menu._name_boxes[1].text = "DORJ"
	menu._name_boxes[1].text_submitted.emit("DORJ")
	await frames(5)
	check(not current_scene.in_menu and not current_scene.p2.is_cpu, "Enter in the blue name box starts 2 players")
	current_scene.back_to_menu()
	await frames(8)
	menu = current_scene.get_node("MainMenu")
	menu.press_button("2 players")
	await frames(5)
	check(not current_scene.in_menu and not current_scene.p2.is_cpu, "2 PLAYERS starts a human vs human match")

	# --- player names: invisible characters and long names (security list items 2 + 20) ---
	check(menu._clean("an\u200bar") == "ANAR", "zero-width space removed from name")
	check(menu._clean("\u202ebat  \n x") == "BAT X", "RTL override, newline, double space removed")
	check(menu._clean("A".repeat(52)).length() == 12, "52-char name cut to 12")

	print("MENU OK" if fails == 0 else "MENU FAILED (%d)" % fails)
	quit(1 if fails else 0)

extends SceneTree
## Anti-spam test: moves have cooldowns, mashing is punished, the CPU obeys the same rules.
## Run:  godot --headless --fixed-fps 60 -s res://tests/test_cooldowns.gd   → prints COOLDOWNS OK

var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func place(p1: RigidBody3D, p2: RigidBody3D, gap: float) -> void:
	for p in [p1, p2]:
		p.reset_state()
		p._mekh_cd = 0.0
		p.linear_velocity = Vector3.ZERO
		p.angular_velocity = Vector3.ZERO
	p1.global_transform = Transform3D(Basis.IDENTITY, Vector3(-gap / 2.0, 1, 0))
	p2.global_transform = Transform3D(Basis.IDENTITY, Vector3(gap / 2.0, 1, 0))


func _initialize() -> void:
	await process_frame
	root.get_node("HallApi").offline = true
	var arena: Script = load("res://scripts/arena.gd")
	arena.set("show_menu", false)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(10)
	var p1: RigidBody3D = main.p1
	var p2: RigidBody3D = main.p2
	p1.is_cpu = false
	p2.is_cpu = false
	main.set_physics_process(false)    # no round ends or zasuul resets during the checks

	# --- push: one push, then the cooldown blocks the next ---
	place(p1, p2, 1.2)
	await frames(2)
	check(p1.push_ready() == 1.0, "push starts ready")
	p1._on_push()
	var landed: int = p1.stats.pushes_landed
	check(landed == 1, "first push lands")
	check(p1.push_ready() < 0.1, "push is not ready right after pushing")
	p1._on_push()
	check(p1.stats.pushes_landed == landed, "second push right away does nothing")

	# --- mashing push = TOO EAGER ---
	var cd_before: float = p1._cooldown
	p1._on_push()
	p1._on_push()
	check(p1.stats.mashes == 1, "3 presses while not ready = too eager")
	check(p1._cooldown > cd_before + 0.3, "too eager makes push wait longer")
	await frames(int(60 * 1.8))
	check(p1.push_ready() == 1.0, "push comes back after its cooldown")

	# --- grab at the air costs time ---
	place(p1, p2, 6.0)
	await frames(2)
	p1._on_grab(Vector3.ZERO)
	check(not p1.gripping, "grab from far away misses")
	check(p1.grab_ready() < 0.1, "a whiff puts GRAB on cooldown")

	# --- a new grip must settle before a technique ---
	await frames(60)
	var cd_left: float = p1._grab_cd
	place(p1, p2, 1.1)
	p1._grab_cd = cd_left
	await frames(2)
	p1._on_grab(Vector3.ZERO)
	check(p1.gripping, "grab when close takes a grip")
	p1._on_grab(Vector3(1, 0, 0))
	check(p1.pending.is_empty(), "no technique in the same instant as the grip")
	await frames(int(60 * 0.6))
	if p1.gripping:
		p1._on_grab(Vector3(1, 0, 0))
		check(not p1.pending.is_empty(), "after the grip settles, GRAB + direction starts a technique")
	await frames(90)

	# --- counter mashing: a wrestler on cooldown can't counter ---
	place(p1, p2, 1.1)
	await frames(2)
	p2._grab_cd = 0.6                  # p2 has been mashing GRAB
	p1.start_mekh("mushgikh", 1.0)
	var counters: int = p2.stats.counters
	p2._on_grab(Vector3.ZERO)
	check(p2.stats.counters == counters, "a masher on cooldown can't counter")
	await frames(120)

	# --- the CPU obeys the cooldowns: never too eager in a CPU vs CPU bout ---
	main.set_physics_process(true)
	main.get_tree().reload_current_scene()
	await frames(5)
	var m2: Node = current_scene
	m2.p1.is_cpu = true
	m2.p2.is_cpu = true
	await frames(60 * 40)
	check(m2.p1.stats.mashes == 0 and m2.p2.stats.mashes == 0, "the CPU never mashes")

	print("COOLDOWNS OK" if fails == 0 else "COOLDOWNS: %d failed" % fails)
	quit(1 if fails else 0)

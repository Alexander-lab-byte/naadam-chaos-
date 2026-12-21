extends Node3D
## Bökh (wrestling) round logic.
## REAL bökh rule: you lose when your KNEE, ELBOW or BACK touches the ground.
## Your PALMS may touch it - press PUSH while tipping over to do a "palm save".
## Like real bökh there is NO ring and no ring-out: leaving the area never loses.
## If the wrestlers drift too far, the zasuul brings them back to the middle
## (a soft push back, and a quick reset if they wander far away).
##
## At the end of the match the loser is crowned BAYAN KHODOOD ("full stomach"),
## like the last horse at Naadam: celebrated, arrogant, and blessed for next time.

@export var field_radius := 7.5          ## soft edge: beyond this the wrestlers are pushed back
@export var edge_push := 30.0             ## how strongly the edge pushes back
@export var reset_radius := 11.0         ## this far out = zasuul stops the bout and brings them back
@export var touch_time := 0.12           ## a touch must last this long (seconds) - filters glitches
@export var points_to_win := 3
@export var full_stomach_mass := 1.35    ## Bayan Khodood blessing: heavier = harder to push

@onready var p1: RigidBody3D = $Player1
@onready var p2: RigidBody3D = $Player2
@onready var label: Label = $UI/Message
@onready var score_label: Label = $UI/Score
@onready var controls_label: Label = $UI/Controls

## Survives pressing R: is Player 2 the computer?
static var p2_cpu := false

## Survives a scene reload: show the main menu when the scene starts?
## R (rematch) turns it off, "Main menu" in the pause menu turns it on.
static var show_menu := true

## Names typed in the main menu ("" = Player 1 / Player 2).
static var names := {"p1": "", "p2": ""}

signal match_over(winner_name: String, title: String)

## Survives pressing R (scene reload): who got the "full stomach" blessing.
static var blessed_player := ""

var scores := {"p1": 0, "p2": 0}
var last_loss_reason := ""               ## for tests / UI: "knee", "elbow", "back"
var zasuul_resets := 0                   ## for tests: how often the zasuul brought them back
var _reset_cooldown := 0.0
var _touch_timer := {"p1": 0.0, "p2": 0.0}
var _round_over := false
var _start := {}
var in_menu := false                     ## main menu is showing: wrestlers dance, no bout
var match_done := false                  ## someone won the match (crowning is showing)
var rounds_log: Array = []               ## every round of this match: who won, how, which мэх, seconds
var champion_name := ""                  ## after the match: the human winner (H opens his Hall page)
var _round_t0 := 0                       ## when the current round started (ms)
var _match_t0 := 0                       ## when the match started (ms)


func _ready() -> void:
	Gfx.apply(self)
	var touch_layer := CanvasLayer.new()       # on-screen controls for phones (under the menus: layer 10)
	touch_layer.layer = 5
	touch_layer.name = "Touch"
	var tc := preload("res://scripts/touch_controls.gd").new()
	tc.arena = self
	tc.menu = $MainMenu
	touch_layer.add_child(tc)
	add_child(touch_layer)
	_round_t0 = Time.get_ticks_msec()
	_match_t0 = _round_t0
	_start[p1] = p1.global_transform
	_start[p2] = p2.global_transform
	p2.is_cpu = p2_cpu
	_update_score()
	_update_controls()
	for p in [p1, p2]:
		p.anim.play_ready()                  # slap the thighs: ready!
		p.mekh_done.connect(_on_mekh)
	if blessed_player != "":
		var p := p1 if blessed_player == "p1" else p2
		p.mass *= full_stomach_mass
		p.get_node("Visual/Body").scale = Vector3(1.3, 1.0, 1.3)   # visibly round belly (placeholder)
		p.anim.set_full_stomach(1.0)                               # round belly (Blender model)
		Juice.squash(p.anim, -0.25, 0.6)   # puffs up: full stomach!
		_show("%s has a FULL STOMACH (heavier)!  BÖKH!" % _name(p), 3.0)
		blessed_player = ""
	elif show_menu:
		enter_menu()
	else:
		_show("BÖKH! Knee, elbow or back on the grass = you lose. Palms are OK!", 3.0)


## Main menu over the live field: both wrestlers do the eagle dance, camera circles.
func enter_menu() -> void:
	in_menu = true
	for p in [p1, p2]:
		p.is_out = true
		p.keep_upright = true
		p.anim.play_win()
	$UI.visible = false
	$Camera3D.orbit = true


## Called by the menu buttons.
func start_match(vs_cpu: bool) -> void:
	p2_cpu = vs_cpu
	p2.is_cpu = vs_cpu
	show_menu = false
	in_menu = false
	scores = {"p1": 0, "p2": 0}
	rounds_log.clear()
	_match_t0 = Time.get_ticks_msec()
	$UI.visible = true
	$Camera3D.orbit = false
	_update_score()
	_update_controls()
	_reset_round()
	_show("BÖKH! Knee, elbow or back on the grass = you lose. Palms are OK!", 3.0)


## R / pause menu "Restart": new match, same players, no menu.
func restart_match() -> void:
	show_menu = false
	get_tree().paused = false
	get_tree().reload_current_scene()


## Pause menu "Main menu".
func back_to_menu() -> void:
	show_menu = true
	blessed_player = ""
	get_tree().paused = false
	get_tree().reload_current_scene()


func _physics_process(delta: float) -> void:
	if in_menu:
		return
	# H / T only after the match: on the website T leaves the page, so it must
	# never end a match by accident. (Both are also in the pause menu.)
	if match_done and Input.is_action_just_pressed("open_hall"):
		HallApi.open_hall(champion_name)
	if match_done and Input.is_action_just_pressed("open_archery"):
		HallApi.open_archery()
	if Input.is_action_just_pressed("restart"):
		restart_match()
		return
	if Input.is_action_just_pressed("toggle_cpu"):
		p2_cpu = not p2_cpu
		p2.is_cpu = p2_cpu
		_update_controls()
		_show("Player 2 is now %s" % ("the COMPUTER" if p2_cpu else "a HUMAN"), 1.5)
	if _round_over:
		return
	_reset_cooldown = maxf(_reset_cooldown - delta, 0.0)
	for p in [p1, p2]:
		if _keep_on_field(p):
			return
	for p in [p1, p2]:
		var reason := _loss_reason(p, delta)
		if reason != "":
			var winner: RigidBody3D = p2 if p == p1 else p1
			_end_round(winner, p, reason)
			return


func _loss_reason(p: RigidBody3D, delta: float) -> String:
	var part: String = p.ground_touch()
	if part == "":
		_touch_timer[p.player_id] = 0.0
		return ""
	_touch_timer[p.player_id] += delta
	return part if _touch_timer[p.player_id] >= touch_time else ""


## Real bökh has no ring. Instead: soft push back toward the middle, and if a wrestler
## wanders far (or falls off the world) the zasuul stops the bout and brings both back.
## Returns true if it reset the wrestlers this frame.
func _keep_on_field(p: RigidBody3D) -> bool:
	if p.is_thrown:
		return false
	var flat := Vector3(p.global_position.x, 0.0, p.global_position.z)
	var d := flat.length()
	if d > field_radius:
		p.apply_central_force(-flat.normalized() * edge_push * (d - field_radius))
	if (d > reset_radius or p.global_position.y < -2.0) and _reset_cooldown <= 0.0:
		_zasuul_reset()
		return true
	return false


func _zasuul_reset() -> void:
	zasuul_resets += 1
	_reset_cooldown = 1.0
	for p in [p1, p2]:
		p.reset_state()
		p.global_transform = _start[p]
		p.linear_velocity = Vector3.ZERO
		p.angular_velocity = Vector3.ZERO
		p.anim.reset()
		_touch_timer[p.player_id] = 0.0
	_show("ZASUUL: back to the middle!", 1.5)


func _end_round(winner: RigidBody3D, loser: RigidBody3D, reason: String) -> void:
	_round_over = true
	last_loss_reason = reason
	loser.is_out = true
	winner.is_out = true  # freeze both until next round
	scores[winner.player_id] += 1
	_update_score()
	winner.keep_upright = true
	winner.anim.play_win()
	loser.anim.play_lose()
	Juice.impact(loser.global_position, 1.0)
	Juice.confetti(winner.global_position + Vector3.UP * 1.5)
	Juice.shake(0.35, 0.4)
	get_tree().call_group("field", "cheer", 1.0)

	var what := {
		"knee": "KNEE touched the grass!",
		"elbow": "ELBOW touched the grass!",
		"back": "landed on the BACK!",
	}
	# was it a technique (мэх)? A throw that landed in the last 2.5 s counts.
	var mekh_id := ""
	var tb: Dictionary = loser.thrown_by
	if not tb.is_empty() and tb.by == winner and Time.get_ticks_msec() - int(tb.time) < 2500:
		mekh_id = tb.id
	var title := TitleForge.forge(scores[winner.player_id], winner.stats, mekh_id)
	rounds_log.append({"winner": winner.player_id, "how": reason, "mekh": mekh_id,
			"sec": int((Time.get_ticks_msec() - _round_t0) / 1000.0)})
	Juice.pop_text(reason.to_upper() + "!", loser.global_position + Vector3.UP * 1.5, Color.ORANGE_RED)
	if mekh_id != "":
		what[reason] = "%s - thrown with %s (%s)" % [what[reason], Mekh.TABLE[mekh_id].mn, mekh_id.capitalize()]

	if scores[winner.player_id] >= points_to_win:
		# match champion gets the real tournament-winner title: Arslan (Lion)
		_crown(winner, loser, TitleForge.forge(4, winner.stats, mekh_id))
		return
	_show("%s's %s\nZasuul: \"%s, %s!\"" % [_name(loser), what[reason], _name(winner), title], 2.6)
	await _wait(2.6)
	_reset_round()


## Match over: winner does the eagle dance, loser becomes Bayan Khodood.
func _crown(winner: RigidBody3D, loser: RigidBody3D, title: String) -> void:
	match_done = true
	_show("%s is %s!\n... and %s is BAYAN KHODOOD (\"full stomach\") - next year's champion!" \
			% [_name(winner), title.to_upper(), _name(loser)], 0.0)
	await _wait(1.2)
	# loser stands up proudly NEXT to the winner, like the last horse at Naadam
	loser.global_transform = Transform3D(Basis.IDENTITY, winner.global_position + Vector3(1.6, 0.2, 0.4))
	loser.linear_velocity = Vector3.ZERO
	loser.angular_velocity = Vector3.ZERO
	loser.keep_upright = true
	loser.anim.reset()
	loser.anim.play_strut()
	Juice.pop_text("BAYAN KHODOOD!", loser.global_position + Vector3.UP * 1.8, Color.GOLD, 80)
	Juice.confetti(loser.global_position + Vector3.UP * 1.5, 20)
	blessed_player = loser.player_id
	match_over.emit(_name(winner), title)
	if Gfx.touch:
		label.text += "\nREMATCH: Bayan Khodood comes back with a full stomach"
	else:
		label.text += "\nR = rematch (Bayan Khodood gets a full stomach)  ·  H = Hall of Titles  ·  Esc = menu"
	_save_title(winner, loser, title)


## Sends the whole match to the backend (Express + MongoDB): the server saves
## the match, the champion's title and rank, both records and the live stats.
func _save_title(winner: RigidBody3D, loser: RigidBody3D, title: String) -> void:
	champion_name = "" if winner.is_cpu else _name(winner)
	label.text += "\n" + SAVING
	# connect before the request: it can fail right away
	HallApi.saved.connect(_on_hall_saved.bind(_name(winner), winner.is_cpu))
	HallApi.failed.connect(_on_hall_failed)
	HallApi.report_match(match_report(winner, loser, title))


const SAVING := "Saving to the Hall of Titles..."


## The match report for POST /api/matches. Rounds say "winner"/"loser" from the
## champion's side, so the server can check them against the score.
func match_report(winner: RigidBody3D, loser: RigidBody3D, title: String) -> Dictionary:
	var rounds := []
	for r in rounds_log:
		rounds.append({"winner": "winner" if r.winner == winner.player_id else "loser",
				"how": r.how, "mekh": r.mekh, "sec": r.sec})
	return {
		"event": "bokh",
		"mode": "cpu" if (p1.is_cpu or p2.is_cpu) else "2p",
		"seconds": int((Time.get_ticks_msec() - _match_t0) / 1000.0),
		"title": title,
		"winner": _side(winner),
		"loser": _side(loser),
		"rounds": rounds,
	}


func _side(p: RigidBody3D) -> Dictionary:
	return {"name": _name(p), "score": int(scores[p.player_id]), "cpu": p.is_cpu,
			"palm_saves": int(p.stats.palm_saves), "pushes": int(p.stats.pushes_landed)}


func _on_hall_saved(champion: Dictionary, who: String, cpu_won: bool) -> void:
	_hall_done()
	var msg := "Match saved in the Naadam stats (computer wins don't enter the Hall of Titles)."
	if not cpu_won and not champion.is_empty():
		var rank = champion.get("rank", {})
		if not rank is Dictionary:
			rank = {}
		var wins := int(champion.get("wins", 1))
		msg = "Saved in the Hall of Titles! %s is %s, %d win%s." % [who,
				String(rank.get("label", "")).to_upper(), wins, "" if wins == 1 else "s"]
		var nxt = rank.get("next")
		if nxt is Dictionary:
			var need := int(nxt.get("winsNeeded", 0))
			msg += " %d more win%s to %s." % [need, "" if need == 1 else "s", String(nxt.get("label", ""))]
	label.text = label.text.replace(SAVING, msg)


func _on_hall_failed(_reason: String) -> void:
	_hall_done()
	label.text = label.text.replace(SAVING, "Hall of Titles is offline right now.")


func _hall_done() -> void:
	for c in HallApi.saved.get_connections():
		if c.callable.get_object() == self:
			HallApi.saved.disconnect(c.callable)
	if HallApi.failed.is_connected(_on_hall_failed):
		HallApi.failed.disconnect(_on_hall_failed)


## A timer that stops while the game is paused (get_tree().create_timer does not).
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _reset_round() -> void:
	for p in [p1, p2]:
		p.reset_state()
		p.global_transform = _start[p]
		p.linear_velocity = Vector3.ZERO
		p.angular_velocity = Vector3.ZERO
		p.anim.reset()
		p.anim.play_ready()
		_touch_timer[p.player_id] = 0.0
	_round_over = false
	_round_t0 = Time.get_ticks_msec()
	_show("FIGHT!", 1.0)


func _on_mekh(_attacker: RigidBody3D, _victim: RigidBody3D, _id: String, result: String) -> void:
	get_tree().call_group("field", "cheer", 0.8 if result != "fail" else 0.4)


func _name(p: RigidBody3D) -> String:
	if p.player_id == "p2" and p2_cpu:
		return "CPU"
	var n: String = names.get(p.player_id, "")
	if n != "":
		return n
	return "Player 1" if p.player_id == "p1" else "Player 2"


func _update_controls() -> void:
	if Gfx.touch:
		controls_label.text = "Left thumb: move  ·  GRAB + a direction = technique  ·  II = pause"
		return
	var p2_text := "computer (C = let a friend play)" if p2_cpu else "arrows move · ENTER push · RIGHT SHIFT grab"
	controls_label.text = "RED: WASD move · SPACE push · LEFT SHIFT grab      BLUE: %s      Esc: pause" % p2_text


func _update_score() -> void:
	score_label.text = "%s (red): %d    %s (blue): %d" % [_name(p1), scores.p1, _name(p2), scores.p2]


func _show(text: String, seconds: float) -> void:
	label.text = text
	Juice.pop(label)
	if seconds > 0.0:
		await _wait(seconds)
		if label.text == text:
			label.text = ""

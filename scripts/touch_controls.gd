extends Control
## On-screen controls for phones and tablets.
##   left thumb:  a stick that appears where you touch (move)
##   right thumb: PUSH and GRAB (GRAB + a stick direction = a technique, like on the keyboard)
##   top right:   II = pause menu
##   after a match: REMATCH and MENU
## They send the same input actions as the keyboard (p1_up ... p1_grab, pause, restart),
## so the wrestler code does not know the difference.
## Shown on touch screens during a match; hidden again when someone plays with keys.
## Test on a computer: /bokh/?touch=1

const RED := Color("e0303b")
const GOLD := Color("ffb400")
const INK := Color("fff3de")
const NIGHT := Color("160c08")
const FONT := preload("res://assets/fonts/AlegreyaSans-Bold.ttf")

const STICK_R := 92.0      ## how far the knob moves from the middle (logical px)
const KNOB_R := 44.0
const DEAD := 0.18

var arena: Node
var menu: Node             ## main_menu.gd: shows the pause menu
var touch_mode := false
var forced := false

var _stick_finger := -1
var _stick_base := Vector2.ZERO
var _stick_home := Vector2.ZERO
var _stick := Vector2.ZERO
var _fingers := {}         ## finger index -> button id
var _held := {}            ## button id -> true while pressed
var _buttons := {}
var _sent := {}            ## action -> strength we pressed it with


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS    # so it can hide itself while the game is paused
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	forced = Gfx.touch_forced
	touch_mode = Gfx.touch
	visible = false
	get_viewport().size_changed.connect(_layout)
	_layout()


func _exit_tree() -> void:
	_release_all()      # REMATCH reloads the scene: no button may stay pressed


func _layout() -> void:
	var m: Vector4 = Gfx.safe_margins()       # notch and rounded corners: left, top, right, bottom
	var s := get_viewport_rect().size
	var r := s.x - m.z - 24.0
	var b := s.y - m.w - 24.0
	_stick_home = Vector2(m.x + 24.0 + STICK_R + 40.0, b - STICK_R - 30.0)
	_buttons = {
		"push": {"pos": Vector2(r - 92, b - 118), "r": 80.0, "text": "PUSH", "color": RED, "action": "p1_push"},
		"grab": {"pos": Vector2(r - 262, b - 66), "r": 68.0, "text": "GRAB", "color": GOLD, "action": "p1_grab"},
		"pause": {"pos": Vector2(r - 26, m.y + 58), "r": 36.0, "text": "II", "color": INK, "action": "pause"},
		"rematch": {"pos": Vector2(s.x / 2 - 130, b - 50), "size": Vector2(230, 76), "text": "REMATCH", "color": RED, "action": "restart"},
		"menu": {"pos": Vector2(s.x / 2 + 130, b - 50), "size": Vector2(190, 76), "text": "MENU", "color": INK, "call": "back_to_menu"},
	}
	queue_redraw()


## Which buttons can be pressed right now.
func _active() -> Array:
	if arena.match_done:
		return ["rematch", "menu", "pause"]
	return ["push", "grab", "pause"]


func _process(_delta: float) -> void:
	var show: bool = touch_mode and not arena.in_menu and not get_tree().paused
	if visible != show:
		visible = show
		if not show:
			_release_all()
		menu.touch_changed()
	if visible:
		queue_redraw()


func _input(event: InputEvent) -> void:
	var keys: bool = (event is InputEventKey or event is InputEventJoypadButton) and event.pressed
	if keys and touch_mode and not forced and not arena.in_menu:
		touch_mode = false                    # someone plays with the keyboard or a gamepad
		Gfx.touch = false
		menu.touch_changed()
		return
	if event is InputEventScreenTouch:
		if not touch_mode:
			touch_mode = true
			Gfx.touch = true
			menu.touch_changed()
		if not visible:
			return
		if event.pressed:
			var id := _hit(event.position)
			if id != "":
				_fingers[event.index] = id
				_press(id, true)
				get_viewport().set_input_as_handled()
			elif _stick_finger == -1 and not arena.match_done and event.position.x < get_viewport_rect().size.x * 0.5:
				_stick_finger = event.index
				_stick_base = event.position
				_set_stick(Vector2.ZERO)
				get_viewport().set_input_as_handled()
		else:
			if event.index == _stick_finger:
				_stick_finger = -1
				_set_stick(Vector2.ZERO)
			elif _fingers.has(event.index):
				_press(_fingers[event.index], false)
				_fingers.erase(event.index)
	elif event is InputEventScreenDrag and visible and event.index == _stick_finger:
		var d: Vector2 = event.position - _stick_base
		if d.length() > STICK_R:              # the stick follows a thumb that slides far
			_stick_base = event.position - d.normalized() * STICK_R
			d = d.normalized() * STICK_R
		_set_stick(d / STICK_R)
		get_viewport().set_input_as_handled()


func _hit(p: Vector2) -> String:
	for id in _active():
		var bt: Dictionary = _buttons[id]
		if bt.has("size"):
			if Rect2(bt.pos - bt.size / 2 - Vector2(10, 10), bt.size + Vector2(20, 20)).has_point(p):
				return id
		elif p.distance_to(bt.pos) <= bt.r + 14.0:    # a little bigger than drawn: easier with thumbs
			return id
	return ""


func _press(id: String, down: bool) -> void:
	_held[id] = down
	var bt: Dictionary = _buttons[id]
	if bt.has("call"):
		if down:
			arena.call_deferred(bt.call)
		return
	_action(bt.action, 1.0 if down else 0.0)


func _set_stick(v: Vector2) -> void:
	_stick = v
	var u := v if v.length() > DEAD else Vector2.ZERO
	_action("p1_left", maxf(0.0, -u.x))
	_action("p1_right", maxf(0.0, u.x))
	_action("p1_up", maxf(0.0, -u.y))
	_action("p1_down", maxf(0.0, u.y))


## Same as a key or gamepad: the game reads normal input actions.
func _action(action: String, strength: float) -> void:
	if is_equal_approx(_sent.get(action, 0.0), strength):
		return
	if strength > 0.0:
		Input.action_press(action, strength)
		_sent[action] = strength
	else:
		Input.action_release(action)
		_sent.erase(action)


func _release_all() -> void:
	_fingers.clear()
	_held.clear()
	_stick_finger = -1
	_stick = Vector2.ZERO
	for a in _sent.keys():
		_action(a, 0.0)


func _draw() -> void:
	if not visible:
		return
	if not arena.match_done:
		var base := _stick_base if _stick_finger >= 0 else _stick_home
		var on := _stick_finger >= 0
		draw_circle(base, STICK_R + 10.0, Color(NIGHT, 0.32))
		draw_arc(base, STICK_R + 10.0, 0.0, TAU, 56, Color(INK, 0.55 if on else 0.35), 3.0, true)
		draw_circle(base + _stick * STICK_R, KNOB_R, Color(INK, 0.8 if on else 0.4))
	for id in _active():
		var bt: Dictionary = _buttons[id]
		var down: bool = _held.get(id, false)
		var col: Color = bt.color
		var fs := 26 if id != "pause" else 24
		if bt.has("size"):
			var rect := Rect2(bt.pos - bt.size / 2, bt.size)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(col, 0.95 if down else 0.85) if id == "rematch" else Color(NIGHT, 0.85)
			sb.border_color = col
			sb.set_border_width_all(3)
			sb.set_corner_radius_all(14)
			draw_style_box(sb, rect)
		else:
			draw_circle(bt.pos, bt.r, Color(col, 0.85 if down else 0.5) if id != "pause" else Color(NIGHT, 0.7))
			draw_arc(bt.pos, bt.r, 0.0, TAU, 48, Color(col, 1.0), 3.0, true)
		var text: String = bt.text
		var ts := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var tc := NIGHT if (id == "grab" and down) else INK
		draw_string(FONT, bt.pos + Vector2(-ts.x / 2, ts.y * 0.32), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)

extends CanvasLayer
## MAIN MENU + PAUSE MENU, drawn on top of the live Naadam field.
## The UI is built in code (like field_builder.gd), so main.tscn only needs this one node.
##
## Panels: "main", "how" (how to play), "pause", "" (hidden = playing).
## HALL OF TITLES and ARCHERY open the web pages (Express + MongoDB hall, 3D archery) through HallApi.
## Works with mouse, keyboard (arrows + Enter) and gamepad (stick + A).

const RED := Color("c4272f")             # Mongolian flag red
const BLUE := Color("0066b3")            # Mongolian flag blue
const GOLD := Color("f2b632")
const INK := Color(0.05, 0.07, 0.14, 0.86)
const PAPER := Color("fff4e0")

@onready var arena: Node = get_parent()

var _panels := {}
var _current := ""
var _name_boxes: Array[LineEdit] = []


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # keeps working while the game is paused
	_panels.main = _build_main()
	_panels.how = _build_how()
	_panels.pause = _build_pause()
	if not arena.is_node_ready():
		await arena.ready                   # children are ready before their parent
	show_panel("main" if arena.in_menu else "")


func _process(_delta: float) -> void:
	if arena.in_menu or not Input.is_action_just_pressed("pause"):
		return
	if get_tree().paused:
		resume()
	else:
		get_tree().paused = true
		show_panel("pause")


# ---------------------------------------------------------------- public (also used by tests)

func show_panel(panel: String) -> void:
	_current = panel
	for k in _panels:
		_panels[k].visible = (k == panel)
	if panel == "":
		get_viewport().gui_release_focus()   # so SPACE in the match can't press a hidden button
		return
	var first := _first_button(_panels[panel])
	if first:
		first.grab_focus.call_deferred()


func panel_name() -> String:
	return _current


func resume() -> void:
	get_tree().paused = false
	show_panel("")


## Press a button by its text (for tests).
func press_button(text: String) -> void:
	for b in _panels[_current].find_children("*", "Button", true, false):
		if b.text == text:
			b.pressed.emit()
			return
	push_error("no button '%s' in panel '%s'" % [text, _current])


# ---------------------------------------------------------------- actions

func _start(vs_cpu: bool) -> void:
	arena.get_script().set("names", {"p1": _clean(_name_boxes[0].text), "p2": _clean(_name_boxes[1].text)})
	show_panel("")
	arena.start_match(vs_cpu)


func _clean(s: String) -> String:
	return s.strip_edges().to_upper().left(12)


# ---------------------------------------------------------------- panels

func _build_main() -> Control:
	var root := _full_rect()
	var panel := _panel(root, INK)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE, Control.PRESET_MODE_MINSIZE, 40)
	panel.custom_minimum_size.x = 500
	var v := _vbox(panel, 10)

	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 14)
	title.add_child(_label("NAADAM", 56, RED, true))
	title.add_child(_label("CHAOS", 56, Color("4f9bff"), true))
	v.add_child(title)
	v.add_child(_label("Real Naadam rules, made into party games", 20, PAPER.darkened(0.15)))

	# events: bökh is here, archery is a 3D web page, horse race is next
	var ev := HBoxContainer.new()
	ev.add_theme_constant_override("separation", 8)
	ev.add_child(_chip("BÖKH", GOLD, Color.BLACK))
	ev.add_child(_chip("ARCHERY", GOLD, Color.BLACK))
	ev.add_child(_chip("HORSE RACE · soon", Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.55)))
	v.add_child(ev)

	# player names
	var names: Dictionary = arena.get_script().get("names")
	var nb := HBoxContainer.new()
	nb.add_theme_constant_override("separation", 12)
	for i in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_label("RED WRESTLER" if i == 0 else "BLUE (2 players)", 15, RED.lightened(0.3) if i == 0 else Color("6fb0ff")))
		var le := LineEdit.new()
		le.max_length = 12
		le.placeholder_text = "Player %d" % (i + 1)
		le.text = names.get("p%d" % (i + 1), "")
		le.add_theme_font_size_override("font_size", 22)
		le.custom_minimum_size.y = 44
		col.add_child(le)
		_name_boxes.append(le)
		nb.add_child(col)
	v.add_child(nb)

	v.add_child(_spacer(2))
	_button(v, "1 PLAYER vs CPU", RED, func(): _start(true))
	_button(v, "2 PLAYERS", BLUE, func(): _start(false))
	_button(v, "HOW TO PLAY", Color(1, 1, 1, 0.14), func(): show_panel("how"))
	_button(v, "ARCHERY (SUR KHARVAA)", Color("8a5a12"), func(): HallApi.open_archery())
	_button(v, "HALL OF TITLES", Color(1, 1, 1, 0.14), func(): HallApi.open_hall())
	v.add_child(_spacer(0, true))
	v.add_child(_label("Mouse, keyboard or gamepad  ·  Esc = pause in a match", 14, Color(1, 1, 1, 0.55)))
	# typing a name and pressing Enter starts the 1 player game
	for le in _name_boxes:
		le.text_submitted.connect(func(_t): _start(true))
	add_child(root)
	return root


func _build_how() -> Control:
	var root := _full_rect()
	var panel := _center_panel(root, Vector2(820, 600))
	var v := _vbox(panel, 12)
	v.add_child(_label("HOW TO PLAY BÖKH", 40, GOLD, true))
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rt.add_theme_font_size_override("normal_font_size", 19)
	rt.add_theme_font_size_override("bold_font_size", 19)
	rt.add_theme_color_override("default_color", PAPER)
	rt.text = """[b][color=#f2b632]The real rule:[/color][/b] if your [b]knee, elbow or back[/b] touches the grass, you lose. [b]Palms are allowed![/b]
First to 3 falls wins the match.

• [b]PUSH[/b] your rival when you are close.
• Tipping over? Press [b]PUSH[/b] again: your palms slam the grass. Recover = [b]PALM SAVE![/b]
• [b]GRAB[/b] = take a grip. Hold it = locked grip. [b]GRAB + direction[/b] = a real technique (мэх).
• See a [color=#f2b632]"!"[/color] over your head? He is attacking. [b]GRAB[/b] fast = counter (хариулт).
• The match loser is crowned [b]Bayan Khodood[/b] ("full stomach") and comes back heavier.

[b][color=#ff8a7a]RED:[/color][/b]  WASD move · SPACE push · LEFT SHIFT grab
[b][color=#8fb3ff]BLUE:[/color][/b]  arrows move · ENTER push · RIGHT SHIFT grab
[b]Gamepad:[/b]  stick move · A push · X grab · START pause"""
	v.add_child(rt)
	_button(v, "BACK", Color(1, 1, 1, 0.14), func(): show_panel("main"))
	add_child(root)
	return root


func _build_pause() -> Control:
	var root := _full_rect()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var panel := _center_panel(root, Vector2(440, 0))
	var v := _vbox(panel, 14)
	var t := _label("PAUSED", 44, GOLD, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_button(v, "RESUME", RED, resume)
	_button(v, "RESTART", Color(1, 1, 1, 0.14), func(): arena.restart_match())
	_button(v, "MAIN MENU", Color(1, 1, 1, 0.14), func(): arena.back_to_menu())
	add_child(root)
	return root


# ---------------------------------------------------------------- small UI helpers

func _full_rect() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _box(color: Color, radius := 18, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(22)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	return s


func _panel(parent: Control, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(color))
	parent.add_child(p)
	return p


func _center_panel(parent: Control, min_size: Vector2) -> PanelContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var p := _panel(center, INK)
	p.custom_minimum_size = min_size
	return p


func _vbox(parent: Control, sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v


func _label(text: String, size: int, color: Color, outline := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("outline_size", maxi(4, size / 8))
	return l


func _chip(text: String, bg: Color, fg: Color) -> Control:
	var p := PanelContainer.new()
	var s := _box(bg, 12)
	s.set_content_margin_all(8)
	s.content_margin_left = 14
	s.content_margin_right = 14
	p.add_theme_stylebox_override("panel", s)
	p.add_child(_label(text, 16, fg))
	return p


func _button(parent: Control, text: String, color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 50
	b.add_theme_font_size_override("font_size", 22)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_stylebox_override("normal", _box(color, 14))
	b.add_theme_stylebox_override("hover", _box(color.lightened(0.15), 14))
	b.add_theme_stylebox_override("pressed", _box(color.darkened(0.2), 14))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), 14, GOLD, 4))
	for s in ["normal", "hover", "pressed"]:
		b.get_theme_stylebox(s).set_content_margin_all(10)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _spacer(h: int, expand := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	if expand:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


func _first_button(n: Node) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			return b
	var any := n.find_children("*", "Button", true, false)
	return any[0] if any else null

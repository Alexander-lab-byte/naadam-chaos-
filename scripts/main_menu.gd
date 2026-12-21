extends CanvasLayer
## MAIN MENU + PAUSE MENU, drawn on top of the live Naadam field.
## The UI is built in code (like field_builder.gd), so main.tscn only needs this one node.
##
## Panels: "main", "how" (how to play), "pause", "" (hidden = playing).
## HALL OF TITLES and ARCHERY open the web pages (Express + MongoDB hall, 3D archery) through HallApi.
## Works with mouse, keyboard (arrows + Enter) and gamepad (stick + A).

# Theme "Naadam sunset" (same tokens as the website: /, /hall/, /archery/): warm night
# panels, cream text, crimson for the main action, saffron for highlights.
# Fonts: Alegreya SC (headings) + Alegreya Sans.
const RED := Color("e0303b")             # the main action
const RED_DK := Color("b5202b")
const GOLD := Color("ffb400")            # highlights, focus
const BLUE := Color("5b8ff0")            # only for the blue wrestler's name
const NIGHT := Color("160c08")
const PAPER := Color(0.086, 0.047, 0.031, 0.93)   # panel background (warm night)
const INK := Color("fff3de")             # text (cream)
const MUTED := Color("d6bea0")
const LINE := Color("6b4630")
const FIELD := Color("2a1810")           # text boxes
const CLEAR := Color(0, 0, 0, 0)
const HEAD_FONT := preload("res://assets/fonts/AlegreyaSC-ExtraBold.ttf")
const BODY_FONT := preload("res://assets/fonts/AlegreyaSans-Medium.ttf")
const BOLD_FONT := preload("res://assets/fonts/AlegreyaSans-Bold.ttf")

@onready var arena: Node = get_parent()

var _panels := {}
var _current := ""
var _name_boxes: Array[LineEdit] = []
var _theme: Theme
# in-match HUD (the labels live in main.tscn under UI; we dress them in the felt theme)
var _msg: Label
var _msg_panel: PanelContainer
var _msg_last := "\u0001"
var _score_names: Array[Label] = []
var _score_num: Label
var _main_panel: PanelContainer
var _score_chip: PanelContainer
var _strip: PanelContainer
var _footer: Label
var _two_players: Button


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # keeps working while the game is paused
	_theme = _make_theme()
	_panels.main = _build_main()
	_panels.how = _build_how()
	_panels.pause = _build_pause()
	if not arena.is_node_ready():
		await arena.ready                   # children are ready before their parent
	_style_hud()
	get_viewport().size_changed.connect(_apply_safe)
	touch_changed()
	show_panel("main" if arena.in_menu else "")


## Called when the player switches between touch and keys (and once at the start).
func touch_changed() -> void:
	_footer.text = ("Touch, keyboard or gamepad  ·  II = pause in a match" if Gfx.touch
			else "Mouse, keyboard or gamepad  ·  Esc = pause in a match")
	_two_players.text = "2 players (keyboard)" if Gfx.touch else "2 players"
	arena._update_controls()
	_apply_safe()


## Keeps menus and the HUD out of a phone's notch and rounded corners.
func _apply_safe() -> void:
	var m := Gfx.safe_margins()
	_main_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE, Control.PRESET_MODE_MINSIZE, 40)
	_main_panel.offset_left += m.x
	_main_panel.offset_top += m.y
	_main_panel.offset_bottom -= m.w
	if _score_chip:
		_score_chip.position = Vector2(20 + m.x, 16 + m.y)
		_strip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 10 + m.w)
		_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_msg_last = "\u0001"      # place the message card again


func _process(_delta: float) -> void:
	_update_hud()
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


## Player name: no invisible characters (zero-width, right-to-left tricks,
## control codes), single spaces, max 12 letters. The server cleans it again.
func _clean(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 32 or (c >= 0x7f and c <= 0x9f) or c == 0xad or (c >= 0x200b and c <= 0x200f) \
				or (c >= 0x202a and c <= 0x202e) or (c >= 0x2060 and c <= 0x206f) \
				or (c >= 0xfe00 and c <= 0xfe0f) or c == 0xfeff:
			continue
		out += char(c)
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges().to_upper().left(12).strip_edges()


# ---------------------------------------------------------------- panels

func _build_main() -> Control:
	var root := _full_rect()
	var panel := _panel(root)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE, Control.PRESET_MODE_MINSIZE, 40)
	panel.custom_minimum_size.x = 500
	_main_panel = panel
	_add_ugalz_frame(panel)
	var v := _vbox(panel, 6)
	v.add_child(_band())

	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 16)
	title.add_child(_label("NAADAM", 60, INK, true))
	title.add_child(_label("CHAOS", 60, GOLD, true))
	v.add_child(title)
	v.add_child(_spacer(4))

	# player names
	var names: Dictionary = arena.get_script().get("names")
	var nb := HBoxContainer.new()
	nb.add_theme_constant_override("separation", 12)
	for i in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.visible = i == 0 or not Gfx.phone     # a phone has no keys for the blue wrestler
		col.add_child(_label("Red wrestler" if i == 0 else "Blue wrestler (2 players)", 16, RED if i == 0 else BLUE, true))
		# the name is public in the Hall of Titles: ask for a nickname, not a full name
		var le := LineEdit.new()
		le.max_length = 12
		le.placeholder_text = "Nickname (public)"
		le.text = names.get("p%d" % (i + 1), "")
		le.add_theme_font_size_override("font_size", 22)
		le.custom_minimum_size.y = 44
		col.add_child(le)
		_name_boxes.append(le)
		nb.add_child(col)
	v.add_child(nb)

	v.add_child(_spacer(2))
	_button(v, "1 player vs CPU", RED, func(): _start(true))
	_two_players = _button(v, "2 players", CLEAR, func(): _start(false))
	_two_players.visible = not Gfx.phone
	_button(v, "How to play", CLEAR, func(): show_panel("how"))
	_button(v, "Archery (Sur Kharvaa)", CLEAR, func(): HallApi.open_archery())
	_button(v, "Hall of Titles", CLEAR, func(): HallApi.open_hall())
	if OS.has_feature("web"):
		_button(v, "All events (home)", CLEAR, func(): HallApi.open_home())
	for b in v.get_children():     # a bit shorter, so the graphics row fits on a 720 px high screen
		if b is Button:            # (a phone has one button less, so they can be bigger for thumbs)
			b.custom_minimum_size.y = 54 if Gfx.phone else 44
			if Gfx.phone:
				b.add_theme_font_size_override("font_size", 26)
	v.add_child(_gfx_row())
	v.add_child(_spacer(0, true))
	_footer = _label("Mouse, keyboard or gamepad  ·  Esc = pause in a match", 20 if Gfx.phone else 15, MUTED)
	v.add_child(_footer)
	# Enter in the red box = 1 player game. Enter in the blue box = 2 players
	# (someone typed a name for the blue wrestler, so a friend is playing).
	_name_boxes[0].text_submitted.connect(func(_t): _start(_name_boxes[1].text.strip_edges() == ""))
	_name_boxes[1].text_submitted.connect(func(_t): _start(false))
	add_child(root)
	return root


func _build_how() -> Control:
	var root := _full_rect()
	var panel := _center_panel(root, Vector2(1120 if Gfx.phone else 820, 0))   # phones are wide: use it for bigger text
	var v := _vbox(panel, 12)
	v.add_child(_band())
	v.add_child(_label("How to play Bökh", 40, INK, true))
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.add_theme_font_size_override("normal_font_size", 23 if Gfx.phone else 19)
	rt.add_theme_font_size_override("bold_font_size", 23 if Gfx.phone else 19)
	rt.add_theme_color_override("default_color", INK)
	rt.add_theme_font_override("normal_font", BODY_FONT)
	rt.add_theme_font_override("bold_font", BOLD_FONT)
	rt.text = """[b][color=#ffb400]The real rule:[/color][/b] if your [b]knee, elbow or back[/b] touches the grass, you lose. [b]Palms are allowed![/b]
First to 3 falls wins the match.

• [b]PUSH[/b] your rival when you are close.
• Tipping over? Press [b]PUSH[/b] again: your palms slam the grass. Recover = [b]PALM SAVE![/b]
• [b]GRAB[/b] = take a grip. Hold it = locked grip. [b]GRAB + direction[/b] = a real technique (мэх).
• See a [color=#ffb400]"!"[/color] over your head? He is attacking. [b]GRAB[/b] fast = counter (хариулт).
• Moves need time to come back. The ring under you shows it: [b]left = PUSH[/b], [b]right = GRAB[/b]. Mashing = [b]TOO EAGER![/b] (you wait longer).
• The match loser is crowned [b]Bayan Khodood[/b] ("full stomach") and comes back heavier.

[b][color=#ff5a63]RED:[/color][/b]  WASD move · SPACE push · LEFT SHIFT grab
[b][color=#5b8ff0]BLUE:[/color][/b]  arrows move · ENTER push · RIGHT SHIFT grab
[b]Gamepad:[/b]  stick move · A push · X grab · START pause
[b]Phone or tablet:[/b]  left thumb moves (the stick appears where you touch) · [b]PUSH[/b] and [b]GRAB[/b] buttons on the right · [b]II[/b] = pause"""
	v.add_child(rt)
	_button(v, "Back", CLEAR, func(): show_panel("main"))
	add_child(root)
	return root


func _build_pause() -> Control:
	var root := _full_rect()
	var dim := ColorRect.new()
	dim.color = Color(NIGHT, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var panel := _center_panel(root, Vector2(440, 0))
	var v := _vbox(panel, 16)
	v.add_child(_band())
	var t := _label("Paused", 44, INK, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_button(v, "Resume", RED, resume)
	_button(v, "Restart", CLEAR, func(): arena.restart_match())
	_button(v, "Main menu", CLEAR, func(): arena.back_to_menu())
	var links := HBoxContainer.new()
	links.add_theme_constant_override("separation", 10)
	v.add_child(links)
	for b in [_button(links, "Hall of Titles", CLEAR, func(): HallApi.open_hall()),
			_button(links, "Archery", CLEAR, func(): HallApi.open_archery(true))]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
	add_child(root)
	return root


# ---------------------------------------------------------------- in-match HUD

## Score chip top-left, message card bottom-middle, one-line controls strip.
## Same felt paper + ink as the menu, instead of white text with black outlines.
func _style_hud() -> void:
	var ui: CanvasLayer = arena.get_node("UI")
	# score
	ui.get_node("Score").visible = false
	var chip := _hud_panel(ui, 0.94)
	chip.position = Vector2(20, 16)
	_score_chip = chip
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	chip.add_child(h)
	for i in 2:
		var n := _label("", 22, RED if i == 0 else BLUE, true)
		_score_names.append(n)
		if i == 1:
			_score_num = _label("0 : 0", 28, INK)
			_score_num.add_theme_font_override("font", BOLD_FONT)
			h.add_child(_score_num)
		h.add_child(n)
	h.move_child(_score_names[0], 0)
	# message
	_msg = ui.get_node("Message")
	_msg_panel = _hud_panel(ui, 0.96)
	ui.remove_child(_msg)
	_msg_panel.add_child(_msg)
	_msg.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_msg.add_theme_constant_override("outline_size", 0)
	_msg.add_theme_color_override("font_color", INK)
	_msg.add_theme_font_override("font", BOLD_FONT)
	_msg.add_theme_font_size_override("font_size", 26)
	_msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# controls
	var ctl: Label = ui.get_node("Controls")
	var strip := _hud_panel(ui, 0.82)
	strip.get_theme_stylebox("panel").set_content_margin_all(5)
	strip.get_theme_stylebox("panel").content_margin_left = 12
	strip.get_theme_stylebox("panel").content_margin_right = 12
	ui.remove_child(ctl)
	strip.add_child(ctl)
	_strip = strip
	ctl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ctl.add_theme_constant_override("outline_size", 0)
	ctl.add_theme_color_override("font_color", INK)
	ctl.add_theme_font_override("font", BODY_FONT)
	ctl.add_theme_font_size_override("font_size", 21 if Gfx.phone else 15)
	strip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 10)
	strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	strip.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _hud_panel(parent: Node, alpha: float) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _box(Color(PAPER, alpha), 8, LINE, 1)
	s.set_content_margin_all(10)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.shadow_color = Color(NIGHT, 0.5)
	s.shadow_offset = Vector2(0, 4)
	p.add_theme_stylebox_override("panel", s)
	p.theme = _theme
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _update_hud() -> void:
	if _msg == null:
		return
	_score_names[0].text = arena._name(arena.p1)
	_score_names[1].text = arena._name(arena.p2)
	_score_num.text = "%d : %d" % [arena.scores.p1, arena.scores.p2]
	if _msg.text == _msg_last:
		return
	_msg_last = _msg.text
	_msg_panel.visible = _msg.text != ""
	# short messages: one line, card fits the text. Long ones wrap at 1000 px.
	_msg.autowrap_mode = TextServer.AUTOWRAP_OFF
	_msg.custom_minimum_size.x = 0
	if _msg.get_minimum_size().x > 1000:
		_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_msg.custom_minimum_size.x = 1000
	_msg.size = Vector2.ZERO
	_msg_panel.size = Vector2.ZERO
	# above the controls strip; on a touch screen also above the REMATCH and MENU buttons
	var lift := 64.0 + Gfx.safe_margins().w + (96.0 if Gfx.touch and arena.match_done else 0.0)
	_msg_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, int(lift))
	_msg_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_msg_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


# ---------------------------------------------------------------- small UI helpers

func _full_rect() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.theme = _theme
	return c


## Fonts and input boxes for the whole menu.
func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = BODY_FONT
	t.default_font_size = 20
	t.set_color("font_color", "Label", INK)
	t.set_font("font", "Button", BOLD_FONT)
	var le_box := _box(FIELD, 6, LINE, 2)
	le_box.set_content_margin_all(8)
	le_box.content_margin_left = 12
	var le_focus := _box(FIELD, 6, GOLD, 2)
	le_focus.set_content_margin_all(8)
	le_focus.content_margin_left = 12
	t.set_stylebox("normal", "LineEdit", le_box)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("selection_color", "LineEdit", Color(RED, 0.45))
	return t


func _box(color: Color, radius := 10, border := CLEAR, bw := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(24)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	return s


func _panel(parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _box(PAPER, 10, LINE, 1)
	s.shadow_color = Color(NIGHT, 0.5)
	s.shadow_offset = Vector2(0, 6)    # hard drop shadow like felt on wood, no blur glow
	p.add_theme_stylebox_override("panel", s)
	parent.add_child(p)
	return p


func _center_panel(parent: Control, min_size: Vector2) -> PanelContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var p := _panel(center)
	p.custom_minimum_size = min_size
	return p


func _vbox(parent: Control, sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v


## heading = true uses the Alegreya SC heading font.
func _label(text: String, size: int, color: Color, heading := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if heading:
		l.add_theme_font_override("font", HEAD_FONT)
	return l


## Gold хээ угалз frame, the same drawing as /ornaments/frame.svg on the website:
## a double-line border whose corners roll into horn spirals (эвэр угалз).
## Drawn under the panel's children, so it never covers a button.
const UGALZ_SCALE := 0.8    # 1 frame unit = 0.8 px (the corner box is 40 units)

func _add_ugalz_frame(panel: PanelContainer) -> void:
	panel.get_theme_stylebox("panel").set_content_margin_all(30)   # keep text clear of the corner spirals
	panel.draw.connect(func(): _draw_ugalz(panel))
	panel.resized.connect(panel.queue_redraw)


static func _spiral(cx: float, cy: float, r0: float, th0: float, dth: float, k: float, steps := 70) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var t := dth * i / steps
		var r := r0 * exp(-k * deg_to_rad(absf(t)))
		var a := deg_to_rad(th0 + t)
		pts.append(Vector2(cx + r * cos(a), cy + r * sin(a)))
	return pts


## Top-left corner in a 40x40 unit box: [points, end_is_closed].
static func _ugalz_corner() -> Array:
	var e := 7.0
	var r0 := 14.0
	var k := 0.2
	var cx := e + r0 * exp(-k * PI / 2)
	var cy := e + r0
	var top := PackedVector2Array([Vector2(40, e), Vector2(cx, e)])
	top.append_array(_spiral(cx, cy, r0, -90, -470, k).slice(1))
	var left := PackedVector2Array([Vector2(e, 40), Vector2(e, cy)])
	var horn := PackedVector2Array([Vector2(31, e)])
	horn.append_array(_spiral(31, e + 6.2, 6.2, -90, 300, 0.33, 40).slice(1))
	return [[top, true], [left, false], [horn, true]]


## Cut `n` units off the end of a line (closes the ribbon's end, like an outlined brush stroke).
static func _trim_end(pts: PackedVector2Array, n: float) -> PackedVector2Array:
	var out := pts.duplicate()
	while out.size() > 2 and n > 0.0:
		n -= out[out.size() - 1].distance_to(out[out.size() - 2])
		out.remove_at(out.size() - 1)
	return out


func _draw_ugalz(c: Control) -> void:
	var s := UGALZ_SCALE
	var w := c.size.x
	var h := c.size.y
	var lines: Array = []    # [points in px, closed end]
	for corner in _ugalz_corner():
		for flip in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var p := PackedVector2Array()
			for q in corner[0]:
				p.append(Vector2(w - q.x * s if flip.x > 0 else q.x * s, h - q.y * s if flip.y > 0 else q.y * s))
			lines.append([p, corner[1]])
	var e := 7.0 * s
	var m := 40.0 * s
	for edge in [[Vector2(m, e), Vector2(w - m, e)], [Vector2(m, h - e), Vector2(w - m, h - e)],
			[Vector2(e, m), Vector2(e, h - m)], [Vector2(w - e, m), Vector2(w - e, h - m)]]:
		lines.append([PackedVector2Array(edge), false])
	for l in lines:    # the gold ribbon ...
		c.draw_polyline(l[0], GOLD, 5.0 * s, true)
	var cut := Color(PAPER, 1.0)
	for l in lines:    # ... with a clear line down its middle
		c.draw_polyline(_trim_end(l[0], 2.6) if l[1] else l[0], cut, 1.7 * s, true)


## Red "alkhan khee" key pattern, the same band as on the web pages.
func _band() -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = 12
	c.draw.connect(func():
		var x := 0.0
		while x < c.size.x:
			c.draw_polyline(PackedVector2Array([Vector2(x, 10), Vector2(x + 4, 10), Vector2(x + 4, 2),
				Vector2(x + 12, 2), Vector2(x + 12, 7), Vector2(x + 8, 7), Vector2(x + 8, 5)]), RED, 2.0)
			x += 16.0)
	c.resized.connect(c.queue_redraw)
	return c


func _chip(text: String, bg: Color, fg: Color, border := CLEAR) -> Control:
	var p := PanelContainer.new()
	var s := _box(bg, 4, border, 1 if border.a > 0 else 0)
	s.set_content_margin_all(4)
	s.content_margin_left = 12
	s.content_margin_right = 12
	p.add_theme_stylebox_override("panel", s)
	var l := _label(text, 16, fg)
	l.add_theme_font_override("font", BOLD_FONT)
	p.add_child(l)
	return p


## color = RED for the one main action; CLEAR for an outlined button.
func _button(parent: Control, text: String, color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 48
	b.add_theme_font_size_override("font_size", 22)
	var main := color.a > 0
	var fg := Color.WHITE if main else INK
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, fg)
	if main:
		b.add_theme_stylebox_override("normal", _box(color, 6))
		b.add_theme_stylebox_override("hover", _box(RED_DK, 6))
		b.add_theme_stylebox_override("pressed", _box(RED_DK.darkened(0.2), 6))
	else:
		b.add_theme_stylebox_override("normal", _box(CLEAR, 6, LINE, 2))
		b.add_theme_stylebox_override("hover", _box(Color(LINE, 0.35), 6, INK, 2))
		b.add_theme_stylebox_override("pressed", _box(Color(LINE, 0.6), 6, INK, 2))
	b.add_theme_stylebox_override("focus", _box(CLEAR, 6, GOLD, 3))
	for s in ["normal", "hover", "pressed"]:
		b.get_theme_stylebox(s).set_content_margin_all(8)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## Graphics: Low / Medium / High. A new level builds the field again (Low: less grass, no shadows).
func _gfx_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var l := _label("Graphics", 18, MUTED)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	for i in 3:
		var b := Button.new()
		b.text = Gfx.LABELS[i]
		b.custom_minimum_size = Vector2(112, 50) if Gfx.phone else Vector2(92, 38)
		b.add_theme_font_size_override("font_size", 22 if Gfx.phone else 18)
		var on: bool = i == Gfx.level
		var fg := NIGHT if on else INK
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, fg)
		b.add_theme_stylebox_override("normal", _box(GOLD if on else CLEAR, 6, GOLD if on else LINE, 2))
		b.add_theme_stylebox_override("hover", _box(GOLD if on else Color(LINE, 0.35), 6, GOLD if on else INK, 2))
		b.add_theme_stylebox_override("pressed", _box(GOLD, 6, GOLD, 2))
		b.add_theme_stylebox_override("focus", _box(CLEAR, 6, GOLD, 3))
		for s in ["normal", "hover", "pressed"]:
			b.get_theme_stylebox(s).set_content_margin_all(4)
		b.tooltip_text = ["Weak laptops and phones: no shadows, less grass, smaller 3D picture",
			"Most laptops", "Strong computers: everything on"][i]
		b.pressed.connect(func():
			if i != Gfx.level:
				Gfx.set_level(i)
				get_tree().call_deferred("reload_current_scene"))
		row.add_child(b)
	return row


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

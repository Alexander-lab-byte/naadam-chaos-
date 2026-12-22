extends Node3D
## Sur Kharvaa (archery) behind the wrestling field, so both events share one Naadam field.
## Archers on the left shoot at the sur wall on the right. When a sur falls, the judges throw
## their arms up and sing "Уухай!". It is the same map as the archery page (site/archery/):
## the player there stands on this shooting line and sees the wrestling ring on the right.
##
##   shooting line x = LINE_X · the arrows fly along z = LANE_Z · the sur wall at x = WALL_X (30 m)
##   behind the range: the Nine White Banners, then the grandstand (field_builder.gd)
##
## Cheap on purpose (it is background): a few MultiMeshes that this script moves.

const LANE_Z := -15.0
const LINE_X := -15.5
const WALL_X := 14.5
const FLIGHT := 2.2                   ## seconds in the air: the arc is g·T²/8 ≈ 5.9 m high
const APEX := 9.8 * FLIGHT * FLIGHT / 8.0
const SUR_R := 0.16
const SUR_H := 0.32
const COLS := 12
const ROWS := 3
const SHOULDER := 1.36
const ARM := 0.67
const BOW_X := 0.2 + ARM + 0.12       ## where the arrow tip sits on a drawn bow (archer space)
const HIT_CHANCE := 0.45
const FONT := preload("res://assets/fonts/AlegreyaSans-Bold.ttf")

var person: Mesh                      ## set by field_builder.gd: the Blender person (Person_stand_mongol)
var archer_count := 4
var shadows := false

var _archers := []                    ## Dictionary: pos, pose, phase, t, hold, deel
var _judges := []                     ## Dictionary: pos, t (time since the last hit)
var _bodies: MultiMesh                ## archers + judges, posed by shaders/archer.gdshader
var _bows: MultiMesh
var _nocked: MultiMesh
var _arrows: MultiMesh                ## flying arrows, then lying on the ground for a while
var _streaks: MultiMesh
var _sur_mm: MultiMesh
var _flying := []                     ## Dictionary: p0, p1, t, hit, sur, state, rest, xf
var _surs := []                       ## Dictionary: c, r, alive, pos, vel, spin, rot, fall
var _turn := 0
var _next := 1.2
var _knocked := 0
var _rng := RandomNumberGenerator.new()
var _uukhai: Label3D
var _uukhai_t := 9.0
var hits := 0                         ## for tests
var shots := 0


func _ready() -> void:
	_rng.seed = 11
	_build_static()
	_build_wall()
	_build_people()
	_build_arrows()
	_uukhai = Label3D.new()
	_uukhai.text = "Уухай!"
	_uukhai.font = FONT
	_uukhai.font_size = 96
	_uukhai.outline_size = 18
	_uukhai.modulate = Color("ffb400")
	_uukhai.outline_modulate = Color(0.09, 0.05, 0.03, 0.9)
	_uukhai.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_uukhai.position = Vector3(WALL_X, 2.6, LANE_Z)
	_uukhai.visible = false
	add_child(_uukhai)


# ---------------------------------------------------------------- building

func _mm(mesh: Mesh, count: int, mat: Material, cast: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the instances move around inside this box (the default one is computed once, from the start)
	mmi.custom_aabb = AABB(Vector3(LINE_X - 8, -1, LANE_Z - 8), Vector3(WALL_X - LINE_X + 16, 12, 16))
	add_child(mmi)
	return mm


func _vertex_color_material(alpha := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
	return m


## Box with one color, added to a SurfaceTool (for the one-draw-call static parts).
func _box(st: SurfaceTool, center: Vector3, size: Vector3, c: Color) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)]]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o := center + n * h
		var du := u * h
		var dv := v * h
		var q := [o - du - dv, o + du - dv, o + du + dv, o - du + dv]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(c)
			st.set_normal(n)
			st.add_vertex(q[k])


## The mat under the wall, the shooting line, two pennants on poles: one mesh.
func _build_static() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(WALL_X, 0.0, LANE_Z), Vector3(1.3, 0.04, 4.6), Color(0.61, 0.48, 0.32))
	_box(st, Vector3(LINE_X + 0.75, -0.01, LANE_Z), Vector3(0.1, 0.03, 5.6), Color(0.95, 0.93, 0.85))
	for s in [-1, 1]:
		var base := Vector3(WALL_X + 0.6, 0, LANE_Z + s * 3.0)
		_box(st, base + Vector3(0, 1.1, 0), Vector3(0.06, 2.2, 0.06), Color(0.86, 0.86, 0.86))
		var top := base + Vector3(0, 2.15, 0)
		for tri in [[top, top + Vector3(0, -0.36, 0), top + Vector3(0, -0.18, -0.65 * s)]]:
			for k in [0, 1, 2, 0, 2, 1]:      # both sides
				st.set_color(Color(0.77, 0.15, 0.18))
				st.set_normal(Vector3(1, 0, 0))
				st.add_vertex(tri[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := _vertex_color_material()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _sur_home(c: int, r: int) -> Vector3:
	return Vector3(WALL_X, r * SUR_H + SUR_H * 0.5, LANE_Z + (c - (COLS - 1) * 0.5) * (2.0 * SUR_R + 0.012))


func _build_wall() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = SUR_R
	cyl.bottom_radius = SUR_R
	cyl.height = SUR_H
	cyl.radial_segments = 10
	cyl.rings = 1
	_sur_mm = _mm(cyl, COLS * ROWS, _vertex_color_material(), shadows)
	var i := 0
	for c in COLS:
		for r in ROWS:
			var red := c >= 4 and c <= 7      # the red sur in the middle are worth more
			_surs.append({"c": c, "r": r, "alive": true, "pos": _sur_home(c, r), "vel": Vector3.ZERO,
				"spin": Vector3.ZERO, "rot": Basis(), "fall": 0.0})
			_sur_mm.set_instance_color(i, Color(0.77, 0.15, 0.18) if red else Color(0.79, 0.64, 0.42))
			i += 1
	_place_surs()


func _place_surs() -> void:
	for i in _surs.size():
		var s: Dictionary = _surs[i]
		_sur_mm.set_instance_transform(i, Transform3D(s.rot, s.pos))


func _build_people() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/archer.gdshader")
	_bodies = _mm(person, archer_count + 2, mat, shadows)
	var deels := [0.05, 0.15, 0.35, 0.75, 0.55]
	for i in archer_count:
		# side-on, one behind the other on the line; the left arm (+x) points at the wall
		var pos := Vector3(LINE_X - i * 0.3 + _rng.randf_range(-0.1, 0.1), 0, LANE_Z + 1.8 - i * 1.2)
		_archers.append({"pos": pos, "pose": 0.0, "phase": "wait", "t": 0.0, "hold": 0.4, "deel": deels[i % deels.size()],
			"ph": _rng.randf()})
	for s in [-1, 1]:
		_judges.append({"pos": Vector3(WALL_X + 0.9, 0, LANE_Z + s * 3.4), "t": 9.0, "ph": _rng.randf()})
	var bow_mat := ShaderMaterial.new()
	bow_mat.shader = load("res://shaders/bow.gdshader")
	_bows = _mm(_bow_mesh(), archer_count, bow_mat, shadows)
	_nocked = _mm(_arrow_mesh(), archer_count, _vertex_color_material(), false)
	_update_people()


## A Mongolian bow: limbs bent back at the tips, red grip, gold tips. Its back faces +x (the target).
func _bow_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	var n := 14
	for k in n + 1:
		var t := -1.0 + 2.0 * k / n
		var x := -0.1 * t * t + (0.06 * pow(absf(t), 6.0))   # recurve at the tips
		pts.append(Vector3(x, t * 0.66, 0))
	for k in n:
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[k + 1]
		var t := -1.0 + 2.0 * (k + 0.5) / n
		var c := Color(0.42, 0.22, 0.12)
		if absf(t) < 0.12:
			c = Color(0.77, 0.15, 0.18)
		elif absf(t) > 0.86:
			c = Color(0.95, 0.71, 0.2)
		var w := 0.035 if absf(t) < 0.12 else 0.026
		for side in [Vector3(0, 0, w), Vector3(w, 0, 0)]:      # two crossed ribbons: visible from anywhere
			var q := [a - side, a + side, b + side, b - side]
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_color(c)
				st.set_normal(Vector3(1, 0, 0) if side.z != 0.0 else Vector3(0, 0, 1))
				st.add_vertex(q[i])
	return st.commit()


## An arrow: the tip at the origin, the shaft along +z (Basis.looking_at points -z at the target).
## A bit thicker than real, so it reads from the wrestling camera.
func _arrow_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, 0, 0.55), Vector3(0.03, 0.03, 1.0), Color(0.78, 0.64, 0.42))
	_box(st, Vector3(0, 0, 0.03), Vector3(0.05, 0.05, 0.07), Color(0.22, 0.22, 0.22))
	_box(st, Vector3(0, 0, 0.98), Vector3(0.012, 0.11, 0.16), Color(0.77, 0.15, 0.18))
	_box(st, Vector3(0, 0, 0.98), Vector3(0.11, 0.012, 0.16), Color(0.97, 0.97, 0.95))
	return st.commit()


## A faint white streak behind a flying arrow (makes the flight easy to follow from far away).
func _streak_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.06
	for side in [Vector3(w, 0, 0), Vector3(0, w, 0)]:
		var q := [Vector3.ZERO - side, Vector3.ZERO + side, Vector3(0, 0, 4.0) + side, Vector3(0, 0, 4.0) - side]
		var a := [0.85, 0.85, 0.0, 0.0]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1.0, 0.86, 0.45, a[i]))
			st.set_normal(Vector3.UP)
			st.add_vertex(q[i])
	return st.commit()


func _build_arrows() -> void:
	_arrows = _mm(_arrow_mesh(), 10, _vertex_color_material(), false)
	_streaks = _mm(_streak_mesh(), 10, _vertex_color_material(true), false)


# ---------------------------------------------------------------- the show

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_next -= delta
	if _next <= 0.0:
		var a: Dictionary = _archers[_turn % _archers.size()]
		if a.phase == "wait":
			a.phase = "raise"
			a.t = 0.0
			a.hold = _rng.randf_range(0.25, 0.75)
			_turn += 1
		_next = _rng.randf_range(1.4, 2.8)
	for a in _archers:
		_step_archer(a, delta)
	for j in _judges:
		j.t += delta
	_update_people()
	_step_arrows(delta)
	_step_surs(delta)
	_uukhai_t += delta
	_uukhai.visible = _uukhai_t < 1.7
	if _uukhai.visible:
		var k := _uukhai_t / 1.7
		_uukhai.position.y = 2.4 + k * 0.6
		_uukhai.modulate.a = clampf(minf(k * 8.0, (1.0 - k) * 4.0), 0.0, 1.0)
		_uukhai.outline_modulate.a = _uukhai.modulate.a * 0.9


func _step_archer(a: Dictionary, delta: float) -> void:
	a.t += delta
	match a.phase:
		"raise":
			a.pose = smoothstep(0.0, 1.0, a.t / 0.55)
			if a.t >= 0.55:
				a.phase = "draw"
				a.t = 0.0
		"draw":
			a.pose = 1.0 + 1.0 - pow(1.0 - minf(a.t / 0.9, 1.0), 2.0)
			if a.t >= 0.9:
				a.phase = "hold"
				a.t = 0.0
		"hold":
			a.pose = 2.0
			if a.t >= a.hold:
				_release(a)
				a.phase = "follow"
				a.t = 0.0
		"follow":
			a.pose = 2.0                      # the draw hand stays back for a moment after the shot
			if a.t >= 0.45:
				a.phase = "lower"
				a.t = 0.0
		"lower":
			a.pose = 2.0 - 2.0 * smoothstep(0.0, 1.0, a.t / 0.8)
			if a.t >= 0.8:
				a.phase = "wait"
				a.pose = 0.0


func _hand(a: Dictionary) -> Vector3:
	var th: float = clampf(a.pose, 0.0, 1.0) * PI * 0.5
	return a.pos + Vector3(0.2 + ARM * sin(th), SHOULDER - ARM * cos(th), 0)


func _update_people() -> void:
	for i in _archers.size():
		var a: Dictionary = _archers[i]
		_bodies.set_instance_transform(i, Transform3D(Basis(), a.pos))
		_bodies.set_instance_custom_data(i, Color(a.ph, a.deel, SHOULDER, a.pose))
		var draw := clampf(a.pose - 1.0, 0.0, 1.0)
		var bend := draw if a.phase in ["draw", "hold"] else 0.0       # the bow springs back at the shot
		_bows.set_instance_transform(i, Transform3D(Basis(), _hand(a)))
		_bows.set_instance_custom_data(i, Color(bend, 0, 0, 0))
		# the arrow on the string while the archer draws and holds
		if a.phase in ["draw", "hold"]:
			var k := lerpf(0.75, -0.62, draw)
			var nock_x := -0.2 + k * ARM
			var length := BOW_X - nock_x
			var b := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-length, 0, 0))
			_nocked.set_instance_transform(i, Transform3D(b, a.pos + Vector3(BOW_X, SHOULDER, 0)))
		else:
			_nocked.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), a.pos))
	for k in _judges.size():
		var j: Dictionary = _judges[k]
		var up := clampf(minf(j.t * 4.0, (2.4 - j.t) * 2.0), 0.0, 1.0)
		var i := _archers.size() + k
		_bodies.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -PI * 0.5), j.pos))   # they face the archers
		_bodies.set_instance_custom_data(i, Color(j.ph, 0.95, SHOULDER, 3.0 + up))


func _release(a: Dictionary) -> void:
	shots += 1
	var p0: Vector3 = a.pos + Vector3(BOW_X, SHOULDER, 0)
	var alive := []
	for i in _surs.size():
		if _surs[i].alive:
			alive.append(i)
	var hit := not alive.is_empty() and _rng.randf() < HIT_CHANCE
	var sur := -1
	var p1: Vector3
	if hit:
		sur = alive[_rng.randi() % alive.size()]
		p1 = _surs[sur].pos - Vector3(SUR_R, 0, 0)
	else:
		# short, long or wide: the arrow ends in the grass
		p1 = Vector3(WALL_X + _rng.randf_range(-7.0, 4.0), 0.0, LANE_Z + _rng.randf_range(-3.2, 3.2))
		if absf(p1.x - WALL_X) < 1.0:
			p1.x = WALL_X + 1.4
	var slot := -1
	for i in _flying.size():
		if _flying[i].state == "gone":
			slot = i
			break
	var f := {"p0": p0, "p1": p1, "t": 0.0, "hit": hit, "sur": sur, "state": "fly", "rest": 0.0, "xf": Transform3D()}
	if slot == -1:
		if _flying.size() >= _arrows.instance_count:
			return
		_flying.append(f)
	else:
		_flying[slot] = f


func _step_arrows(delta: float) -> void:
	for i in _arrows.instance_count:
		if i >= _flying.size() or _flying[i].state == "gone":
			_arrows.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_streaks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var f: Dictionary = _flying[i]
		if f.state == "fly":
			f.t += delta
			var u := minf(f.t / FLIGHT, 1.0)
			var pos: Vector3 = f.p0.lerp(f.p1, u) + Vector3.UP * (4.0 * APEX * u * (1.0 - u))
			var vel: Vector3 = (f.p1 - f.p0) + Vector3.UP * (4.0 * APEX * (1.0 - 2.0 * u))
			f.xf = Transform3D(Basis.looking_at(vel, Vector3.UP), pos)
			_arrows.set_instance_transform(i, f.xf)
			_streaks.set_instance_transform(i, f.xf)
			if u >= 1.0:
				_land(f)
		else:
			f.rest -= delta
			_streaks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_arrows.set_instance_transform(i, f.xf)
			if f.rest <= 0.0:
				f.state = "gone"


func _land(f: Dictionary) -> void:
	f.state = "down"
	f.rest = _rng.randf_range(3.5, 6.0)
	if f.hit:
		if _surs[f.sur].alive:              # (another arrow may have knocked it off first)
			hits += 1
			_knock(f.sur)
			for j in _judges:
				j.t = 0.0
			_uukhai_t = 0.0
		# the blunt arrow bounces off and lies in the grass in front of the wall
		var p: Vector3 = f.p1 + Vector3(_rng.randf_range(-1.4, -0.4), 0, _rng.randf_range(-0.5, 0.5))
		p.y = 0.03
		var yaw := _rng.randf_range(0, TAU)
		f.xf = Transform3D(Basis.looking_at(Vector3(cos(yaw), 0, sin(yaw)), Vector3.UP), p)
	else:
		# stuck in the grass, at the angle it came down
		var dir: Vector3 = (f.p1 - f.p0) + Vector3.UP * (-4.0 * APEX)
		f.xf = Transform3D(Basis.looking_at(dir, Vector3.UP), f.p1 + dir.normalized() * 0.15)


func _knock(i: int) -> void:
	var s: Dictionary = _surs[i]
	s.alive = false
	s.vel = Vector3(_rng.randf_range(1.8, 3.2), _rng.randf_range(2.6, 4.2), _rng.randf_range(-1.2, 1.2))
	s.spin = Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-3, 3), _rng.randf_range(-9, 9))
	s.fall = 1.0
	_knocked += 1
	# the sur above it drop into the gap
	for t in _surs:
		if t.alive and t.c == s.c and t.r > s.r:
			t.r -= 1


func _step_surs(delta: float) -> void:
	var moved := false
	for s in _surs:
		if s.alive:
			var home := _sur_home(s.c, s.r)
			if s.pos.y > home.y + 0.001:
				s.pos.y = maxf(home.y, s.pos.y - delta * 2.5)
				moved = true
		elif s.fall > 0.0:
			s.vel.y -= 9.8 * delta
			s.pos += s.vel * delta
			s.rot = s.rot.rotated(s.spin.normalized(), s.spin.length() * delta).orthonormalized()
			if s.pos.y <= SUR_R and s.vel.y < 0.0:
				s.pos.y = SUR_R
				s.rot = Basis(Vector3.UP, _rng.randf_range(0, TAU)) * Basis(Vector3.RIGHT, PI * 0.5)   # lying on its side
				s.fall = 0.0
			moved = true
	# the judges stack the wall again when it gets thin (only between arrows)
	if _knocked >= 9 and not _any_flying():
		_knocked = 0
		for c in COLS:
			var r := 0
			for s in _surs:
				if s.c == c:
					s.r = r
					r += 1
		for s in _surs:
			s.alive = true
			s.fall = 0.0
			s.rot = Basis()
			s.pos = _sur_home(s.c, s.r)
		moved = true
	if moved:
		_place_surs()


func _any_flying() -> bool:
	for f in _flying:
		if f.state == "fly":
			return true
	return false

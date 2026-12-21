extends Node
## "Juice" = small effects that make hits feel strong and funny.
## Autoload: call from any script, e.g.  Juice.shake(0.3)  or  Juice.dust(pos)
##
## Everything here is made in code (Tweens + particles), so it works
## with the placeholder capsules AND with real Blender models later.

const POP_FONT := preload("res://assets/fonts/AlegreyaSC-ExtraBold.ttf")

var _shake_strength := 0.0
var _shake_time := 0.0
var _camera: Camera3D


func _process(delta: float) -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	# shake with h_offset / v_offset, so a moving camera rig still works
	if _shake_time > 0.0:
		_shake_time -= delta
		var s := _shake_strength * clampf(_shake_time / 0.25, 0.0, 1.0)
		_camera.h_offset = randf_range(-s, s)
		_camera.v_offset = randf_range(-s, s)
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		_camera = null


## Shake the current camera. strength ~0.1 (small) to 0.5 (huge).
func shake(strength := 0.2, time := 0.25) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_camera = cam
	_shake_strength = maxf(_shake_strength if _shake_time > 0.0 else 0.0, strength)
	_shake_time = maxf(_shake_time, time)


## Freeze the game for a tiny moment. Makes a big hit feel heavy.
func hit_stop(time := 0.06, slow := 0.05) -> void:
	Engine.time_scale = slow
	# ignore_time_scale = true, so the timer runs in real time
	await get_tree().create_timer(time, true, false, true).timeout
	Engine.time_scale = 1.0


## Squash and stretch a node (cartoon "boing"). amount 0.3 = strong.
func squash(node: Node3D, amount := 0.25, time := 0.3) -> void:
	if node == null:
		return
	var base := Vector3.ONE
	var t := node.create_tween()
	t.tween_property(node, "scale", Vector3(1.0 + amount, 1.0 - amount, 1.0 + amount), time * 0.25)
	t.tween_property(node, "scale", Vector3(1.0 - amount * 0.5, 1.0 + amount * 0.5, 1.0 - amount * 0.5), time * 0.25)
	t.tween_property(node, "scale", base, time * 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Make a UI element (Label, Button...) pop in.
func pop(control: Control, time := 0.35) -> void:
	if control == null:
		return
	control.pivot_offset = control.size / 2.0
	control.scale = Vector2(0.3, 0.3)
	var t := control.create_tween()
	t.tween_property(control, "scale", Vector2.ONE, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Floating 3D text that rises and fades ("PALM SAVE!", "UUKHAI!").
func pop_text(text: String, pos: Vector3, color := Color.WHITE, size := 96) -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	var l := Label3D.new()
	l.text = text
	l.font = POP_FONT
	l.font_size = size
	l.outline_size = 18
	l.outline_modulate = Color("2a1d14")   # dark brown ink, same as the menu
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.006
	scene_root.add_child(l)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.3
	var t := l.create_tween()
	t.tween_property(l, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "global_position", pos + Vector3.UP * 0.7, 1.2)
	t.tween_property(l, "modulate:a", 0.0, 0.4)
	t.tween_callback(l.queue_free)


## Dust cloud (pushes, falls, horse hooves): soft puffs that grow and fade,
## like the dust in Fall Guys (round billboards, not solid balls).
func dust(pos: Vector3, amount := 16, color := Color(0.78, 0.69, 0.52)) -> void:
	_burst(pos, amount, color, 0.38, 2.2, 0.9, Vector3(0, 0.45, 0), 75.0, 0.4, "puff")


## Confetti (winner, arrow hits the target): little paper bits that flutter down.
func confetti(pos: Vector3, amount := 40) -> void:
	var colors := [Color("d62f2f"), Color.GOLD, Color("1f6fd1"), Color.WHITE, Color("38a83a")]
	for c in colors:
		_burst(pos, int(amount / float(colors.size())), c, 0.09, 6.0, 2.0, Vector3.UP, 35.0, -4.0, "paper")


## A wrestler hits the grass: dust, flying grass bits and a ring of wind on the ground.
func impact(pos: Vector3, strength := 1.0) -> void:
	var ground := Vector3(pos.x, 0.05, pos.z)
	dust(ground + Vector3.UP * 0.1, int(26 * strength))
	_burst(ground + Vector3.UP * 0.1, int(18 * strength), Color("5f8f2e"), 0.07, 4.5, 1.1, Vector3.UP, 60.0, -9.0, "paper")
	_ring(ground, 1.6 + strength)


# soft round texture for dust, shared by every puff
var _puff_tex: GradientTexture2D
var _ring_mat: StandardMaterial3D


func _soft_circle() -> GradientTexture2D:
	if _puff_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.75))
		_puff_tex = GradientTexture2D.new()
		_puff_tex.gradient = g
		_puff_tex.fill = GradientTexture2D.FILL_RADIAL
		_puff_tex.fill_from = Vector2(0.5, 0.5)
		_puff_tex.fill_to = Vector2(1.0, 0.5)
		_puff_tex.width = 64
		_puff_tex.height = 64
	return _puff_tex


## Shock ring: a flat ring on the grass that grows and fades in 0.35 s.
func _ring(pos: Vector3, radius: float) -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	if _ring_mat == null:
		var g := Gradient.new()
		g.set_offset(0, 0.0)
		g.set_color(0, Color(1, 0.97, 0.88, 0.0))
		g.set_offset(1, 1.0)
		g.set_color(1, Color(1, 0.97, 0.88, 0.0))
		g.add_point(0.78, Color(1, 0.97, 0.88, 0.0))
		g.add_point(0.9, Color(1, 0.97, 0.88, 0.85))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		_ring_mat = StandardMaterial3D.new()
		_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ring_mat.albedo_texture = t
		_ring_mat.disable_receive_shadows = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.orientation = PlaneMesh.FACE_Y
	var m := MeshInstance3D.new()
	m.mesh = q
	m.material_override = _ring_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene_root.add_child(m)
	m.global_position = pos
	m.scale = Vector3.ONE * 0.2
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3.ONE * radius, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "transparency", 1.0, 0.35).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(m.queue_free)


## Builds a one-shot GPUParticles3D, plays it, and deletes it after.
## kind: "puff" = soft growing dust, "paper" = flat spinning bits.
func _burst(pos: Vector3, amount: int, color: Color, size: float, speed: float,
		life: float, dir: Vector3, spread: float, gravity_y: float, kind := "puff") -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = maxi(int(amount * Gfx.particles()), 1)
	p.lifetime = life
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := ParticleProcessMaterial.new()
	mat.direction = dir
	mat.spread = spread
	mat.initial_velocity_min = speed * 0.5
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, gravity_y, 0)
	mat.damping_min = 1.0
	mat.damping_max = 2.0
	mat.color = color
	var curve := Curve.new()
	var fade := Gradient.new()
	if kind == "puff":
		# dust grows while it fades away
		mat.scale_min = 0.7
		mat.scale_max = 1.3
		mat.damping_min = 2.5
		mat.damping_max = 4.0
		mat.angle_min = 0.0
		mat.angle_max = 360.0
		curve.add_point(Vector2(0, 0.45))
		curve.add_point(Vector2(1, 1.6))
		fade.set_color(0, Color(1, 1, 1, 0.85))
		fade.set_color(1, Color(1, 1, 1, 0.0))
	else:
		# paper bits spin and flutter, then shrink away
		mat.scale_min = 0.7
		mat.scale_max = 1.3
		mat.angle_min = 0.0
		mat.angle_max = 360.0
		mat.angular_velocity_min = -540.0
		mat.angular_velocity_max = 540.0
		curve.add_point(Vector2(0, 1))
		curve.add_point(Vector2(0.75, 1))
		curve.add_point(Vector2(1, 0))
		fade.set_color(0, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 1, 1, 1))
	var ct := CurveTexture.new()
	ct.curve = curve
	mat.scale_curve = ct
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	mat.color_ramp = ft
	p.process_material = mat

	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size) * 2.0 if kind == "puff" else Vector2(size, size * 0.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true      # particle color + fade
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if kind == "puff":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = _soft_circle()
		m.disable_receive_shadows = true
	mesh.material = m
	p.draw_pass_1 = mesh

	scene_root.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)

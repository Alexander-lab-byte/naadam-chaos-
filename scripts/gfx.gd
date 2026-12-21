extends Node
## Graphics level: LOW for weak laptops and phones, MEDIUM for most laptops, HIGH = everything on.
##
## On the website the choice is shared with the start screen and archery (site/gfx.js:
## localStorage "ncGfx", or ?gfx=low|medium|high in the address). The first time, gfx.js guesses
## from the device. In the editor and on desktop the choice is saved in user://settings.cfg.
##
## What each level changes:
##   grass and crowd size        field_builder.gd reads grass() and crowd() when it builds the field
##   ink outlines                character_animator.gd reads outlines()
##   dust and confetti amounts   juice.gd reads particles()
##   3D resolution, shadows,     apply(), called by arena.gd when the scene starts
##   glow, sky lighting

enum { LOW, MEDIUM, HIGH }
const NAMES: Array[String] = ["low", "medium", "high"]
const LABELS: Array[String] = ["Low", "Medium", "High"]

## Max height of the 3D picture in screen pixels. The menus stay sharp: only the 3D view is scaled.
const RENDER_HEIGHT: Array[float] = [540.0, 810.0, 100000.0]
const GRASS: Array[float] = [0.22, 0.55, 1.0]
const CROWD: Array[float] = [0.4, 0.75, 1.0]
const PARTICLES: Array[float] = [0.45, 0.75, 1.0]
const SHADOW_ATLAS: Array[int] = [1024, 2048, 4096]

var level := HIGH
var auto := false          ## true = nobody picked a level yet, gfx.js guessed it from the device
var _scene_sized := false
var touch := false         ## playing with a touch screen: on-screen controls (scripts/touch_controls.gd)
var touch_forced := false  ## /bokh/?touch=1 shows them on a computer too (for tests)
var phone := false         ## only a touch screen (phone or tablet, no mouse): bigger menu, no 2-player button
var safe_override := Vector4(-1, 0, 0, 0)   ## tests: pretend there is a notch


func _ready() -> void:
	level = _initial_level()
	print("Graphics: %s%s" % [NAMES[level], " (picked for this device)" if auto else ""])
	touch = DisplayServer.is_touchscreen_available()
	if OS.has_feature("web"):
		touch_forced = str(JavaScriptBridge.eval("location.search.indexOf('touch=1') >= 0", true)) == "true"
		phone = str(JavaScriptBridge.eval(
				"String(matchMedia('(pointer:coarse)').matches && !matchMedia('(any-pointer:fine)').matches)", true)) == "true"
	touch = touch or touch_forced or phone


## The parts of the screen that a notch or rounded corners hide, in game pixels:
## x = left, y = top, z = right, w = bottom. The game draws under them (no black bars),
## but buttons and text stay out of them.
func safe_margins() -> Vector4:
	var s := get_viewport().get_visible_rect().size
	if safe_override.x >= 0.0:
		return safe_override
	if OS.has_feature("web"):
		var a = JSON.parse_string(str(JavaScriptBridge.eval(
				"JSON.stringify(window.ncScreen ? ncScreen.safe() : [0, 0, 0, 0])", true)))
		if a is Array and a.size() == 4:
			return Vector4(float(a[0]) * s.x, float(a[1]) * s.y, float(a[2]) * s.x, float(a[3]) * s.y)
	return Vector4.ZERO


func _initial_level() -> int:
	if OS.has_feature("web"):
		# plain text only: a typed check here failed silently in the web build and left the level on High
		var v := str(JavaScriptBridge.eval("(window.ncGfx && ncGfx.get()) || ''", true))
		auto = str(JavaScriptBridge.eval("String(!!(window.ncGfx && ncGfx.isAuto()))", true)) == "true"
		var i := NAMES.find(v)
		return i if i >= 0 else MEDIUM
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		var s := str(cf.get_value("graphics", "level", ""))
		if NAMES.has(s):
			return NAMES.find(s)
	return HIGH


## Saves the new level. The caller reloads the scene, so the field is built again.
func set_level(l: int) -> void:
	level = clampi(l, LOW, HIGH)
	auto = false
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.ncGfx && ncGfx.set(%s)" % JSON.stringify(NAMES[level]), true)
	else:
		var cf := ConfigFile.new()
		cf.load("user://settings.cfg")
		cf.set_value("graphics", "level", NAMES[level])
		cf.save("user://settings.cfg")
	print("Graphics: ", NAMES[level])


func grass() -> float:
	return GRASS[level]


func crowd() -> float:
	return CROWD[level]


func particles() -> float:
	return PARTICLES[level]


func outlines() -> bool:
	return level >= MEDIUM


## Screen-wide settings for the scene that just started (lights, environment, 3D resolution).
func apply(scene: Node) -> void:
	var vp := get_viewport()
	vp.positional_shadow_atlas_size = 0      # this game has no lamps with shadows
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLAS[level], level < HIGH)
	_fit_resolution()
	if not _scene_sized:
		_scene_sized = true
		vp.size_changed.connect(_fit_resolution)

	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.shadow_enabled = level >= MEDIUM
		if level == HIGH:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		else:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 45.0
			sun.shadow_blur = 1.0

	var we := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		var env: Environment = we.environment.duplicate()   # the scene file's copy stays as it is
		we.environment = env
		env.glow_enabled = level >= MEDIUM
		if level == LOW:
			# light from one colour instead of the moving sky: no sky lighting update every frame
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.58, 0.68, 1.2)
			env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
			env.fog_aerial_perspective = 0.0


## The 3D view is drawn at most RENDER_HEIGHT pixels high and stretched to the window.
func _fit_resolution() -> void:
	var vp := get_viewport()
	var h := float(DisplayServer.window_get_size().y)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = clampf(RENDER_HEIGHT[level] / maxf(h, 1.0), 0.5, 1.0)

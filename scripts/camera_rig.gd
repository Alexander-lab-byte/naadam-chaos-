extends Camera3D
## Party-game camera: follows the middle point between the wrestlers and
## zooms out when they are far apart. Shake (Juice.shake) still works,
## because it uses h_offset / v_offset.

@export var min_distance := 6.5
@export var max_distance := 11.0
@export var pitch_deg := 17.0            ## how steeply we look down
@export var follow_speed := 3.0
@export var orbit_radius := 9.0         ## main menu: slow circle around the field
@export var orbit_height := 3.6
@export var orbit_speed := 0.12          ## radians per second
@export var orbit_aim_left := 2.4       ## look left of the middle (menu panel is on the left)

var orbit := false                       ## set by arena.gd while the main menu shows
var _angle := 0.0

var _target := Vector3.ZERO


func _ready() -> void:
	_update(1.0, true)


func _process(delta: float) -> void:
	if orbit:
		_orbit(delta)
	else:
		_update(delta, false)


func _orbit(delta: float) -> void:
	_angle += orbit_speed * delta
	var want := Vector3(sin(_angle) * orbit_radius, orbit_height, cos(_angle) * orbit_radius)
	global_position = global_position.lerp(want, 1.0 - exp(-2.0 * delta))
	# aim a bit LEFT of the middle, so the wrestlers sit on the right half of the
	# screen (the menu panel covers the left half)
	var right := Vector3(cos(_angle), 0.0, -sin(_angle))
	_target = _target.lerp(Vector3.UP * 1.1 - right * orbit_aim_left, 1.0 - exp(-2.0 * delta))
	look_at(_target, Vector3.UP)


func _update(delta: float, snap: bool) -> void:
	var players := get_tree().get_nodes_in_group("players")
	var mid := Vector3.ZERO
	var sep := 3.0
	if players.size() >= 2:
		var a: Vector3 = players[0].global_position
		var b: Vector3 = players[1].global_position
		mid = Vector3((a.x + b.x) * 0.5, 0.0, (a.z + b.z) * 0.5)
		sep = Vector2(a.x - b.x, a.z - b.z).length()
	mid = mid.limit_length(4.0)          # don't wander off the field
	var dist := clampf(5.0 + sep * 1.2, min_distance, max_distance)
	var p := deg_to_rad(pitch_deg)
	var want := mid + Vector3(0, sin(p) * dist + 1.0, cos(p) * dist)
	var k := 1.0 if snap else 1.0 - exp(-follow_speed * delta)
	global_position = global_position.lerp(want, k)
	_target = _target.lerp(mid + Vector3.UP * 0.9, k)
	look_at(_target, Vector3.UP)

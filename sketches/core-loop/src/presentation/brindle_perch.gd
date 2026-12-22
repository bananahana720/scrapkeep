extends Node3D

# Brindle works the overhead travelling hoist from a suspended chair.
# Pick a point over the rolling line and let the trolley swing through
# corners. Never move the player, aim or any attack with the trolley.
const Parts := preload("res://src/presentation/brindle_parts.gd")
const CHAIR := preload("res://assets/models/world_one/fd_chair.glb")
const Polar := preload("res://src/presentation/brindle_polar.gd")
const Rider := preload("res://src/presentation/brindle_rider.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const SIDE := 6.6
const AHEAD := 8.6
const SIZE := Rider.SEATED_SCALE
var _crane := Polar.new()
var _empty_time := 0.0
var _man := Rider.new()
var _side := 1.0
var _started := false
var _height := 0.0
var _reach := 0.0
var _time := 0.0
var _warn := 0.0
var _arena
var _lamp := Palette.unshaded(Palette.AMBER)


func build(arena, ship: Node3D, iron: Material) -> void:
	_arena = arena
	name = "TravellingChair"
	var seated := ship.find_child("Admiral", true, false) as Node3D
	if seated != null:
		seated.hide()
	add_child(_man)
	_man.name = "Signalman"
	_man.position = Vector3.DOWN * 0.2
	_man.scale = Vector3.ONE * SIZE
	Parts.mount(self, CHAIR, _lamp)
	Cover.register_hull(self)
	add_child(_crane)
	_crane.build(arena.global_position, iron)


# An arena without a ship never builds its chair, so the rider and the crane are still loose.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for part: Node in [_man, _crane]:
			if is_instance_valid(part) and part.get_parent() == null:
				part.free()


func warn(seconds: float) -> void:
	_warn = seconds


func occupied(aboard: bool) -> void:
	_man.visible = aboard
	_empty_time = 0.0


func travel(ball: Vector3, camera: Camera3D, delta: float) -> void:
	if camera == null or not visible:
		return
	if not _man.visible:
		_empty_time += delta
		var swing := 0.0 if MotionPrefs.reduced_motion else sin(2.7 * _empty_time) * exp(-0.36 * _empty_time)
		var parked := _crane.follow(global_position, delta, true)
		parked.y = lerpf(global_position.y, _arena.global_position.y + 13.0, 1.0 - exp(-delta * 1.3))
		# The previous roll tilts local X upward. Feeding it back into
		# the suspension height would lift the chair on every tick.
		var lateral := global_basis.x.slide(Vector3.UP).normalized()
		global_position = parked + lateral * swing * 2.1
		rotation.z = 0.16 * swing
		_crane.rig(self)
		return
	var right := camera.global_basis.x.slide(Vector3.UP).normalized()
	var forward := Vector3.UP.cross(right)
	if not _started:
		_side = -1.0 if (ball - _arena.global_position).dot(right) > 0 else 1.0
	_time += delta
	_warn = maxf(0.0, _warn - delta)
	var hoist := 0.0 if MotionPrefs.reduced_motion else sin(_time * 1.9)
	_height = lerpf(_height, 3.75 if _warn > 0.0 else 5.1, minf(1.0, delta * 6.0))
	_reach = lerpf(_reach, AHEAD if _warn > 0.0 else AHEAD + 4.0, minf(1.0, delta * 5.0))
	var station := ball + right * _side * (SIDE + hoist) + forward * _reach
	var hook := _crane.follow(station, delta, false)
	var y := maxf(ball.y + _height + 0.45 * hoist, _arena.ground(hook) + 2.0)
	var before := global_position
	y = minf(y, _arena.global_position.y + 15.0)
	hook.y = move_toward(before.y, y, delta * 19.0) if _started else y
	global_position = hook
	var facing := (ball - global_position).slide(Vector3.UP)
	if facing.length_squared() > 0.1:
		global_basis = Basis.looking_at(facing)
	if _started and not MotionPrefs.reduced_motion:
		var lean := (global_position - before).dot(global_basis.x) / maxf(delta, 0.001)
		rotate_object_local(Vector3.BACK, clampf(lean * 0.003, -0.13, 0.13))
	_started = true
	_crane.rig(self)
	_man.signal_order(_warn, _side)
	_lamp.albedo_color = Palette.HAZARD if _warn > 0.0 else Palette.BRASS

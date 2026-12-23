extends Node

# Shots do not count on this Warden, and neither does the hook. Where one meets the drawn drum it glances off:
# a grey spark and a dull tick. The drum hangs still, because it only swings from a blow.

signal ticked(at: Vector3)

const Dam := preload("res://src/combat/warden_dam.gd")
const Fx := preload("res://src/presentation/fx_library.gd")

# Automatic weapons do not rattle.
const PAUSE := 0.15
# About as fast as the pilots' shots fly.
const FLIGHT := 130.0
const SPARKS := 5
const GREY := Color("8d9499")
# World and enemies: what stands in the way takes the shot.
const IN_THE_WAY := 5

var _w
var _drum: Node3D
var _sound: Callable
var _since := PAUSE
# Shots on their way: seconds left and the place on the drum.
var _coming: Array[Dictionary] = []


func build(w, drum: Node3D, sound: Callable) -> void:
	_w = w
	_drum = drum
	_sound = sound
	if w.fleet == null:
		return
	w.fleet.events().shot_fired.connect(func(_weapon: String, from: Vector3, to: Vector3): _meets(from, to, FLIGHT))


func pose(dt: float) -> void:
	_since += dt
	for shot in _coming:
		shot.left -= dt
	for shot in _coming.filter(func(shot): return shot.left <= 0.0):
		_tick(_drum.global_position + shot.at)
	_coming.assign(_coming.filter(func(shot): return shot.left > 0.0))


# The rope flies to `at` and drops. On the drum's shell it finds nothing to hold and glances off as well.
func hook(at: Vector3, seconds: float) -> void:
	var ctx = _w.fleet.ctx
	var ball: Vector3 = ctx.player.shown_position()
	if ctx.root.get("presentation") != null:
		ctx.root.presentation.line_view.throw_to(at, seconds)
	_meets(ball, at + ball.direction_to(at) * 0.2, ball.distance_to(at) / seconds)


func _meets(from: Vector3, to: Vector3, speed: float) -> void:
	# The torn-off drum outlives its Warden.
	if not is_instance_valid(_w) or _w.hp <= 0.0:
		return
	var at := _crossing(from, to)
	if not at.is_finite():
		return
	var ray := PhysicsRayQueryParameters3D.create(from, at, IN_THE_WAY)
	if _w.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		_coming.append({"left": from.distance_to(at) / speed, "at": at - _drum.global_position})


# Where the line from `from` to `to` enters the drum, or infinity.
func _crossing(from: Vector3, to: Vector3) -> Vector3:
	var hit := Geometry3D.segment_intersects_sphere(from, to, _drum.global_position, Dam.CORE_RADIUS)
	return hit[0] if not hit.is_empty() else Vector3.INF


func _tick(at: Vector3) -> void:
	if _since < PAUSE:
		return
	_since = 0.0
	Fx.burst(_drum, "brass_spark", at, SPARKS, GREY, _drum.global_position.direction_to(at), true)
	_sound.call("anchor_clunk", at, 1.4)
	ticked.emit(at)

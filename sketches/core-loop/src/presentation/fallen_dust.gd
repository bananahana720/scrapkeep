extends Node3D

# The dust round a beaten Warden while his body sinks away: many small breaths low on the ground, in the ground's own
# colour. Each keeps off the ball and out of the view of it, so the ball and the ways out stay in sight.

const SteamPuff := preload("res://src/world/steam_puff.gd")
# On the warm list of every park. A fall changes only its colour.
const LOOK := preload("res://assets/park/fallen_dust.tres")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const BREATHS := 22
# The size a breath is asked for, and how far its cards then reach from its middle at most.
const SIZE := 1.35
const REACH := 0.9
const RISE_M := 1.3
# They do not all come at once.
const STAGGER_S := 0.15
const LIFE_S := SteamPuff.LIFE_S + STAGGER_S
const GOLDEN := 2.399963
# No breath comes nearer to the ball than this. Over the next metres it has only part of its size.
const BALL_FREE_M := 3.0
const EASE_M := 1.5

var _player
var _breaths := []
var _age := 0.0


# box: the body as it lies. ground: the height of the ground at a place, for where nothing solid is found below.
func rise(box: AABB, colour: Color, ground: Callable) -> void:
	var paint: ShaderMaterial = LOOK.duplicate()
	paint.set_shader_parameter("tint", Color(colour, 1.0))
	var middle := box.get_center()
	for i in BREATHS:
		# From the inside of his outline to a little beyond it, evenly spread.
		var out := Vector2.from_angle(i * GOLDEN) * lerpf(0.45, 1.05, float(i) / (BREATHS - 1))
		var at := Vector3(middle.x + out.x * box.size.x * 0.5, box.end.y, middle.z + out.y * box.size.z * 0.5)
		at.y = _floor(at, ground)
		# His middle is the ceiling. Where that is low, the breath is small.
		var room := middle.y - at.y
		var size := minf(SIZE, room / (REACH * 2.0))
		if size < 0.2:
			continue
		var puff := SteamPuff.new(size, at.y)
		puff.material_override = paint
		puff.visible = false
		add_child(puff)
		var reach := size * REACH
		_breaths.append({"puff": puff, "size": size, "low": at + Vector3.UP * reach * 0.5,
				"rise": minf(RISE_M, room - reach * 1.5), "wait": STAGGER_S * fposmod(i * 0.618034, 1.0)})
	_place()


# The ball no breath may crowd or hide.
func keep_off(player) -> void:
	_player = player


# The breaths in the picture now: their middle and how far they reach at most.
func shown() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for breath in _breaths:
		if is_instance_valid(breath.puff) and breath.puff.visible:
			out.append({"at": breath.puff.global_position, "reach": float(breath.puff.get_instance_shader_parameter("size")) * REACH})
	return out


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFE_S:
		queue_free()
		return
	for breath in _breaths:
		if _age > breath.wait and is_instance_valid(breath.puff) and not breath.puff.step(minf(delta, _age - breath.wait)):
			breath.puff.queue_free()
	_place()


func _place() -> void:
	var camera := get_viewport().get_camera_3d()
	for breath in _breaths:
		if not is_instance_valid(breath.puff) or breath.puff.is_queued_for_deletion():
			continue
		var puff: SteamPuff = breath.puff
		var share := clampf((_age - breath.wait) / SteamPuff.LIFE_S, 0.0, 1.0)
		puff.global_position = breath.low + Vector3.UP * breath.rise * share
		var free := 1.0
		if _player != null:
			free = room_for(puff.global_position, breath.size * REACH, _player.shown_position(),
					camera.global_position if camera != null else _player.shown_position())
		puff.visible = _age > breath.wait and free > 0.0
		puff.set_instance_shader_parameter("size", breath.size * free)


# How much of its size a breath may have here: nothing beside the ball or between the ball and the eye.
static func room_for(at: Vector3, reach: float, ball: Vector3, eye: Vector3) -> float:
	var beside := at.distance_to(ball) - reach - BALL_FREE_M
	var before := at.distance_to(Geometry3D.get_closest_point_to_segment(at, ball, eye)) - reach - Tuning.RADIUS
	return smoothstep(0.0, EASE_M, minf(beside, before))


# What the ball would roll on at this place: a floor built over the ground counts.
func _floor(at: Vector3, ground: Callable) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 60.0, Augments.WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() else ground.call(at.x, at.z)

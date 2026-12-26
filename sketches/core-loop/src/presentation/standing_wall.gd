extends Node
## A deck stood on its side hides the whole yard once it comes between the lens and the ball. It then fades out down to
## the ball's middle, and a strip along the ground still says that a wall is there. With both on one side it is whole.
## Only its paint changes: what is solid stays, and so does the camera.

const Iron := preload("res://src/presentation/riveted_iron.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")

## A deck banked this far is a wall.
const STANDS_DEG := 45.0
const FADE_S := 0.2
## The wall comes back once a lens this far to any side, or this far behind, would have a clear line to the ball too.
const CLEAR_M := 1.5
## The strip that stays: the middle of a ball on the ground, however high the ball is.
const STRIP_M := 1.1
## Steps of the swept path from one outline to the next. The line only has to know the side.
const STRIDE := 3

## Whether it stands between the two, how much of it has faded out and the height below which it stays.
var hides := false
var away := 0.0
var strip_y := 0.0
var _faces := PackedVector3Array()
var _box: AABB
var _works: Node3D
var _ground: Callable
var _paints: Array[ShaderMaterial] = []


static func stands(row: Dictionary) -> bool:
	return row.get("kind", "") == "channel" and row.get("legs", []).any(
		func(leg: Array) -> bool: return leg.size() > 5 and absf(leg[5]) >= STANDS_DEG)


## Watches over `part`, which draws `row`, while `works` knows the ball.
func watch(works: Node3D, row: Dictionary, part: Node3D, ground: Callable) -> void:
	_works = works
	_ground = ground
	_outline(PipeSweep.frames(row))
	var own := {}
	for view: GeometryInstance3D in part.find_children("*", "GeometryInstance3D", true, false):
		var worn := view.material_override if view.material_override == Iron.bleached() else Iron.steel()
		if not own.has(worn):
			own[worn] = worn.duplicate()
			_paints.append(own[worn])
		view.material_override = own[worn]
	# After the camera has moved.
	process_priority = 100


func _outline(path: Array) -> void:
	var before := PackedVector3Array()
	for i in range(0, path.size() + STRIDE - 1, STRIDE):
		var line := PipeSweep.section(path[mini(i, path.size() - 1)])
		var foot := line.size() / 2
		var now := PackedVector3Array([line[0], line[foot - 1], line[foot], line[-1]])
		for k in 3 if not before.is_empty() else 0:
			_faces.append_array([before[k], now[k], now[k + 1], before[k], now[k + 1], before[k + 1]])
		before = now
	_box = AABB(_faces[0], Vector3.ZERO)
	for p in _faces:
		_box = _box.expand(p)


func _process(delta: float) -> void:
	var rider: Node3D = _works.rider()
	var camera := get_viewport().get_camera_3d()
	if camera == null or rider == null or not is_instance_valid(rider):
		return
	look(camera.global_position, rider.shown_position(), delta)


func look(lens: Vector3, ball: Vector3, delta: float) -> void:
	hides = between(lens, ball) or (hides and _nearly_between(lens, ball))
	var goal := 1.0 if hides else 0.0
	if away == 0.0 and goal == 0.0:
		return
	away = move_toward(away, goal, delta / FADE_S)
	strip_y = minf(ball.y, float(_ground.call(ball.x, ball.z)) + STRIP_M)
	for paint in _paints:
		paint.set_shader_parameter("stands_aside", Vector2(away, strip_y))


## Whether the wall parts the two: a line that goes through it twice ends on the side it began.
func between(lens: Vector3, ball: Vector3) -> bool:
	if _box.intersects_segment(lens, ball) == null:
		return false
	var through := 0
	for i in range(0, _faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(lens, ball, _faces[i], _faces[i + 1], _faces[i + 2]) != null:
			through += 1
	return through % 2 == 1


func _nearly_between(lens: Vector3, ball: Vector3) -> bool:
	var back := (lens - ball).normalized() * CLEAR_M
	var aside := back.cross(Vector3.UP).normalized() * CLEAR_M
	for shift: Vector3 in [back, aside, -aside, Vector3.UP * CLEAR_M, Vector3.DOWN * CLEAR_M]:
		if between(lens + shift, ball):
			return true
	return false

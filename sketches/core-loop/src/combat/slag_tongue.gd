extends Node3D
# Melted slag that runs out over the ground and lies there. It burns whoever is on it, whatever side they are on, and it
# cools from its edges: what no longer glows no longer burns.

const Telegraph := preload("res://src/combat/telegraph.gd")
const Reach := preload("res://src/combat/reach.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")
const SHADER := preload("res://assets/shaders/slag.gdshader")

const ROWS := 20
const ACROSS := 4
const LIES_OVER := 0.07
const RUNS_MPS := 14.0
const BURNS_S := 4.0
# So much of its width is still hot at the end.
const NARROW := 0.35
const SINKS_S := 1.0
# A ball whose middle is higher than this over the slag has jumped it.
const REACH := 1.55
const PACK_EVERY_S := 0.6

signal burned(hard: bool, out: Vector3)
# Time to ask who of its own crew lies in it.
signal burns_crew

var from := Vector3.ZERO
var heading := Vector3.FORWARD
var length := 10.0
var width := 2.6
var age := -1.0
# Where the ball is. The slag asks on every tick, however seldom its machine is stepped.
var ball: Callable
var _terrain: Object
# The floor its warning covered: over a ledge or behind a wall there was no mark, so no slag lies there.
var _reach := Reach.new()
var _floor := HotFloor.new()
var _touched := false
var _pack_wait := 0.0
var _mesh := MeshInstance3D.new()
var _look := ShaderMaterial.new()


func _init() -> void:
	top_level = true
	visible = false
	_look.shader = SHADER
	_mesh.material_override = _look
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


func _ready() -> void:
	set_physics_process(false)


func run_out(terrain_ref: Object, mark: Telegraph, metres: float, across: float) -> void:
	_terrain = terrain_ref
	from = mark.center
	heading = mark.dir
	_reach.lay(mark.descriptor(), _ground)
	length = metres
	width = across
	age = 0.0
	_floor = HotFloor.new()
	_touched = false
	_pack_wait = 0.0
	global_transform = Transform3D(Basis.IDENTITY, from)
	_lay()
	visible = true
	set_physics_process(true)
	_draw()


func _ground(point: Vector3) -> float:
	return Telegraph.ground_under(_terrain, point)


func stop() -> void:
	age = -1.0
	visible = false
	set_physics_process(false)


# It burns nobody any more, and sinks away.
func cool() -> void:
	if lies():
		age = maxf(age, BURNS_S)


# Its machine is gone. It burns nobody any more, sinks away and frees itself.
func go_cold(world: Node) -> void:
	ball = Callable()
	age = maxf(age, BURNS_S)
	reparent(world)


func lies() -> bool:
	return age >= 0.0


func front() -> float:
	return minf(length, age * RUNS_MPS)


# How much of its width burns, 0 to 1.
func hot_share() -> float:
	if age < 0.0 or age >= BURNS_S:
		return 0.0
	return lerpf(1.0, NARROW, smoothstep(0.25, 1.0, age / BURNS_S))


func contains(point: Vector3) -> bool:
	var flat := (point - from) * Vector3(1.0, 0.0, 1.0)
	var along := flat.dot(heading)
	if hot_share() <= 0.0 or along < 0.0 or along > front():
		return false
	var above: float = point.y - _ground(point)
	return _reach.reaches(point, _ground) and (flat - heading * along).length() <= width * 0.5 * hot_share() and above > -1.0 and above <= REACH


func _physics_process(delta: float) -> void:
	age += delta
	if age >= BURNS_S + SINKS_S:
		stop()
		if not ball.is_valid():
			queue_free()
		return
	_draw()
	if not ball.is_valid():
		return
	var at: Vector3 = ball.call()
	var on := contains(at)
	if on and not _touched:
		_touched = true
		burned.emit(true, _out(at))
	elif _floor.step(delta, on):
		burned.emit(false, _out(at))
	_pack_wait -= delta
	if _pack_wait <= 0.0 and hot_share() > 0.0:
		_pack_wait = PACK_EVERY_S
		burns_crew.emit()


# The short way off it.
func _out(at: Vector3) -> Vector3:
	var side := heading.cross(Vector3.UP)
	return side * (1.0 if (at - from).dot(side) >= 0.0 else -1.0)


func _draw() -> void:
	_look.set_shader_parameter("front", front())
	_look.set_shader_parameter("hot_half", maxf(hot_share(), 0.0))
	_look.set_shader_parameter("heat", 1.0 - 0.55 * clampf(age / BURNS_S, 0.0, 1.0))
	_look.set_shader_parameter("flow", clampf(1.0 - front() / length, 0.0, 1.0))
	_mesh.position.y = -0.25 * clampf((age - BURNS_S) / SINKS_S, 0.0, 1.0)


func _lay() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := heading.cross(Vector3.UP)
	for row in ROWS + 1:
		for col in ACROSS + 1:
			var x := lerpf(-1.0, 1.0, float(col) / ACROSS)
			var y := length * row / ROWS
			var at := from + heading * y + side * x * width * 0.5
			at.y = _ground(at) + LIES_OVER
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(x, y))
			tool.add_vertex(at - from)
	for row in ROWS:
		for col in ACROSS:
			var x := lerpf(-1.0, 1.0, (col + 0.5) / ACROSS)
			if not _reach.reaches(from + heading * length * (row + 0.5) / ROWS + side * x * width * 0.5, _ground):
				continue
			var i := row * (ACROSS + 1) + col
			for corner: int in [i, i + 1, i + ACROSS + 1, i + 1, i + ACROSS + 2, i + ACROSS + 1]:
				tool.add_index(corner)
	_mesh.mesh = tool.commit()

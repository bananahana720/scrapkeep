extends Node3D

# What the hall shows of the goal and of the win: the light that runs out along the floor from the
# last bolt, and the way out that opens with the win.

const Palette := preload("res://src/core/palette.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Stage := preload("res://src/boss/waking_stage.gd")
const Machine := preload("res://src/presentation/arena_waking_machine.gd")

# The deck is level this far out. There the light ends.
const LEVEL := 30.0
const RUN_SECONDS := 1.1
const BRIGHT := 0.9
# Outside of the lip a dark walk runs round to the rock, or the eye behind a ball on the bank looks
# down into nothing. It is only drawn, a plain dark like the depth of a
# shaft and nothing to roll on. It opens round the ball, and it ends in the rock.
const WALK_ENDS := 61.0
# The way out stands where the bank begins, turned to the middle, and lets a ball through this wide and this high.
const DOOR_HALF := 4.8
const DOOR_HIGH := 7.0
# It opens at least this far from where the ball rolls by itself, so nobody leaves without wanting to.
const ASIDE := 12.0

var _wave: MeshInstance3D
var _paint: StandardMaterial3D
var _since := INF
var _door: Node3D
var _walk: MeshInstance3D
var _walk_up := 0.0


func _init() -> void:
	name = "WakingWin"
	_paint = Palette.unshaded(Color(Color("ffd89a"), 0.0))
	_paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_paint.vertex_color_use_as_albedo = true
	_wave = MeshInstance3D.new()
	_wave.name = "FloorLight"
	_wave.mesh = _ring_mesh([[0.55, 0.0], [0.93, 1.0], [1.0, 0.0]])
	_wave.material_override = _paint
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wave)
	_wave.hide()


# From the lip `from` out, `up` over the deck.
func lay_walk(from: float, up: float) -> void:
	_walk_up = up
	_walk = MeshInstance3D.new()
	_walk.name = "RimWalk"
	_walk.mesh = _ring_mesh([[from, 1.0], [WALK_ENDS, 1.0]])
	_walk.material_override = ClearViewProps.material(Palette.unshaded(Color("090c11")))
	_walk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_walk)


# The walk lies round the floor that is on top.
func seat_walk(deck: float) -> void:
	_walk.position.y = deck + _walk_up


# From the foot of the bolt, in the tick of the blow.
func run_light(from: Vector3) -> void:
	_wave.position = from * Vector3(1, 0, 1) + Vector3.UP * 0.3
	_since = 0.0
	_show_light()


func _physics_process(delta: float) -> void:
	if _since < RUN_SECONDS:
		_since += delta
		_show_light()


func _show_light() -> void:
	var u := clampf(_since / RUN_SECONDS, 0.0, 1.0)
	_wave.visible = u < 1.0
	var reach := LEVEL + Vector2(_wave.position.x, _wave.position.z).length()
	_wave.scale = Vector3(1, 0, 1) * lerpf(2.0, reach, u) + Vector3.UP
	_paint.albedo_color.a = Guard.alpha(BRIGHT) * (1.0 - u * u)


func light_reach() -> float:
	return _wave.scale.x if _wave.visible else 0.0


# Where the way out may stand: on the bank, in the picture if it can be, off the way the ball
# goes by itself and clear of the machine.
static func door_place(ball: Vector3, travel: Vector3, gaze: Vector3, machine: Vector3, far: float) -> Vector3:
	var path := Stage.roll_on(ball, travel, 4.0)
	var best := Vector3.BACK * far
	var most := -INF
	for i in 24:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / 24.0)
		var at := way * far
		var near := INF
		for p in path:
			near = minf(near, p.distance_to(Vector2(at.x, at.z)))
		var seen := ((at - ball) * Vector3(1, 0, 1)).normalized().dot(gaze)
		var worth := seen + minf(near / ASIDE, 1.0) * 3.0 + minf(at.distance_to(machine * Vector3(1, 0, 1)) / 14.0, 1.0)
		if worth > most:
			most = worth
			best = at
	return best


func open_door(at: Vector3) -> void:
	_door = Node3D.new()
	_door.name = "WayOut"
	add_child(_door)
	_door.position = at
	_door.rotation.y = atan2(at.x, at.z)
	var frame := (Machine.take_model("waking_chute") as PackedScene).instantiate() as Node3D
	_door.add_child(frame)
	var cream := Palette.solid(Color("e6d6a8"), 0.95)
	cream.cull_mode = BaseMaterial3D.CULL_DISABLED
	var iron := Palette.solid(Color("4a443c"), 0.0)
	# Three arrowheads on the deck lead in. They say the same without colour.
	for side: float in [-1.0, 1.0]:
		for k in 3:
			_bar(Vector3(2.4, 0.08, 0.55), Vector3(side * 0.85, 0.12, -5.0 - k * 1.9), cream).rotation.y = side * 0.7
		_bar(Vector3(0.6, DOOR_HIGH, 0.6), Vector3(side * (DOOR_HALF + 0.5), DOOR_HIGH * 0.5, 0.0), iron)
	_bar(Vector3(DOOR_HALF * 2.0 + 1.6, 0.6, 0.7), Vector3(0, DOOR_HIGH, 0), cream)
	var lamp := MeshInstance3D.new()
	var glass := SphereMesh.new()
	glass.radius = 0.7
	glass.height = 1.4
	lamp.mesh = glass
	lamp.material_override = Palette.solid(Palette.AMBER, 1.6)
	lamp.position = Vector3(0, DOOR_HIGH - 0.8, -0.3)
	_door.add_child(lamp)
	# The eye follows the ball through it, so it opens round the ball like everything large in the hall.
	ClearViewProps.mark(_door)


func _bar(size: Vector3, at: Vector3, paint: Material) -> MeshInstance3D:
	var bar := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	bar.mesh = box
	bar.material_override = paint
	bar.position = at
	_door.add_child(bar)
	return bar


func door_at() -> Vector3:
	return _door.global_position + Vector3.UP * 3.0 if is_instance_valid(_door) else Vector3.INF


# The ball rolls out through the open door. One that only passes along the bank stays.
func passed(ball: Vector3, travel: Vector3) -> bool:
	if not is_instance_valid(_door):
		return false
	var there := _door.transform.affine_inverse() * ball
	return absf(there.x) < DOOR_HALF and there.z > -1.0 and there.y < DOOR_HIGH and travel.dot(_door.basis.z) > 0.6 * travel.length()


# A flat ring from [how far out, how much paint] to the next.
static func _ring_mesh(rings: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 72
	for i in steps:
		var a := Vector3.BACK.rotated(Vector3.UP, TAU * i / steps)
		var b := Vector3.BACK.rotated(Vector3.UP, TAU * (i + 1) / steps)
		for k in rings.size() - 1:
			var near: Array = rings[k]
			var far: Array = rings[k + 1]
			for corner: Array in [[a, near], [b, far], [a, far], [a, near], [b, near], [b, far]]:
				st.set_color(Color(1, 1, 1, corner[1][1]))
				st.add_vertex(corner[0] * corner[1][0])
	st.generate_normals()
	return st.commit()

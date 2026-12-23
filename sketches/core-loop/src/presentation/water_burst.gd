extends Node3D

# Water that bursts up through a floor: a column, a skirt that runs out from it, drops, and a wet patch that dries. It is
# only to be seen and heard. Everything is built with the node, so a burst in a fight builds nothing.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const LOOK := preload("res://src/world/water_burst.gdshader")

const AT_ONCE := 2
# It is this old when it is first drawn, so the picture of the hit already shows it standing.
const FIRST_S := 0.03
const STANDS_S := 1.0
const DRIES_S := 6.0
const PARTS: Array[String] = ["Column", "Skirt", "Wet"]
# No side of a face is wider than half a ball where the skirt lies flat and widest.
const ROUND: Array[int] = [40, 48, 28]
const UP: Array[int] = [18, 12, 6]
const REACH_M := 16.0


class Burst:
	extends Node3D
	var age := INF
	var looks: Array[ShaderMaterial] = []


var _bursts: Array[Burst] = []


func _init() -> void:
	name = "WaterBurst"
	var meshes := range(PARTS.size()).map(func(part: int): return _grid(ROUND[part], UP[part]))
	for i in AT_ONCE:
		var burst := Burst.new()
		burst.visible = false
		for part in PARTS.size():
			var look := ShaderMaterial.new()
			look.shader = LOOK
			look.set_shader_parameter("part", part)
			look.set_shader_parameter("dries_s", DRIES_S)
			burst.looks.append(look)
			var view := MeshInstance3D.new()
			view.name = PARTS[part]
			view.mesh = meshes[part]
			view.material_override = look
			view.custom_aabb = AABB(Vector3(-REACH_M, -2.0, -REACH_M), Vector3(REACH_M * 2.0, REACH_M, REACH_M * 2.0))
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			burst.add_child(view)
		_bursts.append(burst)
		add_child(burst)


# `at` lies on the floor, in world space. `radius` is how far the skirt runs, in metres.
func burst(at: Vector3, radius := 5.0) -> void:
	var next := _bursts[0]
	for each in _bursts:
		if each.age > next.age:
			next = each
	next.age = FIRST_S
	next.visible = true
	next.global_position = at
	for look in next.looks:
		look.set_shader_parameter("radius_m", radius)
		look.set_shader_parameter("luck", fposmod(at.x * 0.137 + at.z * 0.311, 1.0))
		look.set_shader_parameter("runs", 0.0 if MotionPrefs.reduced_motion else 1.0)
		look.set_shader_parameter("pale", FlashGuard.spike(0.45, 1.0))
	_show(next)
	WorldFx.fire("water_burst", at)


func clear() -> void:
	for each in _bursts:
		each.age = INF
		each.visible = false


# How many still stand or fall. A patch that dries does not count.
func standing() -> int:
	return _bursts.filter(func(b: Burst) -> bool: return b.age < STANDS_S).size()


func _process(delta: float) -> void:
	for each in _bursts:
		if each.visible:
			each.age += delta
			_show(each)


func _show(each: Burst) -> void:
	each.visible = each.age < DRIES_S
	for part in PARTS.size():
		(each.get_child(part) as MeshInstance3D).visible = part == 2 or each.age < STANDS_S
		each.looks[part].set_shader_parameter("age", each.age)


# The shader places every point by its UV.
static func _grid(sides: int, rows: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rows + 1:
		for j in sides + 1:
			st.set_uv(Vector2(float(j) / sides, float(i) / rows))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(TAU * j / sides), float(i) / rows, sin(TAU * j / sides)))
			if i > 0 and j > 0:
				var b := i * (sides + 1) + j
				var a := b - sides - 1
				for index in [a - 1, a, b, b, b - 1, a - 1]:
					st.add_index(index)
	return st.commit()

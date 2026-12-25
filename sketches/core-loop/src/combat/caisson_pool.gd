extends Node3D

# A film of water over the floor of a cave (assets/shaders/cave_pool.gdshader). It is wherever its level stands over the
# ground, so it draws back into puddles as the level falls. The ball leaves rings and drops here as in the Pit's pools.
# Only seen: nothing here is solid.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const PoolRings := preload("res://src/core/pool_rings.gd")
const PAINT := preload("res://assets/shaders/cave_pool.gdshader")
# A shaft of daylight that stands in the room joins this group, see cave_vault.gd.
const BEAMS := &"daylight_shafts"
const FILM_M := 0.05
const RINGS_OUT := 26
const SPOKES := 64

static var _shown: Node3D

var level := 0.0

var _ground: Callable
var _reach := 0.0
var _island := 0.0
var _skin := ShaderMaterial.new()
var _rings := PoolRings.new()
var _mirrors := false


static func reset_for_tests() -> void:
	_shown = null


# The ball is at `at` with this speed. True where it stands in the water; there it leaves rings.
static func touch(at: Vector3, speed: float) -> bool:
	return is_instance_valid(_shown) and _shown.is_visible_in_tree() and _shown.enter(Vector2(at.x, at.z), speed)


func _enter_tree() -> void:
	_shown = self


func _exit_tree() -> void:
	if _shown == self:
		_shown = null
		PoolRings.still()


# Lies round this node's place, `reach` metres out from the edge of what stands in the middle, `metres` over its floor.
func lay(ground: Callable, island: float, reach: float, metres: float) -> void:
	_ground = ground
	_reach = reach
	_island = island
	_skin.shader = PAINT
	_skin.render_priority = -2
	_skin.set_shader_parameter("island_m", island)
	var view := MeshInstance3D.new()
	view.name = "Film"
	view.mesh = _film()
	view.material_override = _skin
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	_rise_to(metres)


func _ready() -> void:
	set_process(false)


# Metres of water over the middle of the floor. The first call comes when the ball is near, and by then the daylight stands.
func stand(metres: float) -> void:
	if not _mirrors:
		_mirrors = true
		_mirror_beams()
	if not is_equal_approx(metres, level):
		_rise_to(metres)


func _rise_to(metres: float) -> void:
	level = metres
	visible = level > 0.1
	_skin.set_shader_parameter("water_m", level)


func enter(at: Vector2, speed: float) -> bool:
	if depth_at(at) <= 0.0:
		_rings.leave()
		return false
	if not MotionPrefs.reduced_motion:
		_rings.roll(at, speed)
		set_process(true)
	return true


# Runs only while a ring is to be seen.
func _process(delta: float) -> void:
	if not _rings.step(delta):
		set_process(false)


# Metres of water over the ground, as cave_depth() of the shader has it. Below zero where it is dry.
func depth_at(at: Vector2) -> float:
	var p := at - Vector2(global_position.x, global_position.z)
	if level <= 0.1 or p.length() < _island or p.length() > _island + _reach:
		return -1.0
	return level - _rise(p) + 0.90 * (PoolRings.patch(p * 0.13 + Vector2.ONE * 3.7) - 0.5) \
		+ 0.34 * (PoolRings.patch(p * 0.47 + Vector2.ONE * 8.1) - 0.5) + 0.10 * (PoolRings.patch(p * 1.9) - 0.5)


func rings() -> Array[Vector4]:
	return _rings.rings


func _rise(p: Vector2) -> float:
	return float(_ground.call(global_position.x + p.x, global_position.z + p.y)) - global_position.y


func _mirror_beams() -> void:
	var from: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
	var way: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN]
	var shafts := get_tree().get_nodes_in_group(BEAMS)
	shafts.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _off(a) < _off(b))
	for i in mini(shafts.size(), 2):
		var at := to_local(shafts[i].global_position)
		from[i] = Vector4(at.x, at.y, at.z, float(shafts[i].get_meta("radius")))
		way[i] = -shafts[i].global_basis.y.normalized()
	_skin.set_shader_parameter("beam_from", from)
	_skin.set_shader_parameter("beam_way", way)


func _off(shaft: Node3D) -> float:
	return Vector2(shaft.global_position.x - global_position.x, shaft.global_position.z - global_position.z).length()


# Rings of quads that lie on the ground, closer together near the middle.
func _film() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS_OUT + 1:
		var out := _island - 0.4 + (_reach + 0.4) * ring / RINGS_OUT
		for spoke in SPOKES + 1:
			var p := Vector2.from_angle(TAU * spoke / SPOKES) * out
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, _rise(p) + FILM_M, p.y))
			if ring > 0 and spoke > 0:
				var corner := ring * (SPOKES + 1) + spoke
				for back: int in [SPOKES + 2, 0, SPOKES + 1, SPOKES + 2, 1, 0]:
					st.add_index(corner - back)
	return st.commit()

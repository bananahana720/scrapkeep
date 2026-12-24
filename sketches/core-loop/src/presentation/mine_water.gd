extends Node3D

# The pools of pit water that the ground's own shader paints (mine_ground.gdshaderinc) from the "brine" rows of a park's
# works. This lays the loose stones at their edge, knows for the ball where the water is, and sends the rings it leaves.
# Only seen: nothing here is solid.

const Rubble := preload("res://src/world/park/rubble.gd")
const PAINT := preload("res://assets/park/rubble.gdshader")

const CLOCK := &"mine_water_clock"
const RINGS := &"mine_water_rings"
# As in the shader.
const EDGE := 0.56
const RING_S := 2.4
const RING_EVERY_M := 3.4
const SOFT_MPS := 4.0
const HARD_MPS := 26.0
# Stones by the metre of shore, the levels they lie between, and how big they are.
const STONES_PER_M := 1.5
const SHORE := Vector2(0.47, 0.64)
const STONE_M := Vector2(0.12, 0.42)
const SEEN_M := 90.0
const STILL_SHARE := 0.35

# Under reduced motion the water moves slowly and carries no rings. game.gd sets it.
static var calm := false
static var _shown: Node3D

var _pools: Array[Dictionary] = []
# x, z, seconds old, how strong.
var _rings: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _next := 0
var _last := Vector2.INF
var _clock := 0.0


func setup(rows: Array, ground: Callable) -> void:
	name = "MineWater"
	for row: Dictionary in rows:
		if row.kind == "brine":
			_pools.append({"at": Vector2(row.at[0], row.at[1]), "half": Vector2(row.size[0], row.size[1]) * 0.5,
				"turn": -deg_to_rad(float(row.get("yaw_deg", 0.0)))})
	_lay_stones(ground)


static func reset_for_tests() -> void:
	calm = false
	_shown = null


func _enter_tree() -> void:
	_shown = self


func _exit_tree() -> void:
	if _shown == self:
		_shown = null
		RenderingServer.global_shader_parameter_set(RINGS, Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO))


# The ball is at `at` with this speed. True where it stands in open water; there it leaves rings.
static func touch(at: Vector3, speed: float) -> bool:
	return is_instance_valid(_shown) and _shown.is_visible_in_tree() and _shown.enter(Vector2(at.x, at.z), speed)


func enter(at: Vector2, speed: float) -> bool:
	if level_at(at) < EDGE:
		_last = Vector2.INF
		return false
	if not calm and speed >= SOFT_MPS and (_last == Vector2.INF or at.distance_to(_last) >= RING_EVERY_M):
		# The first ring is the splash of going in.
		var hard := lerpf(0.4, 1.0, clampf(inverse_lerp(SOFT_MPS, HARD_MPS, speed), 0.0, 1.0))
		_rings[_next] = Vector4(at.x, at.y, 0.0, hard * (1.0 if _last == Vector2.INF else 0.75))
		_next = (_next + 1) % _rings.size()
		_last = at
	return true


# The same number the shader works out for this place.
func level_at(at: Vector2) -> float:
	var pool := 0.0
	for row in _pools:
		pool = maxf(pool, 1.0 - ((at - row.at).rotated(row.turn) / row.half).length())
	if pool <= 0.0:
		return 0.0
	return pool + 0.26 * (_patch(at * 0.17 + Vector2.ONE * 9.3) - 0.5) + 0.09 * (_patch(at * 0.71 + Vector2.ONE * 4.1) - 0.5) + 0.03 * (_patch(at * 2.3) - 0.5)


func rings() -> Array[Vector4]:
	return _rings


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	_clock = fposmod(_clock + delta * (STILL_SHARE if calm else 1.0), 3600.0)
	var alive := false
	for i in _rings.size():
		if _rings[i].w > 0.0:
			alive = true
			_rings[i].z += delta
			if _rings[i].z >= RING_S:
				_rings[i] = Vector4.ZERO
	RenderingServer.global_shader_parameter_set(CLOCK, _clock)
	if alive:
		RenderingServer.global_shader_parameter_set(RINGS, Projection(_rings[0], _rings[1], _rings[2], _rings[3]))


func _lay_stones(ground: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	var stones: Array[Mesh] = []
	for k in 4 if not _pools.is_empty() else 0:
		stones.append(_stone(k))
	for row in _pools:
		var kinds: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
		var half: Vector2 = row.half
		var want := int(TAU * 0.44 * sqrt((half.x * half.x + half.y * half.y) * 0.5) * STONES_PER_M)
		for n in want * 12:
			if want == 0:
				break
			var at: Vector2 = row.at + (Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.25, 0.7) * half).rotated(-row.turn)
			var level := level_at(at)
			# They lie in drifts, not one by one along a line.
			if level < SHORE.x or level > SHORE.y or _patch(at * 0.55 + Vector2.ONE * 3.0) < rng.randf_range(0.3, 0.75):
				continue
			want -= 1
			var size := lerpf(STONE_M.x, STONE_M.y, rng.randf() ** 2.2)
			var lie := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))).scaled(Vector3.ONE * size)
			var off: Vector2 = at - row.at
			var y := float(ground.call(at.x, at.y)) - size * 0.12
			kinds[rng.randi() % 4].append_array([lie.x.x, lie.y.x, lie.z.x, off.x, lie.x.y, lie.y.y, lie.z.y, y, lie.x.z, lie.y.z, lie.z.z, off.y])
		for k in 4:
			if kinds[k].is_empty():
				continue
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = stones[k]
			many.instance_count = kinds[k].size() / 12
			many.buffer = kinds[k]
			var view := MultiMeshInstance3D.new()
			view.multimesh = many
			view.material_override = paint
			view.position = Vector3(row.at.x, 0.0, row.at.y)
			view.visibility_range_end = SEEN_M
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(view)


# One of the small stones that lie in every park, its longest side a metre.
static func _stone(kind: int) -> Mesh:
	var scene: Node = load(Rubble.KIT % Rubble.SMALL[kind]).instantiate()
	var view: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var kit := SurfaceTool.new()
	kit.append_from(view.mesh, 0, Transform3D(Basis.from_scale(Vector3.ONE / view.mesh.get_aabb().get_longest_axis_size()), Vector3.ZERO))
	scene.free()
	return kit.commit()


# world_patch() and world_grain() of world_surface.gdshaderinc.
static func _patch(p: Vector2) -> float:
	var cell := p.floor()
	var f := p - cell
	f = f * f * (Vector2.ONE * 3.0 - 2.0 * f)
	return lerpf(lerpf(_grain(cell), _grain(cell + Vector2.RIGHT), f.x), lerpf(_grain(cell + Vector2.DOWN), _grain(cell + Vector2.ONE), f.x), f.y)


static func _grain(cell: Vector2) -> float:
	var v := Vector3(cell.x, cell.y, cell.x) * Vector3(0.1031, 0.1030, 0.0973)
	v -= v.floor()
	v += Vector3.ONE * v.dot(Vector3(v.y, v.z, v.x) + Vector3.ONE * 33.33)
	return fposmod((v.x + v.y) * v.z, 1.0)

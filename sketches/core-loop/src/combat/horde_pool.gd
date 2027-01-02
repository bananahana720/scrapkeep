extends RefCounted

const LoosePaint := preload("res://src/core/loose_paint.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const Palette := preload("res://src/core/palette.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

const MAX_POOLED_ENEMIES_PER_KIND := 96
const MAX_POOLED_STATUS_RIGS := 64
const MAX_SCATTER_SHARDS := 80
const INITIAL_BATCH_SIZE := 128

const SCATTER_GRAVITY := 18.0
# As EnemyMotion.DULL_S: wreckage must not look like a machine that lives.
const SCATTER_DULL_S := Vector2(0.08, 0.4)
const SCATTER_SHRINK := 0.75
const SCATTER_SPECK := 0.01
const SCATTER_BOUNCE := 0.3
const SCATTER_SKID := 0.55
const SCATTER_SETTLE_SPEED := 0.8
const SCATTER_LAND_REST := 0.52
const SCATTER_SPIN_STILL := 0.01

const POOLABLE_KINDS := {
	"chaser": true,
	"swarm_remnant": true,
	"lobber": true,
	"mag_trapper": true,
	"bola_thrower": true,
	"hooker": true,
	"plated_brute": true,
	"netcaster": true,
	"deflector": true,
	"winch_drone": true,
	"gyro_jammer": true,
	"swatter": true,
	"ramp_flipper": true,
	"catch_trap": true,
}

class Shard:
	var pos: Vector3
	var vel: Vector3
	var spin: Vector3
	var turn: Basis
	var t: float
	var life: float
	var seconds: float
	var spin_down: bool
	var ground: Callable
	var has_ground: bool
	var landed: bool
	var on_land: Callable
	var color: Color
	var slot: int


var _root: Node3D
var _enemy_pools := {}
var _last_unit_slot := 0
var _status_rig_pool: Array = []

var _scatter_mmi: MultiMeshInstance3D
var _scatter_mm: MultiMesh
var _scatter_shards: Array[Shard] = []
var _scatter_free: Array[Shard] = []
var _scatter_mesh: ArrayMesh
var _scatter_space: Node3D

var _far_proxies := {}
var _proxy_meshes := {}
var _view_filtered := false


static func for_root(root_node: Node) -> RefCounted:
	if root_node != null and is_instance_valid(root_node) and root_node.has_meta("horde_pool"):
		return root_node.get_meta("horde_pool") as RefCounted
	return null


func setup(root_node: Node3D) -> void:
	_root = root_node
	if _root != null and is_instance_valid(_root):
		_root.set_meta("horde_pool", self)


func next_unit_slot() -> int:
	_last_unit_slot += 1
	return _last_unit_slot


func is_poolable_kind(kind: String) -> bool:
	return POOLABLE_KINDS.has(kind)


func acquire_enemy(kind: String) -> Node3D:
	if not POOLABLE_KINDS.has(kind):
		return null
	var list: Array = _enemy_pools.get(kind, [])
	while not list.is_empty():
		var enemy = list.pop_back()
		if is_instance_valid(enemy) and not (enemy as Node).is_queued_for_deletion():
			return enemy as Node3D
	return null


func recycle_enemy(kind: String, enemy: Node3D) -> bool:
	if _root == null or not is_instance_valid(_root):
		return false
	if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
		return false
	if enemy.has_method("is_dead") and not enemy.is_dead():
		return false
	if not POOLABLE_KINDS.has(kind):
		return false
	var list: Array = _enemy_pools.get(kind, [])
	if list.size() >= MAX_POOLED_ENEMIES_PER_KIND:
		enemy.queue_free()
		return false
	if enemy.has_method("reset_for_pool"):
		enemy.reset_for_pool()
	list.append(enemy)
	_enemy_pools[kind] = list
	return true


func acquire_status_rig() -> Node3D:
	while not _status_rig_pool.is_empty():
		var rig = _status_rig_pool.pop_back()
		if is_instance_valid(rig) and not (rig as Node).is_queued_for_deletion():
			return rig as Node3D
	return null


func release_status_rig(rig: Node3D) -> bool:
	if rig == null or not is_instance_valid(rig) or rig.is_queued_for_deletion():
		return false
	if _status_rig_pool.size() >= MAX_POOLED_STATUS_RIGS:
		return false
	rig.visible = false
	for child in rig.get_children():
		if child is Node3D:
			(child as Node3D).visible = false
	if rig.get_parent() != null:
		rig.get_parent().remove_child(rig)
	_status_rig_pool.append(rig)
	return true


func scatter_space() -> Node3D:
	if not is_instance_valid(_scatter_space):
		_scatter_space = Node3D.new()
		_scatter_space.name = "CrowdWreckage"
		_root.add_child(_scatter_space)
	return _scatter_space


func spawn_death_scatter(at: Vector3, direction: Vector3, count: int, seconds: float,
		style: String, land: Callable, tint: Color = Palette.RUST, scale := 1.0, finish := {}, on_land := Callable()) -> void:
	if _root == null or not is_instance_valid(_root):
		return
	_ensure_scatter_multimesh()
	var throw := Vector3(direction.x, 0.0, direction.z)
	throw = throw.normalized() if throw.length_squared() > 0.0001 else Vector3.ZERO
	var shard_count := clampi(count, 1, 6)
	var seed_hash := absi(hash(Vector3i(at.round())))
	var has_ground := land.is_valid()
	for i in shard_count:
		var rec: Shard
		if _scatter_shards.size() >= MAX_SCATTER_SHARDS:
			rec = _scatter_shards.pop_front()
		elif not _scatter_free.is_empty():
			rec = _scatter_free.pop_back()
		else:
			rec = Shard.new()
		var angle := TAU * (float(i) + float((seed_hash >> (i % 16)) % 7) / 14.0) / float(shard_count)
		var ca := cos(angle)
		var sa := sin(angle)
		var out := Vector3(ca, 0.0, sa)
		var shard_scale := scale * (1.0 - 0.13 * float(i % 4))
		var turn := Basis(Vector3(ca * shard_scale, 0.0, -sa * shard_scale), Vector3(0.0, shard_scale, 0.0), Vector3(sa * shard_scale, 0.0, ca * shard_scale))
		rec.pos = at + out * 0.34 + Vector3.UP * 0.2
		rec.vel = _throw_vel(style, out, throw)
		if not finish.is_empty():
			rec.vel = rec.vel * Vector3(finish.peel, finish.lift, finish.peel) + out * 1.8 + Vector3.UP * (2.4 if i == 0 else 0.6)
		rec.spin = _spin_vel(style, out) * (1.0 if i == 0 else 1.4)
		rec.on_land = on_land if i == 0 and has_ground else Callable()
		rec.turn = turn
		rec.t = 0.0
		rec.life = seconds + (SCATTER_LAND_REST if has_ground else 0.0)
		rec.seconds = seconds
		rec.spin_down = style == "spin_down"
		rec.ground = land
		rec.has_ground = has_ground
		rec.landed = false
		rec.color = tint
		rec.slot = -1
		_scatter_shards.append(rec)


var _scatter_accum := 0.0


# A splinter's paint so long after the break: dark and light stay apart, red and blue go.
static func dulled(paint: Color, t: float) -> Color:
	var light := paint.srgb_to_linear().get_luminance()
	var ash := 0.08 + 0.22 * light / (light + 0.2)
	return paint.lerp(Color(ash, ash, ash).linear_to_srgb(), smoothstep(SCATTER_DULL_S.x, SCATTER_DULL_S.y, t))


func step_scatter(delta: float) -> void:
	if _scatter_mm == null:
		return
	if _scatter_shards.is_empty():
		_scatter_accum = 0.0
		_scatter_mm.visible_instance_count = 0
		if _scatter_mmi != null:
			_scatter_mmi.visible = false
		return
	if _scatter_shards.size() > 4:
		_scatter_accum += delta
		if (Engine.get_physics_frames() % 3) != 0:
			return
		delta = _scatter_accum
		_scatter_accum = 0.0
	var write := 0
	for i in _scatter_shards.size():
		var shard := _scatter_shards[i]
		var t := shard.t + delta
		var life := shard.life
		if t >= life:
			if _scatter_free.size() < MAX_SCATTER_SHARDS:
				_scatter_free.append(shard)
			continue
		shard.t = t
		var has_ground: bool = shard.has_ground
		var seconds: float = shard.seconds
		var size := clampf((1.0 - t / life) / SCATTER_SHRINK, SCATTER_SPECK, 1.0) if not has_ground \
			else clampf((life - t) / (seconds * SCATTER_SHRINK), SCATTER_SPECK, 1.0)
		var turn: Basis = shard.turn
		if not shard.landed:
			var spin_mult := 3.0 if shard.spin_down else 1.0
			var spin: Vector3 = shard.spin * spin_mult
			if spin.length_squared() > 0.0:
				turn = turn.rotated(spin.normalized(), spin.length() * delta)
				shard.turn = turn
			var v: Vector3 = shard.vel
			v.y -= SCATTER_GRAVITY * delta
			var pos: Vector3 = shard.pos + v * delta
			if has_ground and v.y <= 0.0:
				var surface := float(shard.ground.call(pos.x, pos.z))
				var floor_y := surface + size * (absf(turn.x.y) * 0.45 + absf(turn.y.y) * 0.14 + absf(turn.z.y) * 0.34)
				if pos.y < floor_y:
					pos.y = floor_y
					if shard.on_land.is_valid() and v.y < -4.0:
						shard.on_land.call(Vector3(pos.x, surface, pos.z), v)
					shard.on_land = Callable()
					v.y = -v.y * SCATTER_BOUNCE if v.y < -SCATTER_SETTLE_SPEED else 0.0
					v.x *= SCATTER_SKID
					v.z *= SCATTER_SKID
					var next_spin: Vector3 = shard.spin * SCATTER_SKID
					shard.spin = next_spin if next_spin.length() > SCATTER_SPIN_STILL else Vector3.ZERO
					if v.y == 0.0 and v.x * v.x + v.z * v.z < 0.02 and shard.spin == Vector3.ZERO:
						v = Vector3.ZERO
						shard.landed = true
			shard.pos = pos
			shard.vel = v
		_scatter_mm.set_instance_transform(write, Transform3D(turn * size, shard.pos))
		if shard.slot != write or t - delta < SCATTER_DULL_S.y:
			_scatter_mm.set_instance_color(write, dulled(shard.color, t))
		if shard.slot != write:
			_scatter_mm.reset_instance_physics_interpolation(write)
			shard.slot = write
		if i != write:
			_scatter_shards[write] = shard
		write += 1
	_scatter_shards.resize(write)
	_scatter_mm.visible_instance_count = write
	if _scatter_mmi != null:
		_scatter_mmi.visible = write > 0


func cache_dressing(kind: String, pivot: Node3D) -> void:
	if _proxy_meshes.has(kind) or not is_instance_valid(pivot):
		return
	var shell := HordeSkin.new().capture(pivot)
	if shell != null:
		shell.resource_name = kind
		_proxy_meshes[kind] = shell


func has_dressing(kind: String) -> bool:
	return _proxy_meshes.has(kind)


# One distant machine of this kind for the warm-up, or null where the crowd keeps none.
func warm_proxy(kind: String) -> MultiMeshInstance3D:
	if not _proxy_meshes.has(kind):
		return null
	var batch := _new_batch(_proxy_meshes[kind], 1)
	batch.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	batch.multimesh.visible_instance_count = 1
	return batch


func present_proxies(crowded: bool) -> void:
	if _far_proxies.is_empty() or (not crowded and not _view_filtered):
		return
	var cam := _root.get_viewport().get_camera_3d() if crowded else null
	var planes: Array[Plane] = []
	if cam != null:
		planes = cam.get_frustum()
	_view_filtered = not planes.is_empty()
	for batch: InstanceBuffer in _far_proxies.values():
		batch.fit_view(planes)


func far_proxy_draw_count() -> int:
	var draws := 0
	for batch in _far_proxies.values():
		if is_instance_valid(batch) and batch.is_visible_in_tree() and batch.multimesh.visible_instance_count > 0:
			draws += batch.multimesh.mesh.get_surface_count()
	return draws


func pooled_enemy_count(kind := "") -> int:
	if kind != "":
		return (_enemy_pools.get(kind, []) as Array).size()
	var total := 0
	for k in _enemy_pools:
		total += (_enemy_pools[k] as Array).size()
	return total


func pooled_status_rig_count() -> int:
	return _status_rig_pool.size()


func clear() -> void:
	_last_unit_slot = 0
	for kind in _enemy_pools:
		for enemy in _enemy_pools[kind]:
			if is_instance_valid(enemy):
				var node := enemy as Node
				if node.get_parent() == null:
					node.free()
				elif not node.is_queued_for_deletion():
					node.queue_free()
	_enemy_pools.clear()
	for rig in _status_rig_pool:
		if is_instance_valid(rig):
			var rig_node := rig as Node
			if rig_node.get_parent() == null:
				rig_node.free()
			elif not rig_node.is_queued_for_deletion():
				rig_node.queue_free()
	_status_rig_pool.clear()
	_scatter_accum = 0.0
	if is_instance_valid(_scatter_space):
		_scatter_space.queue_free()
	_scatter_space = null
	_scatter_shards.clear()
	_scatter_free.clear()
	if is_instance_valid(_scatter_mmi):
		_scatter_mmi.queue_free()
	_scatter_mmi = null
	_scatter_mm = null
	for kind in _far_proxies:
		var mmi: MultiMeshInstance3D = _far_proxies[kind]
		if is_instance_valid(mmi):
			mmi.visible = false
			mmi.queue_free()
	_far_proxies.clear()
	_proxy_meshes.clear()
	_view_filtered = false


func detach() -> void:
	clear()
	if _root != null and is_instance_valid(_root) and _root.has_meta("horde_pool"):
		_root.remove_meta("horde_pool")


func _ensure_scatter_multimesh() -> void:
	if is_instance_valid(_scatter_mmi) and _scatter_mm != null:
		return
	if _scatter_mesh == null:
		_scatter_mesh = _build_shard_mesh()
	_scatter_mm = MultiMesh.new()
	_scatter_mm.transform_format = MultiMesh.TRANSFORM_3D
	_scatter_mm.use_colors = true
	InstanceBuffer.reserve(_scatter_mm, MAX_SCATTER_SHARDS)
	_scatter_mm.mesh = _scatter_mesh
	_scatter_mmi = MultiMeshInstance3D.new()
	_scatter_mmi.name = "PooledDeathScatter"
	_scatter_mmi.multimesh = _scatter_mm
	_scatter_mmi.material_override = _horde_paint(true)
	LoosePaint.own(_scatter_mmi.material_override, 0.0, true)
	_scatter_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scatter_mmi.visible = false
	_root.add_child(_scatter_mmi)


class PaintedBatch extends InstanceBuffer:
	# Worn paint keeps its masks in the vertex colour, so a hit travels in the alpha there.
	var masked := false

	func color_for(body: Node3D) -> Color:
		if not body.has_method("crowd_tint"):
			return Color.WHITE
		return Color(1.0, 1.0, 1.0, 1.0 - body.crowd_flash()) if masked else body.crowd_tint()


class SteeredBatch extends PaintedBatch:
	func transform_for(body: Node3D) -> Transform3D:
		return body.proxy_transform()


func attach_proxy(kind: String, body: Node3D) -> InstanceBuffer:
	if not _proxy_meshes.has(kind) or not is_instance_valid(_root):
		return null
	var batch := _far_proxies.get(kind) as InstanceBuffer
	if not is_instance_valid(batch):
		batch = _new_batch(_proxy_meshes[kind], INITIAL_BATCH_SIZE, body.has_method("proxy_transform"))
		batch.name = "HordeFarProxy_" + kind
		batch.visible = false
		batch.top_level = true
		_root.add_child(batch)
		_far_proxies[kind] = batch
	batch.attach(body)
	return batch


static func _new_batch(geometry: ArrayMesh, count: int, steered := false) -> InstanceBuffer:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	InstanceBuffer.reserve(mm, count)
	mm.mesh = geometry
	var batch: PaintedBatch = SteeredBatch.new() if steered else PaintedBatch.new()
	batch.multimesh = mm
	batch.masked = geometry.has_meta("paint")
	batch.material_override = geometry.get_meta("paint") if batch.masked else _horde_paint()
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return batch


static func _horde_paint(loose_scrap := false) -> ShaderMaterial:
	return EnemyModelKit.shared_archetype_material("horde_scrap" if loose_scrap else "horde_paint", {
		"use_vertex_color": true, "roughness": 0.72, "metallic": 0.1, "single_pass_outline": true,
		"loose_scrap": loose_scrap, "tex_scale": 1.0 / 1.4 if loose_scrap else 0.5,
	})


static func reset_for_tests() -> void:
	pass


static func _throw_vel(death_style: String, out: Vector3, throw: Vector3) -> Vector3:
	match death_style:
		"collapse":
			return out * 1.2 + throw + Vector3.UP * 0.5
		"spin_down":
			return out * 1.5 + throw * 2.0 + Vector3.UP * 2.0
		"pop":
			return out * 6.0 + throw * 2.0 + Vector3.UP * 3.0
	return out * 3.0 + throw * 4.0 + Vector3.UP * 4.0


static func _spin_vel(death_style: String, out: Vector3) -> Vector3:
	match death_style:
		"collapse":
			return out.cross(Vector3.UP) * 3.8 + Vector3(0.0, 1.2, 0.0)
		"spin_down":
			return Vector3(0.0, 9.5, 0.0) + out.cross(Vector3.UP) * 4.0
		"pop":
			return out.cross(Vector3.UP) * 8.5 + Vector3(0.0, 3.0, 0.0)
	return out.cross(Vector3.UP) * 6.0


static func _st_quad(st: SurfaceTool, quad: Array, normal: Vector3, color: Color) -> void:
	var a: Vector3 = quad[0]
	var b: Vector3 = quad[1]
	var c: Vector3 = quad[2]
	var d: Vector3 = quad[3]
	var verts := [a, b, c, a, c, d] if (c - a).cross(b - a).dot(normal) > 0.0 else [a, c, b, a, d, c]
	for v in verts:
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(v)


static func _st_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	_st_quad(st, [p[3], p[2], p[6], p[7]], Vector3.UP, color)
	_st_quad(st, [p[0], p[4], p[5], p[1]], Vector3.DOWN, color)
	_st_quad(st, [p[4], p[7], p[6], p[5]], Vector3.BACK, color)
	_st_quad(st, [p[0], p[1], p[2], p[3]], Vector3.FORWARD, color)
	_st_quad(st, [p[1], p[5], p[6], p[2]], Vector3.RIGHT, color)
	_st_quad(st, [p[0], p[3], p[7], p[4]], Vector3.LEFT, color)


static func _build_shard_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_box(st, Vector3.ZERO, Vector3(0.58, 0.10, 0.44), Color.WHITE)
	_st_box(st, Vector3(0, -0.07, 0), Vector3(0.42, 0.06, 0.30), Palette.CHARCOAL)
	for z in [-0.09, 0.09]:
		_st_box(st, Vector3(0, 0.075, z), Vector3(0.36, 0.05, 0.08), Palette.CHARCOAL)
	return st.commit()


static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var shell := _new_batch(_build_shard_mesh(), 1)
	shell.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	shell.multimesh.visible_instance_count = 1
	out.append(shell)

	var sc_mat := Palette.solid(Color.WHITE, 0.0)
	sc_mat.vertex_color_use_as_albedo = true
	sc_mat.albedo_texture = Palette.painted_texture()
	sc_mat.uv1_triplanar = true
	sc_mat.uv1_scale = Vector3.ONE / 1.4
	var sc_mm := MultiMesh.new()
	sc_mm.transform_format = MultiMesh.TRANSFORM_3D
	sc_mm.use_colors = true
	sc_mm.mesh = _build_shard_mesh()
	sc_mm.instance_count = 1
	sc_mm.visible_instance_count = 1
	sc_mm.set_instance_transform(0, Transform3D.IDENTITY)
	sc_mm.set_instance_color(0, Palette.RUST)
	var sc_mmi := MultiMeshInstance3D.new()
	sc_mmi.multimesh = sc_mm
	sc_mmi.material_override = sc_mat
	sc_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(sc_mmi)
	return out

extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const Roster := preload("res://src/combat/roster.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

const MAX_POOLED_ENEMIES_PER_KIND := 96
const MAX_POOLED_STATUS_RIGS := 64
const MAX_SCATTER_SHARDS := 80
const MAX_FAR_PROXIES_PER_KIND := 128

const SCATTER_GRAVITY := 18.0
const SCATTER_SHRINK := 0.5
const SCATTER_SPECK := 0.01
const SCATTER_BOUNCE := 0.3
const SCATTER_SKID := 0.55
const SCATTER_SETTLE_SPEED := 0.8
const SCATTER_LAND_REST := 0.9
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

var _root: Node3D
var _enemy_pools := {}
var _status_rig_pool: Array = []

var _scatter_mmi: MultiMeshInstance3D
var _scatter_mm: MultiMesh
var _scatter_shards: Array = []
var _scatter_free: Array = []
var _scatter_mesh: ArrayMesh
var _scatter_mat: StandardMaterial3D

var _far_proxies := {}
var _proxy_meshes := {}
var _far_proxy_mmi: MultiMeshInstance3D
var _far_proxy_mm: MultiMesh
var _far_proxy_mesh: ArrayMesh


static func for_root(root_node: Node) -> RefCounted:
	if root_node != null and is_instance_valid(root_node) and root_node.has_meta("horde_pool"):
		return root_node.get_meta("horde_pool") as RefCounted
	return null


func setup(root_node: Node3D) -> void:
	_root = root_node
	if _root != null and is_instance_valid(_root):
		_root.set_meta("horde_pool", self)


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


func spawn_death_scatter(at: Vector3, direction: Vector3, count: int, seconds: float,
		style: String, land: Callable, tint: Color = Palette.RUST) -> void:
	if _root == null or not is_instance_valid(_root):
		return
	_ensure_scatter_multimesh()
	var throw := Vector3(direction.x, 0.0, direction.z)
	throw = throw.normalized() if throw.length_squared() > 0.0001 else Vector3.ZERO
	var shard_count := clampi(count, 2, 6)
	var seed_hash := absi(hash(Vector3i(at.round())))
	var has_ground := land.is_valid()
	for i in shard_count:
		var rec: Dictionary
		if _scatter_shards.size() >= MAX_SCATTER_SHARDS:
			rec = _scatter_shards.pop_front() as Dictionary
		elif not _scatter_free.is_empty():
			rec = _scatter_free.pop_back() as Dictionary
		else:
			rec = {}
		var angle := TAU * (float(i) + float((seed_hash >> (i % 16)) % 7) / 14.0) / float(shard_count)
		var ca := cos(angle)
		var sa := sin(angle)
		var out := Vector3(ca, 0.0, sa)
		var shard_scale := 1.0 - 0.07 * float(i % 4)
		var turn := Basis(Vector3(ca * shard_scale, 0.0, -sa * shard_scale), Vector3(0.0, shard_scale, 0.0), Vector3(sa * shard_scale, 0.0, ca * shard_scale))
		var pos := at + out * 0.4 + Vector3.UP * 0.6
		var vel := _throw_vel(style, out, throw)
		var spin := _spin_vel(style, out)
		var life := seconds + (SCATTER_LAND_REST if has_ground else 0.0)
		rec["pos"] = pos
		rec["vel"] = vel
		rec["spin"] = spin
		rec["turn"] = turn
		rec["t"] = 0.0
		rec["life"] = life
		rec["seconds"] = seconds
		rec["style"] = style
		rec["ground"] = land
		rec["has_ground"] = has_ground
		rec["landed"] = false
		rec["color"] = tint
		rec["size"] = 1.0
		_scatter_shards.append(rec)


var _scatter_accum := 0.0


func step_scatter(delta: float) -> void:
	if _scatter_mm == null:
		return
	if _scatter_shards.is_empty():
		_scatter_accum = 0.0
		_scatter_mm.visible_instance_count = 0
		if _scatter_mmi != null:
			_scatter_mmi.visible = false
		return
	if _scatter_shards.size() > 12:
		_scatter_accum += delta
		if (Engine.get_physics_frames() % 3) != 0:
			return
		delta = _scatter_accum
		_scatter_accum = 0.0
	var write := 0
	for i in _scatter_shards.size():
		var shard: Dictionary = _scatter_shards[i]
		var t := float(shard["t"]) + delta
		var life := float(shard["life"])
		if t >= life:
			if _scatter_free.size() < MAX_SCATTER_SHARDS:
				_scatter_free.append(shard)
			continue
		shard["t"] = t
		var has_ground: bool = bool(shard["has_ground"])
		var seconds: float = float(shard["seconds"])
		var size := clampf((1.0 - t / life) / SCATTER_SHRINK, SCATTER_SPECK, 1.0) if not has_ground \
			else clampf((life - t) / (seconds * SCATTER_SHRINK), SCATTER_SPECK, 1.0)
		var turn: Basis = shard["turn"]
		if not bool(shard["landed"]):
			var spin_mult := 3.0 if String(shard["style"]) == "spin_down" else 1.0
			var spin: Vector3 = (shard["spin"] as Vector3) * spin_mult
			if spin.length_squared() > 0.0:
				turn = turn.rotated(spin.normalized(), spin.length() * delta)
				shard["turn"] = turn
			var v: Vector3 = shard["vel"]
			v.y -= SCATTER_GRAVITY * delta
			var pos: Vector3 = (shard["pos"] as Vector3) + v * delta
			if has_ground and v.y <= 0.0:
				var ground_cb: Callable = shard["ground"]
				var floor_y := float(ground_cb.call(pos.x, pos.z)) + 0.08
				if pos.y < floor_y:
					pos.y = floor_y
					v.y = -v.y * SCATTER_BOUNCE if v.y < -SCATTER_SETTLE_SPEED else 0.0
					v.x *= SCATTER_SKID
					v.z *= SCATTER_SKID
					var next_spin: Vector3 = (shard["spin"] as Vector3) * SCATTER_SKID
					shard["spin"] = next_spin if next_spin.length() > SCATTER_SPIN_STILL else Vector3.ZERO
					if v.y == 0.0 and v.x * v.x + v.z * v.z < 0.02 and shard["spin"] == Vector3.ZERO:
						v = Vector3.ZERO
						shard["landed"] = true
			shard["pos"] = pos
			shard["vel"] = v
		shard["size"] = size
		_scatter_shards[write] = shard
		write += 1
	_scatter_shards.resize(write)
	var visible_n := mini(_scatter_shards.size(), MAX_SCATTER_SHARDS)
	_scatter_mm.visible_instance_count = visible_n
	if _scatter_mmi != null:
		_scatter_mmi.visible = visible_n > 0
	for i in visible_n:
		var shard: Dictionary = _scatter_shards[i]
		var xf := Transform3D((shard["turn"] as Basis) * float(shard.get("size", 1.0)), shard["pos"])
		_scatter_mm.set_instance_transform(i, xf)
		_scatter_mm.set_instance_color(i, shard["color"])


func update_far_proxies(proxies_by_kind: Dictionary) -> void:
	if _root == null or not is_instance_valid(_root):
		return
	var total := 0
	for kind in proxies_by_kind:
		total += (proxies_by_kind[kind] as Array).size()
	if total <= 0:
		if is_instance_valid(_far_proxy_mmi) and _far_proxy_mm != null:
			_far_proxy_mm.visible_instance_count = 0
			_far_proxy_mmi.visible = false
		return
	var mmi := _ensure_shared_far_proxy(total)
	if mmi == null or _far_proxy_mm == null:
		return
	var idx := 0
	var cap := _far_proxy_mm.instance_count
	for kind in proxies_by_kind:
		var entries: Array = proxies_by_kind[kind]
		if entries.is_empty():
			continue
		var k := String(kind)
		var r := 0.55 if k == "swarm_remnant" else 0.72
		var h := 0.42 if k == "swarm_remnant" else 1.75
		var s := Vector3(r * 1.4, h, r * 1.4)
		var col := Roster.ANCIENT_ENAMEL if k == "swarm_remnant" else Palette.RUST
		for entry in entries:
			if idx >= cap:
				break
			var xf := entry as Transform3D
			var scaled := Transform3D(xf.basis.scaled(s), xf.origin)
			_far_proxy_mm.set_instance_transform(idx, scaled)
			_far_proxy_mm.set_instance_color(idx, col)
			idx += 1
	_far_proxy_mm.visible_instance_count = idx
	mmi.visible = idx > 0


func far_proxy_draw_count() -> int:
	if is_instance_valid(_far_proxy_mmi) and _far_proxy_mmi.visible and _far_proxy_mm != null and _far_proxy_mm.visible_instance_count > 0:
		return 1
	return 0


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
	_scatter_shards.clear()
	_scatter_free.clear()
	if is_instance_valid(_scatter_mmi):
		_scatter_mmi.queue_free()
	_scatter_mmi = null
	_scatter_mm = null
	for kind in _far_proxies:
		var mmi: MultiMeshInstance3D = _far_proxies[kind]
		if is_instance_valid(mmi):
			mmi.queue_free()
	_far_proxies.clear()
	_proxy_meshes.clear()
	if is_instance_valid(_far_proxy_mmi):
		_far_proxy_mmi.queue_free()
	_far_proxy_mmi = null
	_far_proxy_mm = null
	_far_proxy_mesh = null


func detach() -> void:
	clear()
	if _root != null and is_instance_valid(_root) and _root.has_meta("horde_pool"):
		_root.remove_meta("horde_pool")


func _ensure_scatter_multimesh() -> void:
	if is_instance_valid(_scatter_mmi) and _scatter_mm != null:
		return
	if _scatter_mesh == null:
		_scatter_mesh = _build_shard_mesh()
	if _scatter_mat == null:
		_scatter_mat = Palette.solid(Color.WHITE, 0.0)
		_scatter_mat.vertex_color_use_as_albedo = true
		_scatter_mat.albedo_texture = Palette.painted_texture()
		_scatter_mat.uv1_triplanar = true
		_scatter_mat.uv1_scale = Vector3.ONE / 1.4
	_scatter_mm = MultiMesh.new()
	_scatter_mm.transform_format = MultiMesh.TRANSFORM_3D
	_scatter_mm.use_colors = true
	_scatter_mm.instance_count = MAX_SCATTER_SHARDS
	_scatter_mm.visible_instance_count = 0
	_scatter_mm.mesh = _scatter_mesh
	_scatter_mmi = MultiMeshInstance3D.new()
	_scatter_mmi.name = "PooledDeathScatter"
	_scatter_mmi.multimesh = _scatter_mm
	_scatter_mmi.material_override = _scatter_mat
	_scatter_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scatter_mmi.visible = false
	_root.add_child(_scatter_mmi)


func _ensure_shared_far_proxy(needed: int) -> MultiMeshInstance3D:
	if not is_instance_valid(_far_proxy_mmi) or _far_proxy_mm == null:
		if _far_proxy_mesh == null:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_st_box(st, Vector3(0.0, 0.5, 0.0), Vector3.ONE, Color.WHITE)
			_far_proxy_mesh = st.commit()
		_far_proxy_mm = MultiMesh.new()
		_far_proxy_mm.transform_format = MultiMesh.TRANSFORM_3D
		_far_proxy_mm.use_colors = true
		_far_proxy_mm.instance_count = maxi(256, needed)
		_far_proxy_mm.visible_instance_count = 0
		_far_proxy_mm.mesh = _far_proxy_mesh
		_far_proxy_mmi = MultiMeshInstance3D.new()
		_far_proxy_mmi.name = "HordeFarProxyShared"
		_far_proxy_mmi.multimesh = _far_proxy_mm
		_far_proxy_mmi.material_override = EnemyModelKit.shared_archetype_material("far_proxy_shared", {
			"albedo": Color.WHITE,
			"use_vertex_color": true,
			"roughness": 0.65,
			"metallic": 0.1,
			"single_pass_outline": false,
			"no_ink": true,
		})
		_far_proxy_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_far_proxy_mmi.visible = false
		_root.add_child(_far_proxy_mmi)
	elif _far_proxy_mm.instance_count < needed:
		_far_proxy_mm.instance_count = needed
	return _far_proxy_mmi


static func reset_for_tests() -> void:
	pass


func _proxy_mesh_for(kind: String) -> Mesh:
	if _proxy_meshes.has(kind):
		return _proxy_meshes[kind] as Mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Roster.ANCIENT_ENAMEL if kind == "swarm_remnant" else Palette.RUST
	var r := 0.55 if kind == "swarm_remnant" else 0.72
	var h := 0.42 if kind == "swarm_remnant" else 1.75
	_st_box(st, Vector3(0.0, h * 0.5, 0.0), Vector3(r * 1.4, h, r * 1.4), col)
	var built := st.commit()
	_proxy_meshes[kind] = built
	return built


func _proxy_material_for(kind: String) -> Material:
	var col := Roster.ANCIENT_ENAMEL if kind == "swarm_remnant" else Palette.RUST
	return EnemyModelKit.shared_archetype_material("far_proxy_" + kind, {
		"albedo": col,
		"use_vertex_color": true,
		"roughness": 0.65,
		"metallic": 0.1,
		"single_pass_outline": false,
		"no_ink": true,
	})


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
	_st_box(st, Vector3.ZERO, Vector3(0.42, 0.14, 0.34), Palette.RUST)
	_st_box(st, Vector3(0.0, 0.075, 0.0), Vector3(0.32, 0.04, 0.24), Palette.CHARCOAL)
	return st.commit()


static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var fp_st := SurfaceTool.new()
	fp_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_box(fp_st, Vector3(0.0, 0.5, 0.0), Vector3.ONE, Color.WHITE)
	var fp_mm := MultiMesh.new()
	fp_mm.transform_format = MultiMesh.TRANSFORM_3D
	fp_mm.use_colors = true
	fp_mm.mesh = fp_st.commit()
	fp_mm.instance_count = 1
	fp_mm.visible_instance_count = 1
	fp_mm.set_instance_transform(0, Transform3D.IDENTITY)
	fp_mm.set_instance_color(0, Color.WHITE)
	var fp_mmi := MultiMeshInstance3D.new()
	fp_mmi.multimesh = fp_mm
	fp_mmi.material_override = EnemyModelKit.shared_archetype_material("far_proxy_shared", {
		"albedo": Color.WHITE,
		"use_vertex_color": true,
		"roughness": 0.65,
		"metallic": 0.1,
		"single_pass_outline": false,
		"no_ink": true,
	})
	fp_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(fp_mmi)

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

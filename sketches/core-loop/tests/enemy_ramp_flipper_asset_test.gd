extends SceneTree

const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")
const GLB := "res://assets/models/world_one/enemy_ramp_flipper.glb"
const BASE_MECHANIC_SHA := "6940664f8514936d98b1330839fcf283143385a43d4b817df1701328898a6156"
const SKIPPED_FUNCS := ["func _build_tool(", "static func reset_for_tests(", "static func parts("]
const BASE_CONSTS := {"PLATE_RADIUS": 3.6, "LEAD": .9, "TILT": .35, "FLING_UP": 30.0,
	"FLING_SIDE": 22.0, "RIDE_UP": 9.0, "HP": 45.0}
const BASE_VALUES := {"radius": .8, "half_height": 1.1, "weight": 1.2, "scrap_value": 4,
	"warn_seconds": 1.0, "live_seconds": .4, "rest_seconds": 3.0, "attack_range": 26.0,
	"walk_speed": 3.8, "keep_near": 9.0, "keep_far": 23.4, "first_rest": 1.5,
	"hp": 45.0, "max_hp": 45.0, "plating": 0.0}
var _t := T.new("enemy_ramp_flipper_asset_test")
var arena: Node3D
var target: Node3D


class FlatGround extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Target extends Node3D:
	func ball_position() -> Vector3:
		return Vector3(8, 0, 0)

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


func _initialize() -> void:
	arena = Node3D.new()
	root.add_child(arena)
	target = Target.new()
	arena.add_child(target)
	_run.call_deferred()


func _spawn(at: Vector3) -> Node3D:
	var enemy: Node3D = load("res://src/combat/ramp_flipper.gd").new()
	arena.add_child(enemy)
	enemy.position = at
	enemy.setup(target, FlatGround.new(), arena, Callable(), 1.0, {"kind": "ramp_flipper"})
	enemy.set_physics_process(false)
	return enemy


func _mat(mi: MeshInstance3D, s: int) -> Material:
	if mi.material_override != null:
		return mi.material_override
	var mat := mi.get_surface_override_material(s)
	return mat if mat != null else mi.mesh.surface_get_material(s)


func _measure(node: Node) -> Dictionary:
	var result := {"tris": 0, "draws": 0, "vertices": 0, "opaque": true, "lights": 0}
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx = a[Mesh.ARRAY_INDEX]
			result.tris += int((idx.size() if idx != null else vs.size()) / 3)
			result.vertices += vs.size()
			result.draws += 1
			var mat := _mat(mi, s) as BaseMaterial3D
			result.opaque = result.opaque and mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a == 1.0
			var colors = a[Mesh.ARRAY_COLOR]
			if colors != null:
				for c: Color in colors:
					result.opaque = result.opaque and c.a == 1.0
	result.lights = node.find_children("*", "Light3D", true, false).size()
	return result


func _vertices(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		out.append_array(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	return out


func _mechanic_source(source: String, skipped: Array) -> String:
	var lines := PackedStringArray()
	var skip := false
	for line in source.split("\n"):
		if not line.strip_edges().is_empty() and line == line.lstrip(" \t") and not line.begins_with("#"):
			skip = false
			for head in SKIPPED_FUNCS:
				if line.begins_with(head):
					skip = true
					skipped.append(head)
		if skip or line.begins_with("static var _shared") or line.strip_edges().is_empty() or line.strip_edges().begins_with("#"):
			continue
		lines.append(line)
	return "\n".join(lines)


func _base(enemy: Node3D) -> void:
	var source := FileAccess.get_file_as_string("res://src/combat/ramp_flipper.gd")
	var skipped := []
	_t.check("base source literals and all non-mesh code unchanged", _mechanic_source(source, skipped).sha256_text() == BASE_MECHANIC_SHA)
	_t.eq("mechanic hash skips each named mesh function once", skipped, SKIPPED_FUNCS)
	var constants: Dictionary = enemy.get_script().get_script_constant_map()
	for key in BASE_CONSTS:
		_t.check("base constant %s = %s" % [key, BASE_CONSTS[key]], constants.has(key) and is_equal_approx(float(constants[key]), BASE_CONSTS[key]))
	for key in BASE_VALUES:
		_t.check("base runtime %s = %s" % [key, BASE_VALUES[key]], is_equal_approx(float(enemy.get(key)), float(BASE_VALUES[key])))
	_t.check("base collision layers and floor angle unchanged", enemy.collision_layer == 4 and enemy.collision_mask == 1 and is_equal_approx(enemy.floor_max_angle, deg_to_rad(60)))
	var shapes := enemy.find_children("*", "CollisionShape3D", true, false)
	var cap: CapsuleShape3D = shapes[0].shape as CapsuleShape3D if shapes.size() == 1 else null
	_t.check("one base capsule radius .8 height 2.2 at origin",
		cap != null and is_equal_approx(cap.radius, .8) and is_equal_approx(cap.height, 2.2)
		and shapes[0].position == Vector3.ZERO and shapes[0].scale == Vector3.ONE and not shapes[0].disabled)
	_t.check("no new ramp collider or collision object", enemy.find_children("*", "CollisionObject3D", true, false).is_empty())


func _footprint(body: MeshInstance3D, plate: MeshInstance3D) -> void:
	var inside := true
	for v in _vertices(body):
		var p: Vector3 = body.transform * v
		inside = inside and Vector2(p.x, p.z).length() <= .801 and p.y >= -1.101 and p.y <= 1.751
	_t.check("crew/cart inside collider planar radius .8 and base crew height envelope", inside)
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for v in _vertices(plate):
		lo = lo.min(v)
		hi = hi.max(v)
	print("plate bounds: %s .. %s" % [lo, hi])
	_t.check("plate inside base 5.76 square / .18 thick visual footprint",
		lo.x >= -2.881 and hi.x <= 2.881 and lo.z >= -2.881 and hi.z <= 2.881 and lo.y >= -.091 and hi.y <= .091)
	_t.check("plate retains full base width depth and thickness", is_equal_approx(hi.x - lo.x, 5.76) and is_equal_approx(hi.z - lo.z, 5.76)
		and is_equal_approx(hi.y - lo.y, .18))
	_t.check("base carried plate transform unchanged", plate.position.is_equal_approx(Vector3(0, 1.5, -.4)) and plate.scale.is_equal_approx(Vector3.ONE * .4)
		and plate.rotation.is_zero_approx() and not plate.top_level)


func _paint(enemy: Node3D, body: MeshInstance3D, plate: MeshInstance3D, raw: Node3D) -> void:
	var raw_body := raw.find_child("RampBody", true, false) as MeshInstance3D
	var slot := -1
	var count := 0
	for node in raw.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		for s in mesh.get_surface_count():
			if mesh.surface_get_material(s).resource_name == "fleet_paint":
				count += 1
				if node == raw_body:
					slot = s
	_t.check("GLB itself names exactly one fleet_paint surface on RampBody", count == 1 and slot >= 0)
	var correct := slot >= 0 and body.material_override == null
	for s in body.mesh.get_surface_count():
		correct = correct and ((_mat(body, s) == enemy._material) == (s == slot))
	for s in plate.mesh.get_surface_count():
		correct = correct and _mat(plate, s) != enemy._material
	_t.check("enemy flashing material only on GLB body slot; plate never flashes", correct)
	var painted := true
	for mi in [body, plate]:
		for s in mi.mesh.get_surface_count():
			if mi == body and s == slot:
				continue
			var mat := _mat(mi, s) as StandardMaterial3D
			painted = painted and mat != null and mat.vertex_color_use_as_albedo and is_equal_approx(mat.roughness, .8)
	_t.check("other surfaces use opaque vertex-colour paint roughness .8", painted)
	_t.check("resting body Fleet oxide", enemy._base_color.is_equal_approx(Palette.RUST) and enemy._material.albedo_color.is_equal_approx(Palette.RUST))
	enemy.flash()
	enemy._update_flash(0.0)
	_t.check("existing hit flash reaches GLB body", _mat(body, slot) == enemy._material and enemy._material.albedo_color.is_equal_approx(Palette.RUST.lerp(Color(1, 1, .85), 1.0))
		and enemy._material.emission_enabled)
	for i in 20:
		enemy._update_flash(.1)
	_t.check("existing hit flash recovers to oxide", enemy._material.albedo_color.is_equal_approx(Palette.RUST) and not enemy._material.emission_enabled)


func _pose(enemy: Node3D, plate: MeshInstance3D) -> void:
	var ring: Node3D = enemy._commit(Vector3.ZERO)
	_t.check("commit deploys plate at existing ring centre plus .1 at scale 1", ring != null and plate.top_level and plate.scale.is_equal_approx(Vector3.ONE)
		and plate.global_position.is_equal_approx(ring.center + Vector3.UP * .1))
	if ring == null:
		return
	var sides := [Vector3.RIGHT, Vector3.BACK, Vector3(1, 0, 1).normalized()]
	for side: Vector3 in sides:
		enemy._side = side
		var axis := side.cross(Vector3.UP).normalized()
		var normal_loaded := Vector3.ZERO
		var normal_released := Vector3.ZERO
		for state in [[1, 0.0, 0.0], [1, .5, .14], [1, 1.0, .28], [1, 2.0, .28], [2, .09, .65]]:
			enemy.set("phase", state[0])
			enemy.set("_t", state[1])
			enemy._pose()
			var want := Basis(axis, state[2])
			_t.check("state pose phase %d clock %.2f side %s angle %.3f" % [state[0], state[1], side, state[2]], plate.basis.orthonormalized().is_equal_approx(want))
			if state[0] == 1 and state[1] == 1.0:
				normal_loaded = plate.basis.orthonormalized().y
			if state[0] == 2:
				normal_released = plate.basis.orthonormalized().y
		var rise := 0.0
		var in_sweep := true
		for v in _vertices(plate):
			var loaded := Basis(axis, .28) * v
			var released := Basis(axis, .65) * v
			rise = maxf(rise, absf(released.y - loaded.y))
			for angle in [.0, .14, .28, .65]:
				var rot := Basis(axis, angle)
				var point := rot * v
				var limit := rot.x.abs() * 2.88 + rot.y.abs() * .09 + rot.z.abs() * 2.88
				in_sweep = in_sweep and point.abs().x <= limit.x + .001 and point.abs().y <= limit.y + .001 and point.abs().z <= limit.z + .001
		print("loaded/released side %s: normal delta %.3f rad, max vertex height delta %.3f m" % [side, normal_loaded.angle_to(normal_released), rise])
		_t.check("loaded versus released: >= .35 rad normal change and >= .91 m deck edge travel",
			normal_loaded.angle_to(normal_released) >= .35 and rise >= .91)
		_t.check("moving plate stays inside rotated base box sweep", in_sweep)
		enemy._pose()
		var once := plate.basis
		enemy._pose()
		_t.check("same state and clock produce same pose without accumulation", plate.basis.is_equal_approx(once))
	enemy._on_end()
	_t.check("recover restores base carried pose", not plate.top_level and plate.position.is_equal_approx(Vector3(0, 1.5, -.4))
		and plate.rotation.is_zero_approx() and plate.scale.is_equal_approx(Vector3.ONE * .4))
	_t.check("deployed and recovered plate add no collider", enemy.find_children("*", "CollisionShape3D", true, false).size() == 1
		and enemy.find_children("*", "CollisionObject3D", true, false).is_empty())
	enemy._clear_telegraph()


func _run() -> void:
	var packed := load(GLB) as PackedScene
	_t.check("GLB loads", packed != null)
	if packed == null:
		quit(1)
		return
	var raw := packed.instantiate() as Node3D
	root.add_child(raw)
	var named_body := raw.find_child("RampBody", true, false) as MeshInstance3D
	var named_plate := raw.find_child("RampPlate", true, false) as MeshInstance3D
	var body_slots := 0
	if named_body != null:
		for s in named_body.mesh.get_surface_count():
			if named_body.mesh.surface_get_material(s).resource_name == "fleet_paint":
				body_slots += 1
	_t.check("GLB preflight has body plate and one body fleet_paint slot", named_body != null and named_plate != null and body_slots == 1)
	if named_body == null or named_plate == null or body_slots != 1:
		raw.free()
		quit(1)
		return
	var enemy := _spawn(Vector3(0, 30, 0))
	var live := _measure(enemy)
	print("live assembly: %d V / %d T / %d D" % [live.vertices, live.tris, live.draws])
	_t.check("live full assembly <= 4400 triangles (polished; was 1200)", live.tris > 0 and live.tris <= 4400)
	_t.check("live full assembly <= 3 colour surfaces/draws", live.draws > 0 and live.draws <= 3)
	_t.check("live full assembly opaque with zero lights", live.opaque and live.lights == 0)
	_base(enemy)
	var asset := _measure(raw)
	print("asset: %d V / %d T / %d D" % [asset.vertices, asset.tris, asset.draws])
	_t.check("GLB assembly within 8400 V / 4400 T / 3 D (polished)", asset.tris > 0 and asset.tris <= 4400 and asset.draws == 3 and asset.vertices <= 8400)
	_t.check("GLB opaque with zero lights", asset.opaque and asset.lights == 0)
	var body := enemy.find_child("RampBody", true, false) as MeshInstance3D
	var plate := enemy.find_child("RampPlate", true, false) as MeshInstance3D
	_t.check("live assembly contains only GLB body and moving plate", body != null and plate != null and enemy._plate == plate and enemy._crew == null
		and enemy.find_children("*", "MeshInstance3D", true, false).size() == 2)
	if body != null and plate != null:
		_footprint(body, plate)
		_paint(enemy, body, plate, raw)
		_pose(enemy, plate)
		var second := _spawn(Vector3(10, 30, 0))
		var b2 := second.find_child("RampBody", true, false) as MeshInstance3D
		var p2 := second.find_child("RampPlate", true, false) as MeshInstance3D
		_t.check("static cache shares GLB meshes; enemy flash materials remain distinct", b2 != null and p2 != null and b2.mesh == body.mesh and p2.mesh == plate.mesh
			and second._material != enemy._material)
	raw.free()
	quit(_t.verdict())

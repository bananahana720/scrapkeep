extends SceneTree

const Game := preload("res://src/game.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

const CEILING_T := 3200
const CEILING_D := 3
const X_MIN := -2.0
const X_MAX := 2.0
const Z_MIN := -0.95
const Z_MAX := 1.75
const Y_BOTTOM := -1.1
const Y_TOP := 2.3
const RIM_R := 1.95
const BASE_CONSTS := {
	"RESTITUTION": 0.9, "FACE_LENGTH": 6.0, "FACE_WIDTH": 5.0, "MIN_CLOSING": 3.0, "VAULT_WINDOW": 0.45,
	"VAULT_LIFT": 0.35, "HP": 60.0,
}
var _t := T.new("enemy_deflector_asset_test")
var game


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _mat_of(mi: MeshInstance3D, s: int) -> Material:
	var mat := mi.get_surface_override_material(s)
	if mat == null:
		mat = mi.material_override
	if mat == null:
		mat = mi.mesh.surface_get_material(s)
	return mat


func _measure(node: Node) -> Dictionary:
	var tris := 0
	var draws := 0
	var alpha := false
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			draws += 1
			var arrays := mi.mesh.surface_get_arrays(s)
			var idx = arrays[Mesh.ARRAY_INDEX]
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			tris += (idx.size() if idx != null else vs.size()) / 3
			var mat := _mat_of(mi, s)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				alpha = true
	return {"tris": tris, "draws": draws, "alpha": alpha}


func _points(node: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = node.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				out.append(xf * v)
	return out


func _run() -> void:
	var packed := load("res://assets/models/world_one/enemy_deflector.glb") as PackedScene
	_t.check("enemy_deflector.glb loads", packed != null)
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	for entry in [["DeflectorBody", ["fleet_paint", "paint"]], ["DishWall", ["paint"]]]:
		var part := scene.find_child(entry[0], true, false) as MeshInstance3D
		_t.check("asset node " + entry[0], part != null)
		if part != null:
			var names := []
			for surface in part.mesh.get_surface_count():
				names.append(part.mesh.surface_get_material(surface).resource_name)
			_t.check("asset surfaces %s: %s" % [entry[0], names], names == entry[1])
	var m := _measure(scene)
	print("asset: %d T, %d D" % [m["tris"], m["draws"]])
	_t.check("WF-8 triangles within 10 percent of 2966 (polished; was 844)", m["tris"] >= 2966 * 0.9 and m["tris"] <= 2966 * 1.1)
	_t.check("asset triangles %d <= %d" % [m["tris"], CEILING_T], m["tris"] <= CEILING_T and m["tris"] > 0)
	_t.check("asset draws %d <= %d" % [m["draws"], CEILING_D], m["draws"] <= CEILING_D)
	_t.check("asset has no alpha surface", not m["alpha"])
	scene.free()

	game.ctx.calm = true
	var dish: Node3D = game.ctx.spawner.spawn_enemy("deflector", Vector3(0, 30, 0))
	await process_frame
	_t.check("a deflector spawns", dish != null)
	if dish == null:
		quit(1)
		return
	var shapes := dish.find_children("*", "CollisionShape3D", true, false)
	_t.check("one collision shape on the deflector (%d)" % shapes.size(), shapes.size() == 1)
	var cap := (shapes[0] as CollisionShape3D).shape as CapsuleShape3D if shapes.size() > 0 else null
	_t.check("collider is the base capsule r 0.8 h 2.2", cap != null and is_equal_approx(cap.radius, 0.8) and is_equal_approx(cap.height, 2.2))
	_t.check("collider sits at the origin", shapes.size() > 0 and (shapes[0] as Node3D).position == Vector3.ZERO)
	_t.check("the dressing adds no collision object",
		dish.find_children("*", "Area3D", true, false).is_empty() and dish.find_children("*", "CollisionObject3D", true, false).is_empty())
	_t.check("radius 0.8, half-height 1.1 and weight 2.0 unchanged", dish.radius == 0.8 and dish.half_height == 1.1 and is_equal_approx(dish.weight, 2.0))
	_t.check("warn 0.9, live 2.6, rest 2.5, range 16, keep-near 7, keep-far 20 clamped to 14.4 by counter.gd, walk 2.6 and scrap 5 unchanged", is_equal_approx(dish.warn_seconds, 0.9) and is_equal_approx(dish.live_seconds, 2.6) and is_equal_approx(dish.rest_seconds, 2.5)
		and is_equal_approx(dish.attack_range, 16.0) and is_equal_approx(dish.keep_near, 7.0) and is_equal_approx(dish.keep_far, 14.4) and is_equal_approx(dish.walk_speed, 2.6)
		and dish.scrap_value == 5)
	var consts: Dictionary = (dish.get_script() as Script).get_script_constant_map()
	var same := true
	for key in BASE_CONSTS:
		if not consts.has(key) or not is_equal_approx(float(consts[key]), float(BASE_CONSTS[key])):
			same = false
			print("  constant %s is %s, base %s" % [key, consts.get(key), BASE_CONSTS[key]])
	_t.check("restitution, face length and width, closing speed, vault window and lift and health constants equal base", same)

	var live := _measure(dish)
	print("live assembly: %d T, %d D" % [live["tris"], live["draws"]])
	_t.check("the live Deflector carries its DeflectorBody dressing", dish.find_child("DeflectorBody", true, false) != null)
	_t.check("the live measure saw meshes (%d T, %d D)" % [live["tris"], live["draws"]], live["draws"] > 0 and live["tris"] > 0)
	_t.check("live assembly %d T / %d D within %d / 3" % [live["tris"], live["draws"], CEILING_T], live["tris"] <= CEILING_T and live["draws"] <= CEILING_D)
	_t.check("live assembly has no alpha surface", not live["alpha"])
	dish.phase = dish.Phase.LIVE
	dish._pose()
	var pts := _points(dish)
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	print("bounds: x %.3f..%.3f, y %.3f..%.3f, z %.3f..%.3f" % [lo.x, hi.x, lo.y, hi.y, lo.z, hi.z])
	_t.check("inside the footprint x %.1f..%.1f, z %.2f..%.2f" % [X_MIN, X_MAX, Z_MIN, Z_MAX],
		lo.x >= X_MIN - 0.001 and hi.x <= X_MAX + 0.001 and lo.z >= Z_MIN - 0.001 and hi.z <= Z_MAX + 0.001)
	_t.check("between y %.1f and %.1f (the dish no longer sinks below the floor)" % [Y_BOTTOM, Y_TOP], lo.y >= Y_BOTTOM - 0.001 and hi.y <= Y_TOP + 0.001)
	_check_dish(dish, pts)
	_check_facing(dish)
	_check_paint(dish)
	quit(_t.verdict())


func _check_dish(_dish: Node3D, pts: PackedVector3Array) -> void:
	var rim := 0
	var front := -INF
	var width := 0.0
	for p in pts:
		if p.z > 1.0:
			front = maxf(front, p.z)
			width = maxf(width, absf(p.x))
			if Vector2(p.x, p.y - 0.2).length() > RIM_R - 0.05 and p.y >= 0.2:
				rim += 1
	print("dish: front %.3f, half width %.3f, rim vertices %d" % [front, width, rim])
	_t.check("the dish face stands %.2f m ahead of the origin, past the crew's 0.8 m" % front, front >= 1.6 and front <= Z_MAX)
	_t.check("the dish rim reaches the 1.95 m outer radius (%.3f)" % width, width >= RIM_R - 0.06 and width <= RIM_R + 0.001)
	_t.check("the rebound rim has a bead at the outer radius (%d vertices)" % rim, rim >= 16)


func _check_facing(dish: Node3D) -> void:
	var body := dish.find_child("Body", true, false) as Node3D
	_t.check("the crew braces behind the released wall", body.position.is_equal_approx(Vector3(0, -0.165, 0)) and body.scale.is_equal_approx(Vector3(1, 0.85, 1)))
	for bearing in [Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-0.6, 0, 0.8)]:
		dish._facing(bearing)
		var centre := Vector3.ZERO
		var n := 0
		for p in _points(dish):
			if (dish.global_transform * p).dot(bearing.normalized()) > 1.4 + dish.global_position.dot(bearing.normalized()):
				centre += dish.global_transform * p - dish.global_position
				n += 1
		var lean: float = 0.0 if n == 0 else (centre / n).normalized().dot(bearing.normalized())
		_t.check("facing %s: the dish stands ball-side (%d vertices, lean %.2f)" % [bearing, n, lean], n >= 16 and lean > 0.9)
	dish.rotation = Vector3.ZERO


func _check_paint(dish: Node3D) -> void:
	var body := dish.find_child("Body", true, false) as MeshInstance3D
	var mat: StandardMaterial3D = null
	for s in body.mesh.get_surface_count():
		var o := body.get_surface_override_material(s) as StandardMaterial3D
		if o != null and o == dish._material:
			mat = o
			var arrays := body.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ok := true
			for v in vs:
				ok = ok and v.z < 0.9 and v.y < 1.6
			_t.check("the flashing surface is the crew, not the dish", ok)
	_t.check("the body's paint surface is the enemy's flashing material", mat != null)
	_t.check("resting state: the body is Fleet oxide (RUST)",
		dish._base_color.is_equal_approx(Palette.RUST) and dish._material.albedo_color.is_equal_approx(Palette.RUST))
	dish.flash()
	dish._update_flash(0.0)
	var want: Color = Palette.RUST.lerp(Color(1.0, 1.0, 0.85), 1.0)
	_t.check("hit state: the existing flash lerps the body toward cream with amber emission", dish._material.albedo_color.is_equal_approx(want) and dish._material.emission_enabled)
	for i in 20:
		dish._update_flash(0.1)
	_t.check("recovery state: the body returns to oxide", dish._material.albedo_color.is_equal_approx(Palette.RUST) and not dish._material.emission_enabled)

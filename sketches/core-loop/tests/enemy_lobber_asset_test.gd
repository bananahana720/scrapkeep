extends SceneTree

const Game := preload("res://src/game.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

const CEILING_T := 7100
const CEILING_D := 5
const BASE_TRIANGLES := 6720
const HALF_XZ := 1.2
const Y_BOTTOM := -2.0
const Y_TOP := 5.0
const BULB_R := 0.9
const BULB_Y := 2.6
const BASE_CONSTS := {
	"CYCLE": 3.6, "TELEGRAPH": 1.3, "FLIGHT": 1.9, "SHOT_RANGE": 75.0, "LEAD": 0.5, "HP": 26.0, "SCRAP": 4,
}
var _t := T.new("enemy_lobber_asset_test")
var game


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _measure(node: Node) -> Dictionary:
	var tris := 0
	var draws := 0
	var alpha := false
	var worst_r := 0.0
	var worst_y := 0.0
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
			var mat := mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.material_override
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				alpha = true
			var basis_to_node: Transform3D = node.global_transform.affine_inverse() * mi.global_transform
			for v in vs:
				var p: Vector3 = basis_to_node * v
				worst_r = maxf(worst_r, Vector2(p.x, p.z).length())
				worst_y = maxf(worst_y, absf(p.y))
	return {"tris": tris, "draws": draws, "alpha": alpha, "r": worst_r, "y": worst_y}


func _bounds(node: Node, only_named := "") -> Dictionary:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or (only_named != "" and mi.name != only_named):
			continue
		for s in mi.mesh.get_surface_count():
			var vs: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v in vs:
				var p: Vector3 = node.global_transform.affine_inverse() * (mi.global_transform * v)
				lo = lo.min(p)
				hi = hi.max(p)
	return {"lo": lo, "hi": hi}


func _run() -> void:
	var packed := load("res://assets/models/world_one/enemy_lobber.glb") as PackedScene
	_t.check("enemy_lobber.glb loads", packed != null)
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	var m := _measure(scene)
	print("asset: %d T, %d D" % [m["tris"], m["draws"]])
	_t.check("asset triangles %d <= %d" % [m["tris"], CEILING_T], m["tris"] <= CEILING_T and m["tris"] > 0)
	_t.check("asset draws %d <= %d" % [m["draws"], CEILING_D], m["draws"] <= CEILING_D)
	_t.check("asset has no alpha surface", not m["alpha"])
	_t.check("WL-8 triangle count within 10 percent of %d" % BASE_TRIANGLES, absf(float(m["tris"]) / BASE_TRIANGLES - 1.0) <= 0.1)
	_check_parts(scene)
	_check_envelope(scene, "asset")
	scene.free()

	game.ctx.calm = true
	var lobber: Node3D = game.ctx.spawner.spawn_enemy("lobber", Vector3(0, 30, 0))
	await process_frame
	_t.check("a lobber spawns", lobber != null)
	if lobber == null:
		quit(1)
		return
	var shapes := lobber.find_children("*", "CollisionShape3D", true, false)
	_t.check("one collision shape on the lobber (%d)" % shapes.size(), shapes.size() == 1)
	var box := (shapes[0] as CollisionShape3D).shape as BoxShape3D if shapes.size() > 0 else null
	_t.check("collider is the base box 2.4 x 4 x 2.4", box != null and box.size.is_equal_approx(Vector3(2.4, 4.0, 2.4)))
	_t.check("collider sits at the origin", shapes.size() > 0 and (shapes[0] as Node3D).position == Vector3.ZERO)
	_t.check("the dressing adds no collision object",
		lobber.find_children("*", "Area3D", true, false).is_empty() and lobber.find_children("*", "CollisionObject3D", true, false).is_empty())
	_t.check("radius 1.3, half-height 2 and weight 3 unchanged", lobber.radius == 1.3 and lobber.half_height == 2.0 and lobber.weight == 3.0)
	_t.check("muzzle point is 2.6 m above the origin", is_equal_approx(lobber.muzzle_point().y - lobber.global_position.y, 2.6))
	var consts: Dictionary = (lobber.get_script() as Script).get_script_constant_map()
	var same := true
	for key in BASE_CONSTS:
		if not consts.has(key) or not is_equal_approx(float(consts[key]), float(BASE_CONSTS[key])):
			same = false
			print("  constant %s is %s, base %s" % [key, consts.get(key), BASE_CONSTS[key]])
	_t.check("aim (lead 0.5, range 75), telegraph, flight, cycle, health and scrap constants equal base", same)

	var live := _measure(lobber)
	print("live assembly: %d T, %d D" % [live["tris"], live["draws"]])
	_t.check("the live Lobber carries its LobberBody dressing", lobber.find_child("LobberBody", true, false) != null)
	_t.check("the live measure saw meshes (%d T, %d D)" % [live["tris"], live["draws"]], live["draws"] > 0 and live["tris"] > 0)
	_t.check("live assembly %d T / %d D within %d / 5" % [live["tris"], live["draws"], CEILING_T], live["tris"] <= CEILING_T and live["draws"] <= CEILING_D)
	_t.check("live assembly has no alpha", not live["alpha"])
	_check_envelope(lobber, "live assembly")
	_check_paint(lobber)
	quit(_t.verdict())


func _check_parts(scene: Node3D) -> void:
	var slots := {
		"LobberBody": ["fleet_paint", "rubber"],
		"LobberBarrel": ["fleet_paint", "rubber"],
		"LobberBulb": ["requisition_tag"],
	}
	for part in slots:
		var node := scene.find_child(part, true, false) as MeshInstance3D
		var got := []
		if node != null:
			for surface in node.mesh.get_surface_count():
				got.append(node.mesh.surface_get_material(surface).resource_name)
		got.sort()
		_t.check("WL-8 %s node and surfaces %s" % [part, got], node != null and got == slots[part])


func _check_envelope(node: Node3D, label: String) -> void:
	var b := _bounds(node)
	var lo: Vector3 = b["lo"]
	var hi: Vector3 = b["hi"]
	print("%s bounds: x %.3f..%.3f, y %.3f..%.3f, z %.3f..%.3f" % [label, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z])
	_t.check("%s inside the 2.4 m collider footprint" % label,
		maxf(absf(lo.x), absf(hi.x)) <= HALF_XZ + 0.001 and maxf(absf(lo.z), absf(hi.z)) <= HALF_XZ + 0.001)
	_t.check("%s between y %.1f and %.1f" % [label, Y_BOTTOM, Y_TOP], lo.y >= Y_BOTTOM - 0.001 and hi.y <= Y_TOP + 0.001)
	_t.check("the mortar still stands overhead (top %.2f >= 4.6)" % hi.y, hi.y >= 4.6)
	var bulb := node.find_child("LobberBulb", true, false) as Node3D
	_t.check("%s has its LobberBulb node" % label, bulb != null)
	if bulb == null:
		return
	var rel: Vector3 = node.global_transform.affine_inverse() * bulb.global_position
	_t.check("%s bulb centre at y %.2f" % [label, BULB_Y], is_equal_approx(rel.y, BULB_Y) and absf(rel.x) < 0.001 and absf(rel.z) < 0.001)
	var reach := 0.0
	for s in (bulb as MeshInstance3D).mesh.get_surface_count():
		for v in (bulb as MeshInstance3D).mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			reach = maxf(reach, v.length())
	_t.check("%s bulb radius %.3f <= %.1f" % [label, reach, BULB_R], reach <= BULB_R + 0.001)


func _check_paint(lobber: Node3D) -> void:
	var body := lobber.find_child("LobberBody", true, false)
	var mat: StandardMaterial3D = null
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).get_surface_override_material(0) as StandardMaterial3D
		if m != null and m.albedo_color.is_equal_approx(Palette.RUST):
			mat = m
	_t.check("the resting body surface is the Fleet oxide colour (RUST)", mat != null)
	_t.check("the event/UI colour _base_color is still verdigris", lobber._base_color == Palette.VERDIGRIS)
	_t.check("resting state: body albedo is oxide", lobber._material.albedo_color.is_equal_approx(Palette.RUST))
	lobber.flash()
	lobber._update_flash(0.0)
	var hit: Color = lobber._material.albedo_color
	var want: Color = Palette.VERDIGRIS.lerp(Color(1.0, 1.0, 0.85), 1.0)
	_t.check("hit state: the flash lerps from verdigris toward cream with amber emission", hit.is_equal_approx(want) and lobber._material.emission_enabled)
	lobber._flash = 0.3
	lobber._update_flash(0.0)
	_t.check("mid-flash colour still derives from verdigris", lobber._material.albedo_color.is_equal_approx(Palette.VERDIGRIS.lerp(Color(1.0, 1.0, 0.85), lobber._flash)))
	for i in 20:
		lobber._update_flash(0.1)
	_t.check("recovery state: the body returns to oxide with the flash emission off", lobber._material.albedo_color.is_equal_approx(Palette.RUST) and not lobber._material.emission_enabled)
	_t.check("the event colour is unchanged after recovery", lobber._base_color == Palette.VERDIGRIS)

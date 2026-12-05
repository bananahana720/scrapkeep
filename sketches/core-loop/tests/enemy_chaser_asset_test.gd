extends SceneTree

const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

const CEILING_T := 3400
const CEILING_D := 5
const BASE_TRIANGLES := 3176
const PART_SURFACES := {
	"ChaserBody": ["fleet_paint", "requisition_tag", "rubber"],
	"ChaserFin": ["rubber"],
	"ChaserClaws": ["rubber"],
}
const CORE_RADIUS := 1.0
const CORE_HALF_HEIGHT := 1.5
const DESIGN_RECOVERY := 0.75
const BASE_CONSTS := {
	"SPEED": 4.8, "LUNGE_RANGE": 10.0, "WINDUP": 0.6, "LUNGE_TIME": 0.34, "LUNGE_LENGTH": 11.0,
	"LUNGE_WIDTH": 2.8, "RECOVER": TelegraphRecord.RECOVERY, "REST": 0.8, "DAMAGE": 9.0, "SHOVE": 6.0, "INTERRUPT": 10.0,
	"HP": 60.0, "SCRAP": 3,
}
var _t := T.new("enemy_chaser_asset_test")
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


func _run() -> void:
	_t.check("shared pack recovery matches LEGIBILITY 0.75 s design pin", TelegraphRecord.RECOVERY == DESIGN_RECOVERY)
	var packed := load("res://assets/models/world_one/enemy_chaser.glb") as PackedScene
	_t.check("enemy_chaser.glb loads", packed != null)
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	var names: Array[String] = []
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		names.append(String(node.name))
		var slots: Array[String] = []
		for i in node.mesh.get_surface_count():
			slots.append(node.mesh.surface_get_material(i).resource_name)
		slots.sort()
		var want: Array = PART_SURFACES.get(String(node.name), []).duplicate()
		want.sort()
		_t.check("%s surface names %s" % [node.name, slots], slots == want and not want.is_empty())
	names.sort()
	var expected: Array = PART_SURFACES.keys()
	expected.sort()
	_t.check("body, fin and claws node names pinned: %s" % [names], names == expected)
	var m := _measure(scene)
	_t.check("triangles %d within 10%% of %d before splitting" % [m["tris"], BASE_TRIANGLES],
		absf(float(m["tris"] - BASE_TRIANGLES)) <= BASE_TRIANGLES * 0.10)
	print("asset: %d T, %d D, radius %.3f, half-height %.3f" % [m["tris"], m["draws"], m["r"], m["y"]])
	_t.check("asset triangles %d <= %d" % [m["tris"], CEILING_T], m["tris"] <= CEILING_T and m["tris"] > 0)
	_t.check("asset draws %d <= %d" % [m["draws"], CEILING_D], m["draws"] <= CEILING_D)
	_t.check("asset has no alpha surface", not m["alpha"])
	_t.check("asset radius %.3f <= %.1f m core" % [m["r"], CORE_RADIUS], m["r"] <= CORE_RADIUS + 0.001)
	_t.check("asset half-height %.3f <= %.1f m core" % [m["y"], CORE_HALF_HEIGHT], m["y"] <= CORE_HALF_HEIGHT + 0.001)
	scene.free()

	game.ctx.calm = true
	var chaser: Node3D = game.ctx.spawner.spawn_enemy("chaser", Vector3(0, 30, 0))
	await process_frame
	_t.check("a chaser spawns", chaser != null)
	if chaser == null:
		quit(1)
		return
	var shapes := chaser.find_children("*", "CollisionShape3D", true, false)
	_t.check("one collision shape on the chaser (%d)" % shapes.size(), shapes.size() == 1)
	var capsule := (shapes[0] as CollisionShape3D).shape as CapsuleShape3D if shapes.size() > 0 else null
	_t.check("collider is the base capsule, radius 1.0 height 3.0",
		capsule != null and is_equal_approx(capsule.radius, 1.0) and is_equal_approx(capsule.height, 3.0))
	_t.check("the dressing adds no collision object",
		chaser.find_children("*", "Area3D", true, false).is_empty() and chaser.find_children("*", "CollisionObject3D", true, false).is_empty())
	_t.check("radius 1 and half-height 1.5 unchanged", chaser.radius == 1.0 and chaser.half_height == 1.5)
	var consts: Dictionary = (chaser.get_script() as Script).get_script_constant_map()
	var same := true
	for key in BASE_CONSTS:
		if not consts.has(key) or not is_equal_approx(float(consts[key]), float(BASE_CONSTS[key])):
			same = false
			print("  constant %s is %s, base %s" % [key, consts.get(key), BASE_CONSTS[key]])
	_t.check("lunge lane (11 x 2.8), timing and damage constants equal base", same)

	var live := _measure(chaser)
	print("live assembly: %d T, %d D, radius %.3f, half-height %.3f" % [live["tris"], live["draws"], live["r"], live["y"]])
	_t.check("the live Chaser carries its ChaserBody dressing", chaser.find_child("ChaserBody", true, false) != null)
	_t.check("live assembly %d T / %d D within %d / 5" % [live["tris"], live["draws"], CEILING_T], live["tris"] <= CEILING_T and live["draws"] <= CEILING_D)
	_t.check("live assembly has no alpha", not live["alpha"])
	_t.check("live assembly inside the 2 x 3 m core at rest", live["r"] <= CORE_RADIUS + 0.001 and live["y"] <= CORE_HALF_HEIGHT + 0.001)
	var handles_ok: bool = chaser._pose_parts.size() == PART_SURFACES.size()
	for part_name in PART_SURFACES:
		var part: Dictionary = chaser._pose_parts.get(part_name, {})
		handles_ok = handles_ok and not part.is_empty() and part.node.name == part_name and chaser.reaction_pivot.is_ancestor_of(part.node)
	_t.check("live body, fin and claws retain imported names below ReactionPivot", handles_ok)
	quit(_t.verdict())

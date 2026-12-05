extends SceneTree

const Game := preload("res://src/game.gd")
const Boss := preload("res://src/boss/boss.gd")
const Palette := preload("res://src/core/palette.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")
const GLB := "res://assets/models/bosses/boss_pickup.glb"
const BASE_LOGIC_SHA := "6ff125fb29f803add07ffd6080cdc6396e56632b8fddce2882604ea640bfbe3e"

var _t := T.new("boss_pickup_asset_test")
var game


func _finish() -> void:
	if game != null:
		game.free()
	quit(_t.verdict())


func _measure(node: Node3D) -> Dictionary:
	var tris := 0
	var vertices := 0
	var draws := 0
	var primitive := 0
	var opaque := true
	var low := Vector3(INF, INF, INF)
	var high := -low
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for found in meshes:
		var mi := found as MeshInstance3D
		if mi.mesh == null:
			opaque = false
			continue
		if mi.mesh is PrimitiveMesh:
			primitive += 1
		var xf := mi.transform
		var ancestor := mi.get_parent()
		while ancestor != node and ancestor is Node3D:
			xf = ancestor.transform * xf
			ancestor = ancestor.get_parent()
		if mi == node:
			xf = Transform3D.IDENTITY
		for s in mi.mesh.get_surface_count():
			draws += 1
			var arrays := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ix = arrays[Mesh.ARRAY_INDEX]
			vertices += vs.size()
			tris += (ix.size() if ix != null else vs.size()) / 3
			for v in vs:
				var p: Vector3 = xf * v
				low = low.min(p)
				high = high.max(p)
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.material_override
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			opaque = opaque and mat != null
			if mat is BaseMaterial3D:
				opaque = opaque and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a >= 0.999
			elif mat is ShaderMaterial:
				opaque = opaque and mat.shader != null and mat.shader.resource_path == "res://assets/shaders/pickup.gdshader" \
					and not mat.shader.code.contains("ALPHA")
			else:
				opaque = false
			if arrays[Mesh.ARRAY_COLOR] != null:
				for c in arrays[Mesh.ARRAY_COLOR] as PackedColorArray:
					opaque = opaque and c.a >= 0.999
	return {"tris": tris, "vertices": vertices, "draws": draws, "primitive": primitive,
		"opaque": opaque, "low": low, "high": high}


func _budget(node: Node3D, label: String) -> Dictionary:
	var m := _measure(node)
	print("%s: %d T / %d V / %d D" % [label, m.tris, m.vertices, m.draws])
	_t.check(label + " D3 budget", m.tris > 0 and m.tris <= 1100 and m.vertices <= 2100 and m.draws > 0 and m.draws <= 3)
	_t.check(label + " opaque materials", m.opaque)
	return m


func _named(node: Node, expected: Array) -> void:
	var names := []
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		names.append(String(mi.name))
	names.sort()
	_t.check("exact named mesh parts", names == expected)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed := load(GLB) as PackedScene if ResourceLoader.exists(GLB) else null
	_t.check("GLB loads", packed != null)
	if packed == null:
		_finish()
		return
	var scene := packed.instantiate()
	var asset := _budget(scene, "asset")
	_t.check("single draw prop budget", asset.tris <= 270 and asset.vertices <= 610 and asset.draws == 1)
	_named(scene, ["ScrapChunk"])
	_t.check("scrap inside existing 0.7 m cube", asset.low.x >= -0.351 and asset.low.y >= -0.351 and asset.low.z >= -0.351
		and asset.high.x <= 0.351 and asset.high.y <= 0.351 and asset.high.z <= 0.351)
	scene.free()
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	var boss = game.ctx.boss
	var arena := Node3D.new()
	game.add_child(arena)
	boss.arena = arena
	boss.clock = 0.25
	var at := Vector3(3, 4, 5)
	boss._spawn_pickup(at, 7, "spill")
	var pickup: Node3D = boss._pickups[0].node
	var live := _budget(pickup, "live")
	_t.check("Brindle keeps a small GLB core inside a procedural canister",
		pickup.name == "BrindleReward" and pickup.find_child("ScrapCore", false, false) is MeshInstance3D
		and pickup.find_child("RewardCanister", false, false) is MeshInstance3D and live.primitive == 1)
	_t.check("core, canister and band use three live draws", live.draws == 3)
	_t.check("pickup has no collider", pickup.find_children("*", "CollisionObject3D", true, false).is_empty()
		and pickup.find_children("*", "CollisionShape3D", true, false).is_empty())
	_t.check("ground placement without hover", pickup.global_position.is_equal_approx(Vector3(at.x, at.y - 0.9, at.z))
		and pickup.rotation.is_equal_approx(Vector3.ZERO))
	var record: Dictionary = boss._pickups[0]
	_t.check("unchanged scrap value and collection record", record.value == 7 and record.at == at and record.age == 0.0 and record.source == "spill")
	var field := ScrapField.new()
	field.setup()
	var canister := pickup.find_child("RewardCanister", false, false) as MeshInstance3D
	var mat := canister.material_override as ShaderMaterial
	var field_mat := field._material as ShaderMaterial
	_t.check("uses the shared field shader for the amber reward", mat != null and field_mat != null and mat.shader == field_mat.shader
		and mat.get_shader_parameter("glow_color") == Palette.AMBER
		and mat.shader.code.contains("ALBEDO = COLOR.rgb;"))
	field.free()
	boss._spawn_pickup(at + Vector3.RIGHT, 9, "returned")
	var other: Node3D = boss._pickups[1].node
	_t.check("each canister keeps its core and painted body", other.find_child("RewardCanister", false, false) is MeshInstance3D
		and other.find_child("ScrapCore", false, false) is MeshInstance3D)
	var initial_yaw := pickup.rotation.y
	boss._step_trail(Vector3(200, 200, 200))
	_t.check("base pickup spin rate", is_equal_approx(pickup.rotation.y - initial_yaw, boss._delta * 2.5))
	var source := FileAccess.get_file_as_string("res://src/boss/boss.gd")
	var start := source.find("func _spawn_pickup")
	var mesh_start := source.find("\tvar node := Node3D.new()", start)
	var mesh_end := source.find("\tvar canister_mesh := CylinderMesh.new()", mesh_start)
	var end := source.find("\nfunc ", mesh_end)
	var logic := source.substr(start, mesh_start - start) + source.substr(mesh_end, end - mesh_end)
	logic = logic.replace("\tnode.material_override = _pickup_materials[material_key]\n", "\tnode.material_override = Palette.solid(Palette.ARC, 2.0)\n")
	_t.check("pickup logic outside mesh construction unchanged", logic.sha256_text() == BASE_LOGIC_SHA)
	_finish()

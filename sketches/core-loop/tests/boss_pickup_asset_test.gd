extends SceneTree

const BodyPixels := preload("res://src/core/body_pixels.gd")
const Game := preload("res://src/game.gd")
const Boss := preload("res://src/boss/boss.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Palette := preload("res://src/core/palette.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const GLB := "res://assets/models/bosses/boss_pickup.glb"

var failures := 0
var game


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s -> %s" % [label, "PASS" if ok else "FAIL"])


func _finish() -> void:
	print("boss_pickup_asset_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	if game != null:
		game.free()
	quit(0 if failures == 0 else 1)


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
	_check(m.tris > 0 and m.tris <= 1100 and m.vertices <= 2100 and m.draws > 0 and m.draws <= 3, label + " D3 budget")
	_check(m.opaque, label + " opaque materials")
	return m


func _named(node: Node, expected: Array) -> void:
	var names := []
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		names.append(String(mi.name))
	names.sort()
	_check(names == expected, "exact named mesh parts")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed := load(GLB) as PackedScene if ResourceLoader.exists(GLB) else null
	_check(packed != null, "GLB loads")
	if packed == null:
		_finish()
		return
	var scene := packed.instantiate()
	var asset := _budget(scene, "asset")
	_check(asset.tris <= 270 and asset.vertices <= 610 and asset.draws == 1, "single draw prop budget")
	_named(scene, ["ScrapChunk"])
	_check(asset.low.x >= -0.351 and asset.low.y >= -0.351 and asset.low.z >= -0.351
		and asset.high.x <= 0.351 and asset.high.y <= 0.351 and asset.high.z <= 0.351, "scrap inside existing 0.7 m cube")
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
	_check(pickup.name == "BrindleReward" and pickup.find_child("ScrapCore", false, false) is MeshInstance3D
		and pickup.find_child("RewardCanister", false, false) is MeshInstance3D and live.primitive == 1,
		"Brindle keeps a small GLB core inside a procedural canister")
	_check(live.draws == 3, "core, canister and band use three live draws")
	# Its other parts wear the paint that body_pixels_test asks.
	var band := pickup.find_child("BoneBand", true, false) as MeshInstance3D
	_check((band.material_override as StandardMaterial3D).stencil_reference == BodyPixels.NUMBER, "the band keeps its colour inside a danger mark")
	_check(pickup.find_children("*", "CollisionObject3D", true, false).is_empty()
		and pickup.find_children("*", "CollisionShape3D", true, false).is_empty(), "pickup has no collider")
	_check(pickup.global_position.is_equal_approx(Vector3(at.x, at.y - 0.9, at.z))
		and pickup.rotation.is_equal_approx(Vector3.ZERO), "ground placement without hover")
	var record: Dictionary = boss._pickups[0]
	_check(record.value == 7 and record.at == at and record.age == 0.0 and record.source == "spill", "unchanged scrap value and collection record")
	var field := ScrapField.new()
	field.setup()
	var canister := pickup.find_child("RewardCanister", false, false) as MeshInstance3D
	var mat := canister.material_override as ShaderMaterial
	var field_mat := field._material as ShaderMaterial
	_check(mat != null and field_mat != null and mat.shader == field_mat.shader
		and mat.get_shader_parameter("glow_color") == Palette.AMBER
		and mat.shader.code.contains("ALBEDO = COLOR.rgb;"), "uses the shared field shader for the amber reward")
	field.free()
	boss._spawn_pickup(at + Vector3.RIGHT, 9, "returned")
	var other: Node3D = boss._pickups[1].node
	_check(other.find_child("RewardCanister", false, false) is MeshInstance3D
		and other.find_child("ScrapCore", false, false) is MeshInstance3D, "each canister keeps its core and painted body")
	var initial_yaw := pickup.rotation.y
	boss._step_trail(Vector3(200, 200, 200))
	_check(is_equal_approx(pickup.rotation.y - initial_yaw, boss._delta * 2.5), "base pickup spin rate")
	_check_payout_and_radius_contracts(boss)
	_check_planted_payout_mutant()
	_finish()


func _payout_matches(source: String, within_reach: bool, delta_scrap: int, delta_cogs: int, recovered: int, value: int) -> bool:
	if not within_reach:
		return delta_scrap == 0 and delta_cogs == 0 and recovered == 0
	if source == "returned":
		return delta_scrap == value and delta_cogs == 0
	if source == "shed":
		return delta_cogs == 0 and recovered == value
	return delta_scrap == value and delta_cogs == value


func _check_payout_and_radius_contracts(boss) -> void:
	for entry in boss._pickups:
		if is_instance_valid(entry.node):
			entry.node.free()
	boss._pickups.clear()
	var cog_events := []
	var on_cog := func(amount: int, total: int): cog_events.append([amount, total])
	game.events.cogs_collected.connect(on_cog)
	var spot := Vector3(12.0, 2.0, 6.0)
	boss._spawn_pickup(spot, 5, "spill")
	var scrap0: int = game.run.scrap
	var cogs0: int = game.run.cogs
	boss._step_trail(spot + Vector3(Rules.PICKUP_REACH + 0.5, 0.0, 0.0))
	_check(boss._pickups.size() == 1 and _payout_matches("spill", false, game.run.scrap - scrap0, game.run.cogs - cogs0, 0, 5),
		"outside pickup reach does not collect or pay")
	boss._step_trail(spot + Vector3(Rules.PICKUP_REACH - 0.1, 0.0, 0.0))
	_check(boss._pickups.is_empty() and _payout_matches("spill", true, game.run.scrap - scrap0, game.run.cogs - cogs0, 0, 5),
		"spill inside reach pays scrap and cogs 1:1")
	_check(cog_events.size() == 1 and cog_events[0][0] == 5, "spill emits cogs_collected")

	boss._spawn_pickup(spot, 8, "returned")
	var scrap1: int = game.run.scrap
	var cogs1: int = game.run.cogs
	boss._step_trail(spot)
	_check(_payout_matches("returned", true, game.run.scrap - scrap1, game.run.cogs - cogs1, 0, 8),
		"returned pickup pays scrap without minting cogs")
	_check(cog_events.size() == 1, "returned pickup never emits cogs_collected")

	var rec_before: int = int(game.run.metrics.get("recovered", 0))
	var mass_before: int = int(game.run.mass)
	boss._spawn_pickup(spot, 6, "shed")
	var cogs2: int = game.run.cogs
	boss._step_trail(spot)
	_check(_payout_matches("shed", true, 0, game.run.cogs - cogs2, int(game.run.metrics.get("recovered", 0)) - rec_before, 6)
		and int(game.run.mass) - mass_before == 6,
		"shed pickup recovers held spill into mass without minting cogs")

	boss._spawn_pickup(spot, 4, "spill")
	boss._pickups[0]["age"] = Rules.PICKUP_LIFE
	var scrap3: int = game.run.scrap
	var cogs3: int = game.run.cogs
	boss._step_trail(spot + Vector3(100.0, 0.0, 0.0))
	_check(boss._pickups.is_empty() and game.run.scrap == scrap3 and game.run.cogs == cogs3,
		"expired pickup frees without payout")
	game.events.cogs_collected.disconnect(on_cog)


func _check_planted_payout_mutant() -> void:
	_check(not _payout_matches("returned", true, 8, 8, 0, 8), "planted mutant: returned pickup minting cogs is caught")
	_check(not _payout_matches("spill", true, 5, 0, 0, 5), "planted mutant: spill omitting cogs is caught")
	_check(not _payout_matches("spill", false, 5, 5, 0, 5), "planted mutant: outside-reach collection is caught")

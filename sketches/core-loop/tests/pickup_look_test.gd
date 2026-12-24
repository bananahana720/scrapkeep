extends SceneTree

# PLANT --plant-bare -> [the scrap pieces carry their enamel]
# PLANT --plant-smeared -> [cogs, spilled scrap and boss rewards carry none]

const Game := preload("res://src/game.gd")
const Field := preload("res://src/build/scrap_field.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")
const SHADER := "res://assets/shaders/pickup.gdshader"

var t := T.new("pickup_look_test")


func _initialize() -> void:
	_run.call_deferred()


func _pickup(material: Material, color: Color, label: String) -> void:
	var mat := material as ShaderMaterial
	t.check(label + " vertex paint with bounded rim emission", mat != null,
		"pickup must use the opaque vertex-colour rim shader")
	if mat == null:
		return
	t.check(label + " shared pickup shader", mat.shader != null and mat.shader.resource_path == SHADER)
	t.eq(label + " palette glow", mat.get_shader_parameter("glow_color"), color)
	t.near(label + " face emission", mat.get_shader_parameter("face_energy"), 0.06)
	t.near(label + " rim emission", mat.get_shader_parameter("rim_energy"), 1.25)
	t.near(label + " emission ceiling", mat.get_shader_parameter("emission_ceiling"), 1.35)
	var code := mat.shader.code
	t.check(label + " original opaque painted faces", code.contains("ALBEDO = COLOR.rgb;")
		and not code.contains("ALPHA") and not code.contains("unshaded") and not code.contains("void vertex"))
	t.check(label + " view-dependent glow with a ceiling", code.contains("dot(normalize(NORMAL), normalize(VIEW))")
		and code.contains("EMISSION = glow_color.rgb * min(") and code.contains("emission_ceiling"))
	t.check(label + " gentle pulse cannot extinguish rim", code.contains("0.9 + 0.1 * sin(TIME * 2.0)"))


func _enamel(mat: ShaderMaterial) -> Color:
	var set_to: Variant = mat.get_shader_parameter("enamel")
	return set_to if set_to is Color else Color.TRANSPARENT


func _run() -> void:
	var field := Field.new()
	root.add_child(field)
	field.setup()
	for i in 32:
		var item := field._add(Vector3(i * 1.37, 1.4, i * 0.41))
		_pickup(item.material_override, Palette.ARC, "scrap %d" % i)
	var recovery := field._add(Vector3.ZERO, field._cluster_mesh, field._cluster_material)
	_pickup(recovery.material_override, Palette.AMBER, "recovery")
	var scrap_mat := field._material as ShaderMaterial
	var cog_mat := field._cog_material as ShaderMaterial
	t.near("scrap flash_scale defaults to 1.0", float(scrap_mat.get_shader_parameter("flash_scale")), 1.0)
	t.near("cog flash_scale defaults to 1.0", float(cog_mat.get_shader_parameter("flash_scale")), 1.0)
	Field.reduce_flashes = true
	t.near("reduce_flashes dims live scrap flash_scale to 0.55", float(scrap_mat.get_shader_parameter("flash_scale")), 0.55)
	t.near("reduce_flashes dims live cog flash_scale to 0.55", float(cog_mat.get_shader_parameter("flash_scale")), 0.55)
	var dimmed := Field._pickup_material(Palette.ARC)
	t.near("a new pickup material made under reduce_flashes starts at 0.55", float(dimmed.get_shader_parameter("flash_scale")), 0.55)
	if T.plant_active("--plant-bare"):
		scrap_mat.set_shader_parameter("enamel", Color.TRANSPARENT)
	if T.plant_active("--plant-smeared"):
		cog_mat.set_shader_parameter("enamel", Field.ENAMEL)
	t.check("the scrap pieces carry their enamel", _enamel(scrap_mat) == Field.ENAMEL, "%s" % _enamel(scrap_mat))
	var others := [cog_mat, recovery.material_override as ShaderMaterial, dimmed]
	t.check("cogs, spilled scrap and boss rewards carry none", others.all(func(mat: ShaderMaterial) -> bool: return _enamel(mat).a == 0.0),
		"%s" % [others.map(_enamel)])
	Field.reset_for_tests()
	t.eq("reset_for_tests clears reduce_flashes", Field.reduce_flashes, false)
	t.near("reset_for_tests restores live scrap flash_scale to 1.0", float(scrap_mat.get_shader_parameter("flash_scale")), 1.0)
	field.free()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.ctx.calm = true
	var arena := Node3D.new()
	game.add_child(arena)
	game.ctx.boss.arena = arena
	game.ctx.boss._spawn_pickup(Vector3(3, 4, 5), 7, "spill")
	var brindle: Node3D = game.ctx.boss._pickups[0].node
	var canister := brindle.find_child("RewardCanister", false, false) as MeshInstance3D
	_pickup(canister.material_override, Palette.AMBER, "Brindle")
	var reward_material := canister.material_override as ShaderMaterial
	t.check("Brindle reward body is amber", reward_material != null
		and reward_material.get_shader_parameter("glow_color") == Palette.AMBER
		and (canister.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR][0] == Palette.AMBER)
	t.check("Brindle reward uses the shared field shader", canister.material_override is ShaderMaterial
		and reward_material.shader.resource_path == SHADER
		and reward_material.get_shader_parameter("glow_color") == Palette.AMBER)
	t.check("Brindle reward uses a canister silhouette", brindle.name == "BrindleReward"
		and canister != null and canister.mesh is ArrayMesh
		and canister.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() > 0)
	t.check("Brindle reward has a bone band", brindle.find_child("BoneBand", true, false) is MeshInstance3D)
	var rested_y := brindle.position.y
	t.near("Brindle reward has zero vertical hover offset", rested_y, 3.1)
	var reward_aabb := canister.mesh.get_aabb()
	t.near("Brindle reward bottom sits on ground", canister.global_position.y
		+ reward_aabb.position.y * canister.scale.y * brindle.scale.y, 3.1, 0.05)
	t.check("Brindle reward is readable at arena distance", reward_aabb.size.y * canister.scale.y * brindle.scale.y >= 0.5)
	game.ctx.boss._step_trail(Vector3(200, 200, 200))
	t.near("Brindle reward has zero hover offset", brindle.position.y, rested_y)
	t.check("Brindle reward remains grounded after a field tick", is_equal_approx(brindle.position.y, rested_y))
	var vault = game.ctx.spawner.spawn_enemy("vault", Vector3(0, 30, 0))
	var lamp := vault.find_child("VaultLamp", true, false) as MeshInstance3D
	t.check("vault has its modelled lamp", lamp != null)
	if lamp != null:
		var material := lamp.get_active_material(0) as StandardMaterial3D
		t.check("vault lamp reads as lit amber while locked", material != null
			and material.albedo_color.is_equal_approx(Palette.AMBER)
			and material.emission.is_equal_approx(Palette.AMBER)
			and material.emission_enabled and material.emission_energy_multiplier > 0.0)
	var hatches := 0
	for side in 4:
		var hatch: Node = vault.find_child("VaultHatch%d" % side, true, false)
		hatches += 1 if hatch is Node3D else 0
	t.eq("vault has four hatch rings", hatches, 4)
	t.check("vault combines hatches into one charcoal draw", vault.find_child("VaultHatches", true, false) is MeshInstance3D)
	t.check("vault adds no per-instance light", vault.find_children("*", "Light3D", true, false).is_empty())
	vault.hp = 1.0
	game.combat.strike(vault, "runner", 10.0)
	t.check("vault opening extinguishes the lamp", vault._opened and vault._lamp_material.emission_energy_multiplier == 0.0)
	t.check("vault open cue drops the hatch ring", vault._hatch_model.position.y < 0.0)
	_credit_flight(game)
	game.free()
	quit(t.verdict())


func _credit_flight(game: Game) -> void:
	var build = game.ctx.build
	var flight = game.presentation.vfx.root.get_node("PickupFlight")
	var at := Vector3(40.0, 4.0, 80.0)
	var speed := Vector3(23.0, 0.0, -7.0)
	game.player.reset_to(at, speed)
	build.scrap.clear()
	game.presentation.vfx.clear()
	var scrap: int = game.run.scrap
	var cogs: int = game.run.cogs
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	build.scrap.drop_line(at - Vector3.UP * 1.2, Vector3.RIGHT, 0.0, 1, rng)
	build.scrap.drop_cogs(at - Vector3.UP * 1.2, 2)
	build.collect_pickups(at, speed.length(), 1.0 / 90.0)
	t.check("both rewards credited before flight", game.run.scrap == scrap + 1 and game.run.cogs == cogs + 2 and flight.visible)
	flight.step(0.15, at, Basis.IDENTITY, Vector3.ONE)
	t.check("each receipt carries its own shape", flight.get_node("Plates").multimesh.visible_instance_count == 1
		and flight.get_node("Gears").multimesh.visible_instance_count == 2)
	flight.step(1.0, at + speed, Basis.IDENTITY, Vector3.ONE)
	t.check("landing neither pays again nor slows the ball", game.run.scrap == scrap + 1 and game.run.cogs == cogs + 2
		and game.player.state.velocity.is_equal_approx(speed) and not flight.visible)
	var reduced: bool = game.camera.reduced_motion
	game.camera.reduced_motion = true
	game.events.scrap_collected.emit(1, at, game.run.scrap)
	game.events.cogs_collected.emit(2, game.run.cogs)
	t.check("reduced motion skips the flight", not flight.visible)
	game.camera.reduced_motion = reduced

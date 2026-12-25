extends SceneTree

const Game := preload("res://src/game.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Warden := preload("res://src/combat/warden.gd")
const Gear := preload("res://src/presentation/pilot_gear_kit.gd")
const T := preload("res://tests/support/t.gd")

var checks := T.new("warden_glow_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	var guard := Guard.on
	Guard.on = true
	var pod := Node3D.new()
	var gauges: MeshInstance3D = Gear.mount_cockpit_rig(pod).gauges
	checks.check("dashboard clears the pilot", gauges.position.y + gauges.get_aabb().end.y < 0.0)
	var lit := false
	for i in gauges.mesh.get_surface_count():
		var mat := gauges.get_active_material(i) as StandardMaterial3D
		if mat.emission_enabled:
			lit = mat.emission_energy_multiplier > 0.1 and mat.emission_energy_multiplier <= Guard.emit(2.0)
	checks.check("dial faces stay lit with FlashGuard", lit)
	pod.free()
	for anchor in [false, true]:
		await _check_bodies(game, anchor)
	Guard.on = guard
	game.queue_free()
	await process_frame
	await process_frame
	quit(checks.verdict())


func _check_bodies(game, anchor: bool) -> void:
	for row in [[2, "reactor", "meltdown"], [4, "swarm", "brood"], [5, "mind", ""], [6, "mind", "choir"]]:
		var spec: Dictionary = game.combat.warden_spec(row[0])
		spec.merge({"harpoon_anchor": anchor, "stage": row[0], "family": row[1], "variant": row[2]}, true)
		var warden := Warden.new()
		game.add_child(warden)
		warden.setup(game.player, game.ctx.terrain, game, func(): return false, 1.0, spec)
		game.events.enemy_spawned.emit(warden, "warden")
		await process_frame
		var rec: Dictionary = game.presentation.hero_assets.warden_of(warden)
		if row[1] == "mind":
			var glaze: Color = rec.materials.ancient_enamel.albedo_color
			var trim = rec.materials.paint if anchor else rec.materials.bare_metal
			checks.check("stage %d has warm porcelain and gold fittings" % row[0],
				glaze.r > glaze.b and glaze.get_luminance() > 0.75 and glaze.s < 0.25
				and trim.metallic > 0.35 and trim.albedo_color.r > trim.albedo_color.b + 0.2)
		else:
			var tool = rec.materials.ancient_light if anchor else rec.mantle_tool
			var energy: float = tool.emission_energy_multiplier * tool.emission.v
			checks.check("%s glows at rest within the comfort limit" % row[2],
				tool.emission_enabled and energy > 0.1 and energy <= Guard.emit(2.0))
			# Teal is the player's: the second one's light is cold and all but white.
			checks.check("%s has its own glow hue" % row[2],
				tool.emission.r > tool.emission.g if row[1] == "reactor" else tool.emission.b > tool.emission.r and tool.emission.s < 0.2)
		warden.queue_free()
	await process_frame

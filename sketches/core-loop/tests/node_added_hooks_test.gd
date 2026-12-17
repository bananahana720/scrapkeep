extends SceneTree

# Verifies Deliverable 2: HeroAssets, W50AssetHooks, and RivetKit do not register global
# SceneTree.node_added or node_removed listeners during gameplay (for Salt or Rivet), while
# every real dressing target (consumable drop, fabricator station, dropped active, Sable stake,
# accretion chunk/part, reward gate, and Warden) still dresses via targeted host signals.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Accretion := preload("res://src/build/accretion.gd")
const ClassDef := preload("res://src/core/class_def.gd")

const FORBIDDEN_GLOBAL := [
	"res://src/presentation/hero_assets.gd",
	"res://src/presentation/w50_asset_hooks.gd",
	"res://src/combat/rivet_kit.gd",
]

var _t := T.new("node_added_hooks_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_pilot(0, "default pilot")
	await _check_pilot(-1, "rivet")
	quit(_t.verdict())


func _check_pilot(pilot_idx: int, label: String) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	var idx := pilot_idx
	if idx < 0:
		var defs := ClassDef.all()
		idx = 0
		for i in defs.size():
			if defs[i].id == "runner_gunner":
				idx = i
				break
	game.flow.press_start()
	game.flow.choose_class(idx)
	if pilot_idx < 0:
		var rivet_def: Resource = ClassDef.by_id("runner_gunner")
		game.run.class_def = rivet_def
		game.player.fit_class(rivet_def)
		game.events.stage_entered.emit(1, false)
	for _i in 8:
		await physics_frame
	await process_frame
	game.ctx.calm = true

	var added := _signal_scripts(node_added)
	var removed := _signal_scripts(node_removed)
	for path in FORBIDDEN_GLOBAL:
		_t.check("%s: %s not on global node_added" % [label, path.get_file()], not added.has(path), str(added))
		_t.check("%s: %s not on global node_removed" % [label, path.get_file()], not removed.has(path), str(removed))

	if pilot_idx == 0:
		# 1. W50AssetHooks: ConsumableDrop under ctx.root.
		var drop := Node3D.new()
		drop.name = "ConsumableDrop_scrap_dice"
		game.add_child(drop)
		# 2. W50AssetHooks: WorldScrapper under Fabricators.
		var scrapper := Node3D.new()
		scrapper.name = "WorldScrapper"
		var sbox := MeshInstance3D.new()
		sbox.mesh = BoxMesh.new()
		scrapper.add_child(sbox)
		game.build.fabricators.add_child(scrapper)
		# 3. W50AssetHooks: DroppedActive under Combat.
		var active := Node3D.new()
		active.name = "DroppedActive"
		active.set_meta("active_id", "magnet_sling")
		game.combat.add_child(active)
		# 4. W50AssetHooks: Stake under SableStakes.
		var stake := Node3D.new()
		stake.name = "Stake"
		game.combat.ultimate.stakes.add_child(stake)
		# 5. HeroAssets: Accretion chunk + Part_* crafted node.
		var chunk := MeshInstance3D.new()
		chunk.name = "ProbeChunk"
		chunk.mesh = BoxMesh.new()
		game.build.accretion.add_child(chunk)
		var part := Node3D.new()
		part.name = "Part_probe"
		var crafted := MeshInstance3D.new()
		crafted.name = Accretion.CRAFTED_NODE
		crafted.mesh = BoxMesh.new()
		part.add_child(crafted)
		game.build.accretion.add_child(part)
		# 6. HeroAssets: RewardGates gate child via real gates.open().
		game.build.gates.open(["hot_rivets"], game.player.ball_position(), Vector3.FORWARD, [])
		var gate: Node = null
		for child in game.build.gates.get_children():
			if child is Node3D:
				gate = child
				break
		# 7. HeroAssets: Warden spawned via Combat.spawn_enemy.
		var warden = game.combat.spawn_enemy("warden", game.player.ball_position() + Vector3(12.0, 0.0, 0.0))

		await process_frame
		await process_frame

		_t.check("ConsumableDrop dressed via targeted host hook", drop.has_meta("w50_dressed"))
		_t.check("WorldScrapper dressed via Fabricators hook", scrapper.has_node("StationModel"))
		_t.check("DroppedActive dressed via Combat hook", active.has_node("ActivePodModel"))
		_t.check("SableStakes/Stake dressed via Stakes hook", stake.has_node("SableStakeModel"))
		_t.check("Accretion chunk dressed via Accretion hook", chunk.get_child_count() > 0 or chunk.material_override != null or chunk.has_meta("hero_dressed"))
		_t.check("RewardGate dressed via RewardGates hook", gate != null and gate.has_node("HeroArch"))
		_t.check("Warden dressed via enemy_spawned hook", warden != null and warden.get_node_or_null("WardenLook") != null and (warden.has_node("HeroWarden") or warden.get_node("WardenLook").get_child_count() > 0))

	var ctx_ref: WeakRef = weakref(game.ctx)
	var terrain_ref: WeakRef = weakref(game.ctx.terrain)
	game.free()
	await process_frame
	_t.check("%s: freed game releases context" % label, ctx_ref.get_ref() == null)
	_t.check("%s: freed game releases terrain" % label, terrain_ref.get_ref() == null)


func _signal_scripts(sig: Signal) -> Array[String]:
	var out: Array[String] = []
	for conn in sig.get_connections():
		var obj = conn["callable"].get_object()
		if obj != null and obj.get_script() is Script:
			out.append((obj.get_script() as Script).resource_path)
	return out

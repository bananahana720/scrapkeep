extends SceneTree

const Ability := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const Relics := preload("res://src/build/relics.gd")
const T := preload("res://tests/support/t.gd")

const PILOT := "line_splicer"
const PAIRS := [
	["return_wire", "brass_loop"],
	["fault_tap", "reserve_bobbin"],
	["storm_collar", "double_spool"],
]

var _t := T.new("patch_relics_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var kits: Array = ClassDef.all().map(func(kit): return kit.id)
	_t.eq("The relic table covers every playable pilot", Relics.PILOTS, kits)
	for world in [1, 2, 3]:
		var pair: Array = Relics.eligible(PILOT, {}, null, world)
		_t.eq("Patch finds two working choices in world %d" % world, pair, PAIRS[world - 1])
		if pair.size() != 2:
			continue
		var held := Relics.held([Relics.part_of(pair[0])])
		_t.eq("The other choice still fits in world %d" % world, Relics.eligible(PILOT, held, null, world), [pair[1]])
		_t.check("Patch has a kit change in world %d" % world, not Relics.eligible_swaps(PILOT, {}, null, world).is_empty())
		_t.check("Sable cannot draw Patch's relics in world %d" % world, pair.all(func(r): return not Relics.fits(r, "pylon_engineer")))
	_t.eq("Patch has a later-world alternate line", Relics.alt_loadouts(PILOT), ["fuse_train"])
	if not Relics.has("return_wire"):
		quit(_t.verdict())
		return

	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.bot_driven = false
	var source := Intent.Scripted.new()
	game.player.source = source
	var profile = game.ctx.profile
	profile.unlock_pilot(PILOT)
	_t.check("The alternate launch kit waits for Patch's mark", not MetaOptions.equip_alt_loadout(profile, "alt_patch_return_wire"))
	profile.earn("brindle_mark_patch", 1.0)
	_t.check("Patch's mark opens Return Wire at Camp", MetaOptions.equip_alt_loadout(profile, "alt_patch_return_wire"))
	_t.check("Patch launches from the title", game.flow.launch_from_title(ClassDef.by_id(PILOT)))
	for i in 8:
		await physics_frame
	game.flow.take_start_pick(0)
	var abilities = game.player.abilities
	_t.eq("Return Wire replaces Jumper Splice", abilities.id_of(Ability.LINE), "bank_arc")
	_t.eq("The starting line is issued once", game.run.part_count(Relics.part_of("return_wire")), 1)
	_check_wire(game)
	await _check_recovery_tools(game)
	_check_splices(game)
	for pair in PAIRS:
		for id in pair:
			game.run.parts.clear()
			game.build.sync_relics()
			var slot := Relics.slot_of(id)
			var before: int = abilities.slot(slot).max_charges
			game.run.add_part(Relics.part_of(id), "cache")
			game.build.sync_relics()
			game.build.sync_relics()
			if Relics.swap_of(id) != "":
				_t.eq("%s changes the equipped ability" % id, abilities.id_of(slot), Relics.swap_of(id))
			else:
				_t.eq("%s banks one extra use without stacking on sync" % id, abilities.slot(slot).max_charges, before + 1)
			if id == "fault_tap":
				abilities.grant(Ability.SPECIAL)
				game.events.slammed.emit(game.player.shown_position(), 1.0, 1.0)
				_t.check("Fault Tap spends one charged discharge on a slam", not abilities.ready(Ability.SPECIAL))
			if id == "storm_collar":
				abilities.grant(Ability.SPECIAL)
				source.press = {"special_pressed": true}
				for n in 4:
					await physics_frame
				var halo: Dictionary = game.combat.relic_swaps.active_vfx_snapshot().orbit_halo
				_t.check("A discharge wraps Patch in a live collar", float(halo.get("left", 0.0)) > 0.0)
				_t.eq("The collar carries Patch's pilot colour", halo.get("color"), ClassDef.PATCH_COLOR)
				await process_frame
				await process_frame
				var hooks = game.presentation.w50_assets
				var visible := 0
				for orb in hooks.find_children("halo_orb_*", "Node3D", true, false):
					if orb.is_visible_in_tree() and orb.global_position.distance_to(game.player.shown_position()) < 10.0:
						visible += 1
				_t.eq("three moving collar pieces actually surround the ball", visible, 3)
	game.run.parts.clear()
	game.run.add_part(Relics.part_of("fuse_train"), "cache")
	game.build.sync_relics()
	var line: Dictionary = game.combat.line_skill_row(abilities.id_of(Ability.LINE))
	var anchor: Vector3 = game.player.shown_position() + 24.0 * Vector3.RIGHT
	game.player.grapple_to(anchor, Vector3.UP, null)
	line.on_world.call(anchor, 1.0, 1.0)
	var charges: Array = game.combat.sticky.live(true)
	_t.eq("Fuse Train lays three charges on Patch's line", charges.size(), 3)
	_t.eq("The charge marks carry Patch's colour", game.combat.relic_swaps.last_swap.get("color"), ClassDef.PATCH_COLOR)
	_t.check("The Camp preference survives temporary relics", MetaOptions.equipped_alt_loadouts(profile, PILOT).has(Ability.LINE))
	MetaOptions.clear_alt_loadout(profile, PILOT, Ability.LINE)
	game.flow.show_title()
	game.flow.launch_from_title(ClassDef.by_id(PILOT), true)
	await physics_frame
	_t.eq("A fresh run restores the original line", abilities.id_of(Ability.LINE), "jumper_splice")
	_t.eq("The fresh kit has no leftover relic", Relics.held(game.run.parts), {})
	game.free()
	await process_frame
	quit(_t.verdict())


func _check_splices(game) -> void:
	var player = game.player
	var swaps = game.combat.relic_swaps
	var origin: Vector3 = player.shown_position()
	var mid := origin + Vector3(0, 4, -13)
	var a := mid + Vector3.LEFT * 9.0
	var b := mid + Vector3.RIGHT * 9.0
	var targets := []
	var taps := {}
	for at in [mid, mid + Vector3.UP * 7.0, b + Vector3.RIGHT * 7.0, mid + Vector3.FORWARD * 5.0]:
		var foe = game.ctx.spawner.spawn_enemy("chaser", at)
		foe.global_position = at
		foe.max_hp = 10000.0
		foe.hp = foe.max_hp
		targets.append(foe)
	var marks = game.presentation.status_marks
	marks.sync_all()
	_t.check("an idle machine has no heat mark", not marks.active_statuses(targets[2]).has("slag"))
	game.combat.apply_heat(targets[2], targets[2].global_position)
	marks.sync_all()
	_t.check("a live heat mark reaches the renderer", marks.active_statuses(targets[2]).has("slag"))
	var listen := func(enemy: Node3D, kind: String, _force: float):
		if kind == "arc" and enemy in targets:
			var target := targets.find(enemy)
			taps[target] = taps.get(target, 0) + 1
	game.events.enemy_struck.connect(listen)
	for hz in [60, 90, 120]:
		swaps.reset()
		taps.clear()
		player.reset_to(origin, Vector3.FORWARD * 32.0)
		player.grapple_to(a, Vector3.UP)
		swaps.step(1.0 / hz, targets)
		_t.check("one hook alone does not shock anything at %d Hz" % hz, taps.is_empty())
		player.release_grapple()
		player.grapple_to(b, Vector3.UP)
		_t.eq("laying a wire preserves the roll at %d Hz" % hz, player.state.velocity, Vector3.FORWARD * 32.0)
		for i in hz * 2:
			swaps.step(1.0 / hz, targets)
		_t.eq("only machines touching the wire take four pulses at %d Hz" % hz, taps, {0: 4})
		_t.check("the span finishes at %d Hz" % hz, swaps.active_vfx_snapshot().get("chords", []).is_empty())
		taps.clear()
		player.reset_to(origin)
		player.grapple_to(a, Vector3.UP)
		player.release_grapple()
		player.chain.let_go()
		_t.check("the loose end starts live at %d Hz" % hz, player.chain.active())
		for i in hz:
			player.chain.tick(1.0 / hz, true, false)
		_t.check("a planted loose end times out at %d Hz" % hz, not player.chain.active())
		player.grapple_to(b, Vector3.UP)
		swaps.step(1.0 / hz, targets)
		_t.check("the loose end expires on the ground at %d Hz" % hz, taps.is_empty())
	swaps.reset()
	player.reset_to(origin)
	player.grapple_to(a, Vector3.UP)
	player.release_grapple()
	player.reset_to(origin)
	player.grapple_to(b, Vector3.UP)
	taps.clear()
	swaps.step(0.02, targets)
	_t.check("a reset cannot leave a loose live end", taps.is_empty())
	player.release_grapple()
	player.reset_to(origin)
	player.grapple_to(a, Vector3.UP)
	player.release_grapple()
	player.grapple_to(b, Vector3.UP)
	swaps.reset()
	swaps.step(0.02, targets)
	_t.check("a stage change removes both the wire and its hits", taps.is_empty())
	_check_splice_build(game, a, b, targets, taps)
	game.events.enemy_struck.disconnect(listen)
	player.reset_to(origin)


func _check_splice_build(game, a: Vector3, b: Vector3, enemies: Array, taps: Dictionary) -> void:
	var player = game.player
	var swaps = game.combat.relic_swaps
	var origin: Vector3 = player.shown_position()
	swaps.reset()
	player.reset_to(origin)
	player.grapple_to(a, Vector3.UP)
	player.release_grapple()
	player.grapple_to(a + Vector3.RIGHT * 0.05, Vector3.UP)
	_t.check("a second hook in the same socket makes no wire", swaps.active_vfx_snapshot().chords.is_empty())
	player.reset_to(origin)
	var mid := a.lerp(b, 0.5)
	player.grapple_to(mid + Vector3.DOWN * 4.0, Vector3.UP)
	player.release_grapple()
	player.grapple_to(mid + Vector3.UP * 4.0, Vector3.UP)
	taps.clear()
	var view = game.presentation.line_view
	swaps.step(0.22, [])
	view.step(0.02)
	var drawn = view.get_node_or_null("LiveWire")
	_t.check("the cable stays visible between pulses", drawn != null and drawn.visible and drawn.mesh.get_surface_count() > 0)
	swaps.step(1.5, enemies)
	view.step(0.02)
	_t.check("an expired cable is invisible", drawn == null or not drawn.visible)
	_t.eq("a vertical wire preserves all three remaining beats on a long tick", taps, {0: 3})
	player.reset_to(origin)
	player.grapple_to(a, Vector3.UP)
	var line: Dictionary = game.combat.line_skill_row(player.abilities.id_of(Ability.LINE))
	line.on_world.call(a, 1.0, 1.0)
	_t.eq("the launch leaves a wire on the exit line", swaps.active_vfx_snapshot().chords.size(), 1)
	_t.check("the exit throws Patch off the hook", player.bank_last.get("exit", 0.0) > 0.0)
	swaps.reset()
	var original_tree = player.tree
	var tree = original_tree.get_script().new()
	player.tree = tree
	tree.reset(PILOT)
	tree.open_checkpoint()
	_t.check("Lead Clamp is a real early choice", tree.pick("p_lead_clamp"))
	tree.open_checkpoint()
	_t.check("a wider wire can also linger", tree.pick("p_bridge_nest"))
	enemies[3].global_position = mid + Vector3.FORWARD * 3.0
	taps.clear()
	player.reset_to(origin)
	player.grapple_to(a, Vector3.UP)
	player.release_grapple()
	player.grapple_to(b, Vector3.UP)
	for tick in 135:
		swaps.step(1.0 / 90.0, enemies)
	_t.eq("a wide, lingering span catches two machines six times each", taps, {0: 6, 3: 6})
	_t.check("an extended wire ends on time", swaps.active_vfx_snapshot().chords.is_empty())
	tree.reset(PILOT)
	tree.open_checkpoint()
	tree.pick("p_lead_clamp")
	tree.open_checkpoint()
	_t.check("Ground Bus is the other branch", tree.pick("p_ground_bus"))
	var field = game.build.field
	field.clear()
	field.register_material("water", func(p: Vector3) -> Dictionary:
		return {"surface_y": a.y} if minf(p.distance_to(a), p.distance_to(b)) < 2.0 else {})
	player.reset_to(origin)
	player.grapple_to(a, Vector3.UP)
	player.release_grapple()
	player.grapple_to(b, Vector3.UP)
	_t.eq("the first spill connects two pools", field.zone_count(), 2)
	field.clear()
	swaps.reset()
	tree.reset(PILOT)
	for id in ["p_splice_vault", "p_coil_snatch", "p_hook_tap"]:
		tree.open_checkpoint()
		_t.check("pick %s" % id, tree.pick(id))
	player.reset_to(origin)
	player.abilities.refill()
	player.abilities.spend(Ability.LINE)
	var slot = player.abilities.slot(Ability.LINE)
	var recharge: float = slot.recharge
	player.grapple_to(a, Vector3.UP)
	player.release_grapple()
	player.grapple_to(b, Vector3.UP)
	swaps.step(0.25, [])
	_t.eq("an empty wire cannot recharge a launch", slot.recharge, recharge)
	for i in 3:
		swaps.step(0.25, enemies)
	_t.eq("a crowded wire recharges just once", slot.recharge, recharge + 2.0)
	player.abilities.refill()
	player.tree = original_tree
	player.fit_class(ClassDef.by_id("pylon_engineer"))
	player.reset_to(origin)
	player.grapple_to(a, Vector3.UP)
	player.release_grapple()
	player.grapple_to(b, Vector3.UP)
	_t.check("Sable uses the two hooks without a live strand", swaps.active_vfx_snapshot().chords.is_empty())
	player.fit_class(ClassDef.by_id(PILOT))
	player.reset_to(origin)


func _check_wire(game) -> void:
	var ball: Vector3 = game.player.shown_position()
	var anchor := ball + 24.0 * Vector3.RIGHT
	var field = game.build.field
	field.register_material("water", func(p: Vector3) -> Dictionary:
		return {"surface_y": ball.y} if minf(p.distance_to(ball), p.distance_to(anchor)) < 3.0 else {})
	var cast: Dictionary = game.combat.line_skill_row(game.player.abilities.id_of(Ability.LINE))
	var before: int = field.zone_count()
	game.player.kit.anchor = anchor
	cast.on_world.call(anchor, 1.0, 1.0)
	_t.eq("Return Wire electrifies separate pools at both ends", field.zone_count() - before, 2)
	_t.check("Banking still launches Patch", float(game.player.bank_last.get("exit", 0.0)) > 0.0)
	cast.on_world.call(anchor, 1.0, 1.0)
	_t.eq("Reusing a live wire refreshes the same pools", field.zone_count() - before, 2)
	field.clear()
	game.run.parts.clear()
	game.run.add_part(Relics.part_of("arc_sling"), "cache")
	game.build.sync_relics()
	_t.eq("The control still has water to charge", field.material_at(ball).get("material"), "water")
	cast.on_world.call(anchor, 1.0, 1.0)
	_t.eq("An ordinary arc chord cannot charge the water", field.zone_count(), 0)


func _check_recovery_tools(game) -> void:
	var field = game.build.field
	var at: Vector3 = game.player.ball_position()
	field.register_material("water", func(p: Vector3) -> Dictionary:
		return {"surface_y": at.y} if p.distance_to(at) < 4.0 else {})
	game.run.parts.clear()
	game.run.relics.clear()
	game.build.sync_relics()
	field.clear()
	game.events.grapple_released.emit()
	game.events.landed.emit(8.0)
	await physics_frame
	await physics_frame
	_t.check("unmodified releases and landings leave water open", field.slab_count() == 0 and field.steam_cloud_count() == 0)
	_t.check("the spool fits Patch's line", game.run.add_relic("double_spool", "cache"))
	game.build.sync_relics()
	game.events.grapple_released.emit()
	await physics_frame
	await physics_frame
	_t.eq("the spare spool freezes a foothold as the line leaves the drum", field.slab_count(), 1)
	field.clear()
	_t.check("the reserve winding fits beside the spool", game.run.add_relic("reserve_bobbin", "cache"))
	game.build.sync_relics()
	game.events.landed.emit(8.0)
	await physics_frame
	await physics_frame
	_t.eq("the hot bobbin vents exactly one steam lift on wet landings", field.steam_cloud_count(), 1)
	var reactions := []
	field.resolved.connect(func(row): reactions.append(row.element))
	field.clear()
	game.run.relics[Relics.slot_of("double_spool")] = "double_spool"
	game.run.relics[Relics.slot_of("reserve_bobbin")] = "reserve_bobbin"
	game.build.sync_relics()
	game.events.grapple_released.emit()
	await physics_frame
	await physics_frame
	_t.eq("a saved spool and its fitted part still fire once", reactions, ["frost"])
	field.clear()
	game.events.landed.emit(8.0)
	await physics_frame
	await physics_frame
	_t.eq("a saved bobbin and its fitted part still fire once", reactions, ["frost", "heat"])
	game.run.relics.clear()
	game.run.parts.clear()
	game.build.sync_relics()
	field.clear()
	game.events.grapple_released.emit()
	game.events.landed.emit(8.0)
	await physics_frame
	await physics_frame
	_t.check("unfitting both tools stops the reactions", field.slab_count() == 0 and field.steam_cloud_count() == 0)

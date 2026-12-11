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
	_t.eq("Return Wire replaces Bank Shot", abilities.id_of(Ability.LINE), "bank_arc")
	_t.eq("The starting line is issued once", game.run.part_count(Relics.part_of("return_wire")), 1)
	_check_wire(game)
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
	game.flow.new_run()
	await physics_frame
	_t.eq("A fresh run restores the original line", abilities.id_of(Ability.LINE), "bank_shot")
	_t.eq("The fresh kit has no leftover relic", Relics.held(game.run.parts), {})
	game.free()
	await process_frame
	quit(_t.verdict())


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

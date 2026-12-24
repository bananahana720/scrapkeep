extends SceneTree

const SimClock := preload("res://src/core/sim_clock.gd")
const Game := preload("res://src/game.gd")
const Parts := preload("res://src/build/parts.gd")
const Companion := preload("res://src/core/companion.gd")
const Meta := preload("res://src/core/meta_options.gd")
const Story := preload("res://src/core/pilot_story.gd")
const Offers := preload("res://src/combat/actives/active_offers.gd")


var game
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func _run() -> void:
	SimClock.ticks = true
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	await process_frame
	game.flow.enter_stage(1, Vector3.ZERO, false)
	game.world.activities.finish_build()
	_projection()
	_meta()
	_recipes()
	_carry()
	game.queue_free()
	await process_frame
	await process_frame
	SimClock.reset_for_tests()
	print("build_projection_test: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(1 if failures else 0)


func _projection() -> void:
	var run = game.run
	game.tuning.set_option("actives", "on")
	var rack = game.combat.actives
	rack.rack("scrap_rocket")
	var ids := Parts.rows().keys().filter(func(id): return Parts.maker_of(id) == "spillway_works")
	run.add_part(ids[0], "test")
	run.add_part(ids[0], "test")
	var change: Dictionary = game.build.preview_change("", ids[1])
	_check(change.before.spillway_works == 2 and change.after.spillway_works == 3, "distinct pieces")
	_check("full_pressure" in change.gained and not change.completed.is_empty(), "set and synergy")
	run.add_part(ids[1], "test")
	var held: Array = run.parts.duplicate()
	change = game.build.preview_change(Offers.offer_id("scrap_rocket"), Offers.offer_id("silo_battery"))
	_check("full_pressure" in change.lost and rack.active_id == "scrap_rocket", "active loss")
	change = game.build.preview_change(ids[0], "")
	_check(change.stacks[ids[0]] == -1 and change.lost.is_empty() and held == run.parts, "duplicate")


func _meta() -> void:
	var profile = game.ctx.profile
	profile.earn("ach_meta_spare_reroll", 1.0)
	game.progress.reconcile_settled()
	game.progress.reconcile_settled()
	_check(game.progress.has_extra_reroll(), "earned spare hook")
	_check(Meta.open_earned(profile).is_empty() and profile.option_ids().count("spare_reroll") == 1, "one grant")
	var story = Story.new()
	for id in Story.pair_ids():
		_check(story.next_pair_beat(id, profile).length() >= 10, "authored hint " + id)


func _recipes() -> void:
	var rig = game.build.field_rig
	for world in [1, 2, 3]:
		game.flow.enter_stage(game.ctx.stages.last_of(world), Vector3.ZERO, false)
		_check(rig.recipes().size() >= 2 and not rig.select_recipe("missing"), "recipe options")
		for recipe in rig.recipes():
			_check(rig.select_recipe(recipe.id) and rig.equipped_parts() == recipe.parts, recipe.name)
			var at: Vector3 = game.player.shown_position()
			game.player.set_velocity_now(Vector3.RIGHT * 20.0)
			game.events.dashed.emit(Vector3.RIGHT)
			game.events.shot_fired.emit("test", at, at + Vector3.RIGHT)
			rig.slam(at)
			_check(rig.jury_chains() > 0 and rig.last_reaction != "", "live reaction " + recipe.name)


func _carry() -> void:
	var run = game.run
	var model := Companion.new()
	model.acquire("primer_coil")
	model.acquire("escape_vent")
	model.assemble(["primer_coil", "escape_vent"])
	game.tuning.set_option("carry_core", "on")
	run.stage = 5
	run.companion = model.to_dict()
	run.bonus_cores = 1
	var shop = game.build.shop
	_check(shop.stow_preview() == "escape_vent" and shop.stow_core().ok, "displaced socket")
	run.enter_stage(6)
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var doc: Dictionary = run.to_entrance_doc()
	_check(run.from_entrance_doc(doc), "continue")
	run.restore()
	_check(run.bonus_cores == 1 and run.companion.sockets == ["primer_coil", "escape_vent"] and not shop.stow_open(), "restored once")

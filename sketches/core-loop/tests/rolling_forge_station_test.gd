extends SceneTree

const SimClock := preload("res://src/core/sim_clock.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const Game := preload("res://src/game.gd")
const Parts := preload("res://src/build/parts.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const Companion := preload("res://src/core/companion.gd")
const Meta := preload("res://src/core/meta_options.gd")
const Story := preload("res://src/core/pilot_story.gd")
const Offers := preload("res://src/combat/actives/active_offers.gd")

const Intent := preload("res://src/movement/intent.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const RewardView := preload("res://src/ui/reward_view.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")

class RecordingKeyboard:
	extends Intent.Keyboard
	var buttons := []

	func consume_button(button: JoyButton) -> void:
		buttons.append(button)
		super.consume_button(button)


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
	await _station()
	_closed_in_a_fight()
	_recipes()
	_carry()
	await _greeting()
	game.queue_free()
	await process_frame
	await process_frame
	SimClock.reset_for_tests()
	print("rolling_forge_station_test: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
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


func _station() -> void:
	var station = game.build.economy
	var run = game.run
	var at: Vector3 = game.world.activities.sites[0].global_position
	run.add_cogs(500)
	for hz in [60, 90, 120]:
		var first := INF
		for frame in hz:
			var distance: float = 28.0 - 20.0 * frame / hz
			game.player.reset_to(at + Vector3.UP * distance, Vector3.DOWN * 20.0)
			station.step()
			if station.preview != "" and first == INF:
				first = distance
			if distance > 12.0 and station.station != "":
				_check(false, "early commit at %d Hz" % hz)
		_check(absf(first - 22.0) < 0.4 and station.station == "Salvage", "approach at %d Hz" % hz)
	game.player.reset_to(at + Vector3.UP * 20.0)
	station.step()
	var stock: Array = station.offers().map(func(row): return row.part_id)
	_check(stock.size() >= 2 and not station.commit(station.revision), "preview only")
	game.player.reset_to(at + Vector3.UP * 27.0)
	station.step()
	_check(not station.preview, "leave")
	game.player.reset_to(at, Vector3.RIGHT * 15.0)
	station.step()
	_check(stock == station.offers().map(func(row): return row.part_id), "same shelf")
	await _controls(station)
	station.select_offer(0)
	var held: Array = run.parts.duplicate()
	var wallet: int = run.cogs
	var stale: int = station.revision
	station.select_offer(1)
	var fuel: String = station.fuel()
	_check(not station.commit(stale) and not station.select_fuel("missing"), "stale selection")
	run.cogs = 0
	_check(not station.commit(station.revision) and run.parts == held, "unaffordable")
	run.cogs = wallet
	_check(not Fabricators.press_quote("hot_rivets", "missing", run).ok, "no implicit sacrifice")
	_check(run.parts == held and run.cogs == wallet, "failed quotes cost nothing")
	var ws = game.workshop()
	ws.armed = true
	ws.station_prompt.sync(station, ws.ACTIONS, ws.screen_size())
	_check(ws.station_prompt.text.contains("cogs") and not ws.station_prompt is Label, "strip")
	if "--capture" in OS.get_cmdline_user_args():
		ws.station_prompt.visible = true
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../../artifacts/local/forge.png"))
	var velocity: Vector3 = game.player.state.velocity
	var target: String = station.pick
	var quote: Dictionary = station.offers().filter(func(row): return row.selected).front()
	var price := RingRows.recast_price(run.stage) - RingRows.scrap_credit(run.stage)
	_check(quote.part_id == target and quote.net_cogs == -price, "salvage quote includes scrap credit")
	var rev: int = station.revision
	_check(station.commit(rev) and not station.commit(rev), "exchange once")
	_check(run.parts.count(fuel) == held.count(fuel) - 1 and run.parts.count(target) == held.count(target) + 1
		and run.cogs == wallet + quote.net_cogs, "exact exchange")
	_check(game.player.state.velocity == velocity and not paused, "momentum")
	station.step()
	var cell: Dictionary = station.cell()
	_check(not cell.is_empty() and station.commit(station.revision) and cell.part_id in run.parts, "take remaining cell")


# The flow as the shop reads it, with a Warden fight that can be switched on.
class Fight:
	var beacon
	var sealed := true
	var on := false

	func engaged() -> bool:
		return on

	func in_stage() -> bool:
		return true

	func state_name() -> String:
		return "beacon"


# The repair vent lies inside the Warden's ring, so a fight there would keep its panel open.
func _closed_in_a_fight() -> void:
	var station = game.build.economy
	var run = game.run
	var beacon = game.flow.beacon
	var hp: float = run.hp
	var fight := Fight.new()
	fight.beacon = beacon
	station.game = {"flow": fight, "player": game.player, "progress": game.progress, "build": game.build,
		"world": game.world, "ctx": game.ctx, "events": game.events}
	run.hp = run.max_hp * 0.5
	station.repaired = false
	game.player.reset_to(beacon.global_position + Vector3.UP * 2.0)
	station.step()
	_check(station.can_repair(), "a hurt ball at the vent may repair before the fight")
	fight.on = true
	station.step()
	_check(not station.can_repair() and station.preview == "" and station.station == "", "no buying panel in a Warden fight")
	_check(not station.take("repair"), "and no purchase by its key")
	fight.sealed = false
	station.step()
	_check(station.can_repair(), "the vent sells again once the Warden is broken")
	for step in [[1.0, true, "it closes a little farther out than it opens"], [4.0, false, "and closes when the ball rolls away"],
			[1.0, false, "and does not open again out there"]]:
		game.player.reset_to(beacon.global_position + Vector3.RIGHT * (beacon.radius + float(step[0])))
		station.step()
		_check(station.can_repair() == step[1], step[2])
	station.game = game
	run.hp = hp


# The forge stands just past the start: a ball that rushes by leaves the greeting up until it can be
# read, a ball that slows down gets the forge's panel at once.
func _greeting() -> void:
	var ws = game.workshop()
	for speed in [21.0, 0.0]:
		# Unarmed, the workshop lays out no upgrade choice: that would pause the game before the greeting.
		ws.armed = false
		ws.close_all()
		game.flow.show_title()
		await process_frame
		game.flow.press_start()
		game.flow.choose_class(0)
		await process_frame
		game.world.activities.finish_build()
		# The cold open's words come before the greeting, and this test is not about them.
		game.presentation.flourish.stop_all()
		var bubble = ws.bubble
		var panel = ws.station_prompt
		var waited := 0.0
		while not bubble.greeting() and waited < 15.0:
			game.player.reset_to(game.world.activities.sites[0].global_position + Vector3(0.0, 40.0, 0.0))
			game.player.state.grounded = true
			await process_frame
			waited += root.get_process_delta_time()
		_check(not game.hud.first_steps.drive_leads(), "the greeting waits for the first driving lesson")
		var up: bool = bubble.greeting()
		ws.armed = true
		var hold: float = MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * String(bubble.text).split(" ", false).size()
		var offered := false
		var read_for := 0.0
		while bubble.greeting() and not panel.visible:
			_at_forge(speed)
			await process_frame
			offered = offered or game.build.economy.preview == "Salvage"
			read_for += root.get_process_delta_time()
		# The panel comes up on the frame after the card is free.
		await process_frame
		if speed > 0.0:
			_check(up and offered and read_for > hold - 0.5, "a forge rushed past leaves the greeting up: up %s, forge in reach %s, read %.2f of %.2f s, paused %s" % [up, offered, read_for, hold, paused])
		else:
			_check(up and offered and panel.visible and not bubble.greeting() and read_for < 0.5, "a forge slowed down at takes the screen at once: up %s, forge in reach %s, panel %s after %.2f s" % [up, offered, panel.visible, read_for])


func _at_forge(speed: float) -> void:
	game.player.reset_to(game.world.activities.sites[0].global_position, Vector3.RIGHT * speed)
	game.player.state.grounded = true


func _pad(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _controls(station) -> void:
	var ws = game.workshop()
	ws.armed = true
	var companion: Dictionary = game.run.companion
	game.run.companion = Companion.new().to_dict()
	var strip = ws.station_prompt
	var reward := RewardView.new()
	Glyphs.device = "pad"
	for screen in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080)]:
		strip.sync(station, ws.ACTIONS, screen)
		var box: Rect2 = strip.get_rect()
		var top := ScreenRegions.rect("top", screen)
		var bottom := ScreenRegions.rect("bottom", screen)
		_check(box.end.x == screen.x - 22 and not box.intersects(Rect2(reward.card_rest(screen), reward.CARD)), "reward clearance")
		_check(not box.intersects(top) and box.position.y >= top.end.y + 12, "top clearance")
		_check(not box.intersects(bottom) and box.end.y <= bottom.position.y - 12, "bottom clearance")
		var hint: String = strip.text.split("\n")[1].trim_prefix("L3 + Up ").strip_edges()
		_check(UiFonts.bold().get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x <= box.size.x - 112, "pad hint fits")
	reward.free()
	var mode: int = game.process_mode
	game.process_mode = Node.PROCESS_MODE_DISABLED
	var original = game.player.source
	var keyboard := RecordingKeyboard.new()
	game.player.source = keyboard
	var intent := Intent.new()
	var wallet: int = game.run.cogs
	game.run.cogs = 0
	var recipe: String = game.build.field_rig.recipe_name()
	_pad(ws.Bindings.CONSUMABLE_PAD, true)
	var controls := {
		JOY_BUTTON_DPAD_UP: "cl_bay_2", JOY_BUTTON_DPAD_DOWN: "cl_active",
		JOY_BUTTON_DPAD_RIGHT: "cl_bay_3", JOY_BUTTON_LEFT_SHOULDER: "cl_ultimate",
		JOY_BUTTON_DPAD_LEFT: "cl_bay_1",
	}
	for action in ws.ACTIONS:
		var pad: int = ws.ACTIONS[action][1]
		_check(pad == JOY_BUTTON_INVALID or pad in controls, "guarded binding " + action)
	for button in controls:
		keyboard.buttons.clear()
		_pad(button, true)
		_check(Input.is_action_just_pressed(controls[button]), "gameplay input registered %d" % button)
		keyboard.poll(intent)
		_check(keyboard.buttons == [button], "consume %d" % button)
		_check(not intent.mount_pressed and not intent.active_pressed and not intent.ultimate_pressed and intent.slot_pick == -1 and not Input.is_action_pressed("cl_retry"), "isolated %d" % button)
		_pad(button, false)
		await process_frame
	_pad(ws.Bindings.CONSUMABLE_PAD, false)
	_check(game.build.field_rig.recipe_name() != recipe, "L3 + LB cycles rig")
	_check(station.pick == station.offers()[1].part_id, "L3 + Up cycles pick")
	game.run.companion = companion
	game.player.source = original
	game.process_mode = mode
	game.run.cogs = wallet
	Glyphs.device = "kbm"
	_fuel_and_cell(station)


func _fuel_and_cell(station) -> void:
	var offers: Array = station.offers()
	var cell: Dictionary = station.cell()
	_check(not cell.is_empty(), "charge cell offered")
	station.select_offer(offers.size() - 1)
	_check(station.take("next") and station.pick == "", "cycle to cell")
	_check(station.take("next") and station.pick == offers[0].part_id, "wrap to first part")
	var target: String = station.pick
	game.run.add_part(target, "test")
	_check(not station.select_fuel(target), "exclude self")
	station.select_offer(1)
	_check(station.select_fuel(target), "other offer can use part")
	station.select_offer(0)
	_check(station.fuel() != target, "replace fuel matching new offer")
	game.run.remove_part(target)
	station.select_offer(1)
	var spare: String = station.fuel()
	_check(station.select_fuel(spare), "choose loose part")
	var count: int = game.run.parts.count(spare)
	for i in count:
		game.run.remove_part(spare)
	_check(station.fuel() != "" and station.fuel() != spare, "replace spent fuel")
	for i in count:
		game.run.add_part(spare, "test")


func _meta() -> void:
	var profile = game.ctx.profile
	profile.earn("ach_meta_spare_reroll", 1.0)
	game.progress.reconcile_settled()
	game.progress.reconcile_settled()
	_check(game.build.economy.reroll_price() == 0, "earned free reroll")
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

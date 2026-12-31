extends SceneTree
# guards: src/movement/intent.gd clear
# guards: src/presentation/codex_banner.gd _process quiet
# guards: src/ui/workshop.gd setup _sync_pick
# guards: src/ui/hud.gd quiet

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const ChoiceWait := preload("res://src/core/choice_wait.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const T := preload("res://tests/support/t.gd")

# What a turn of the craft leaves standing or loaded is gone after every way out of a stage: the real
# death, the real retry and the real way into the next stage.
# - Sable's poles, the wire between them and the drum; Tally's beacons and tag; Patch's scrap bales; the
#   Cannon's load.
# - A retry with a turn on offer brings the card back.
# - Continue with a turn on offer and not chosen offers it again, also the last one at its door.
# - The press that picks a card picks no tool, and neither jumps nor boosts, also when it is over in no time.
# PLANT --plant-deaf -> [the wire, gone after death], [beacons, gone after retry], [the drum, gone after next stage]: the kits do not hear of death, retry and the next stage
# PLANT --plant-no-offer -> [which offers it again]: the card is never offered again
# PLANT --plant-press-twice -> [the press that chose it picks no tool]: the press that chose the card counts again

const DIR := "user://craft_turn_lifecycle_test/"
const PATH := DIR + "run.json"
const SABLE := "pylon_engineer"
const START := Vector3(0.0, 401.5, 0.0)
const WAYS := ["death", "retry", "next stage"]
const LAST_WORLD := 4
# The park's name is up for some seconds, and no choice opens over it.
const COMES_S := 15.0


# The same stages, all in the world of the last door.
class LastWorld:
	extends "res://src/core/stage_defs.gd"

	static func world_of(_stage: int) -> int:
		return LAST_WORLD


var _t := T.new("craft_turn_lifecycle_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_clean()
	_run.call_deferred()


func _clean() -> void:
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + file)


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.run_store_path = PATH
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	if T.plant_active("--plant-deaf"):
		_deafen()
	var left := [
		["poles", SABLE, ["turn_s_standing"], _stand_poles, func(): return _combat.poles.nodes.size()],
		["the wire", SABLE, ["turn_s_pass", "turn_s_fence"], _launch_twice, func(): return _combat.sable.fence().size()],
		["the drum", SABLE, ["turn_s_standing", "turn_s_drum"], _roll_far, func(): return _combat.sable.charge()],
		["beacons", "tally", ["turn_l_circuit"], _set_beacons, func(): return _combat.tally.track().size()],
		["the tag", "tally", ["turn_l_tag"], _tag_one, func(): return _combat.tally.plate.size()],
		["a scrap bale", "line_splicer", ["turn_p_crash"], _throw_bale, func(): return _combat.patch.bales().size()],
		["the big shot", "remembered_cannon", ["turn_c_load"], _roll_far, func(): return _combat.lane_load()],
		["own rails", "runner_gunner", ["turn_r_trigger", "turn_r_rail"], _sprint_far, func(): return _combat.rivet_turns.rails().size()],
		["the burning road", "runner_gunner", ["turn_r_trigger", "turn_r_road"], _sprint_far, func(): return _combat.rivet_turns.road().size()],
		["the runaway cart", "runner_gunner", ["turn_r_trigger", "turn_r_rail", "turn_r_gears", "turn_r_cart"], _end_a_ride,
			func(): return 1.0 if _combat.rivet_turns.cart_at().is_finite() else 0.0],
		["a loaded shot", "remembered_cannon", ["turn_c_kick", "turn_c_breech"], _kick, func(): return 1.0 if _combat.cannon_turns.loaded() else 0.0],
	]
	for row in left:
		for way in WAYS:
			await _leave(row, way)
	await _continue()
	await _continue_at_the_door()
	await _find_steps_back()
	await _quick_taps()
	_game.free()
	_clean()
	DirAccess.remove_absolute(DIR)
	quit(_t.verdict())


func _deafen() -> void:
	var kits := [_combat, _combat.poles, _combat.sable, _combat.tally, _combat.patch]
	for fact in [_game.events.player_died, _game.events.stage_entered, _game.events.stage_content_cleared]:
		for link in fact.get_connections():
			if link["callable"].get_object() in kits:
				fact.disconnect(link["callable"])


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _until(done: Callable, seconds := 4.0) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return
		await physics_frame


func _new_run(pilot: String, turns: Array, stage: int) -> void:
	_source.hold = {}
	_game.flow.show_title()
	_game.flow.press_start()
	_t.check("%s starts a run" % pilot, _game.flow.launch_from_title(ClassDef.by_id(pilot)) or _choose(pilot))
	_player.tree.restore_turns(turns)
	_game.run.craft_turns.assign(turns)
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _wait(0.1)


func _choose(pilot: String) -> bool:
	for i in _game.flow.classes.size():
		if _game.flow.classes[i].id == pilot:
			_game.flow.choose_class(i)
			return true
	return false


func _roll(speed: float) -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(Vector3.FORWARD * speed)
	_player.state.velocity = Vector3.FORWARD * speed


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _leave(row: Array, way: String) -> void:
	await _new_run(row[1], row[2], 1)
	await _roll(0.0)
	await row[3].call()
	var held = row[4].call()
	var there := float(held) > 0.0
	match way:
		"death":
			_game.run.damage(1.0e7, "test")
		"retry":
			_game.flow.retry_stage()
		"next stage":
			_game.flow.enter_stage(2, Vector3.ZERO, false)
	var after = row[4].call()
	_t.check("%s, gone after %s" % [row[0], way], there and is_zero_approx(float(after)), "%s, then %s" % [held, after])
	if row[0] == "the tag":
		var hero_fx = _game.presentation.vfx.hero_fx if "vfx" in _game.presentation else null
		_t.check("its sign too, after %s" % way, hero_fx == null or not hero_fx.tag_sign_shown())
	await _until(func(): return _game.flow.in_stage() or way == "death", 1.0)


func _stand_poles() -> void:
	for i in 3:
		_combat.poles.stand(START + Vector3(10.0 * i, -1.0, -20.0), Vector3.UP)


func _launch_twice() -> void:
	for i in 2:
		_combat.sable.launched_from(START + Vector3(20.0 * i, 3.0, -20.0))


func _roll_far() -> void:
	await _roll(35.0)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	await _wait(1.0)
	_source.hold = {}


func _sprint_far() -> void:
	await _roll(35.0)
	_source.hold = {"move": Vector2(0.0, 1.0), "movement_held": true}
	_source.press = {"movement_pressed": true}
	await _wait(1.2)
	_source.hold = {}
	await _wait(0.05)


func _end_a_ride() -> void:
	_combat.get_node("RivetKit").ride_over.emit(_player.ball_position(), Vector3.FORWARD, 20.0, 1.0)
	await _wait(0.1)


func _kick() -> void:
	_source.hold = {"movement_held": true}
	_source.press = {"movement_pressed": true}
	await _wait(0.05)
	_source.hold = {}


func _set_beacons() -> void:
	for i in 2:
		_combat.tally.run_gather(START + Vector3(15.0 * i, -1.0, -20.0), true)


func _tag_one() -> void:
	var at := START + Vector3(10.0, -0.5, -20.0)
	_machine(at)
	await _wait(0.05)
	_combat.tally.run_gather(at, true)
	await _wait(0.05)


func _throw_bale() -> void:
	var first := _machine(START + Vector3(12.0, -0.5, -20.0))
	var next := _machine(START + Vector3(-12.0, -0.5, -60.0))
	await _wait(0.05)
	_player.grapple_to(first.global_position, Vector3.ZERO, first)
	await _wait(0.05)
	first.hp = 1.0
	_combat.apply_kit_hit(first, "arc", 50.0, Vector3.UP, {"knock": 0.0, "source": "line", "impact": "arc"})
	await _wait(0.05)
	_player.release_grapple()
	_player.grapple_to(next.global_position, Vector3.ZERO, next)
	await _wait(0.05)


func _stand_still() -> void:
	_player.reset_to(START)
	await _until(func(): return _player.state.grounded and _game.flow.slow())


# As after a while of steering in the park (choices_before_ride_test.gd plays that wait out).
func _long_there() -> void:
	await _stand_still()
	_game.flow.choice_wait.step(ChoiceWait.STEERED_S, true, 1.0, true)


# The first turn is offered when the ball is down in the world behind the first boss. Quitting there
# and going on again must not lose it.
func _continue() -> void:
	var tree = _player.tree
	var shop = _game.get_node("Workshop")
	await _new_run(SABLE, [], StageDefs.first_of(2))
	await _stand_still()
	await _until(func(): return tree.turn_pending())
	_t.check("the first turn is on offer", tree.turn_pending() and tree.turns.is_empty())
	_t.eq("the chain counts further in world 2, before anything is picked", _player.chain.cap, CraftTurns.chain_cap(2))
	shop.armed = true
	_game.flow.retry_stage()
	await _long_there()
	await _until(func(): return shop.pick.is_open(), COMES_S)
	_t.check("after a retry the card is there", shop.pick.is_open() and shop.pick.depth == -1)
	shop.pick.later.emit()
	_game.flow.retry_stage()
	await _long_there()
	await _until(func(): return shop.pick.is_open(), COMES_S)
	_t.check("also when it was put off before", shop.pick.is_open() and shop.pick.depth == -1)
	shop.close_all()
	shop.armed = false
	# A test game has no keyboard of its own.
	_game.keyboard = Intent.Keyboard.new()
	_game.flow.show_title()
	_t.check("the run goes on from the title", _game.flow.resume_run())
	shop.armed = true
	await _long_there()
	if not T.plant_active("--plant-no-offer"):
		await _until(func(): return shop.pick.is_open(), COMES_S)
	_t.check("and the card is there again", shop.pick.is_open() and shop.pick.depth == -1)
	_player.source = _game.keyboard
	await _press(KEY_2)
	_t.eq("one press, one turn, the right one", Array(tree.turns), ["turn_s_pass"])
	_t.eq("the press that chose it picks no tool", _player.abilities.selected, AbilityState.WEAPON)
	await _press(KEY_2)
	_t.eq("the next press does", _player.abilities.selected, AbilityState.SPECIAL)
	_player.source = _source
	_game.keyboard = null
	shop.close_all()
	shop.armed = false


# A find that is on the screen when a choice opens makes room for it and is there again afterwards.
func _find_steps_back() -> void:
	var tree = _player.tree
	var shop = _game.get_node("Workshop")
	var busy = _game.ctx.screen_busy
	var banner = _game.presentation.banner
	await _new_run(SABLE, [], StageDefs.first_of(2))
	await _stand_still()
	await _until(func(): return tree.turn_pending())
	shop.armed = true
	# At the top rank, before and after: no voice line or park card may take the screen from it here.
	await _until(func(): return busy.claim("find:test", busy.Rank.VICTORY))
	banner.show_discovery("Coil", "part", "Winds up", "Found", "find:test")
	busy.claim("find:test", busy.Rank.VICTORY)
	_t.check("a find is up", banner.card_rect().has_area())
	shop.open_pick()
	await process_frame
	await process_frame
	_t.check("a choice opens and the find is out of its way", shop.pick.is_open() and not banner.card_rect().has_area(), str(banner.card_rect()))
	var before: Array = [banner.shown, banner.showing(), banner.queued()]
	banner.last_audio_cue = ""
	banner.show_discovery("Spring", "part", "Bounces", "Found", "find:later")
	banner.show_next()
	var press := InputEventKey.new()
	press.physical_keycode = KEY_F9
	press.pressed = true
	root.push_input(press)
	await process_frame
	_t.check("what is found meanwhile makes no sound and no picture", banner.last_audio_cue == "" and not banner.card_rect().has_area(),
		"cue '%s', %s" % [banner.last_audio_cue, banner.card_rect()])
	_t.eq("it waits its turn, and a press takes nothing away", [banner.shown, banner.showing(), banner.queued()], [before[0], true, before[2] + 1])
	shop.pick.later.emit()
	await process_frame
	await process_frame
	_t.check("put off, the choice gives the find back", not shop.pick.is_open() and banner.card_rect().has_area(),
		"open %s, showing %s, holder %s" % [shop.pick.is_open(), banner.showing(), busy.showing()])
	banner.dismiss()
	shop.open_pick()
	await process_frame
	await _until(func(): return busy.claim("find:second", busy.Rank.VICTORY), 1.0)
	banner.last_audio_cue = ""
	banner.show_discovery("Hinge", "part", "Swings", "Found", "find:second")
	_t.check("with nothing up before, a find still waits for the choice", shop.pick.is_open() and not banner.showing() and banner.last_audio_cue == "" and banner.queued() == 1,
		"open %s, showing %s, cue '%s'" % [shop.pick.is_open(), banner.showing(), banner.last_audio_cue])
	shop.pick.later.emit()
	busy.claim("find:second", busy.Rank.VICTORY)
	await process_frame
	await process_frame
	_t.check("and comes up with its sound afterwards", banner.showing() and banner.last_audio_cue != "")
	banner.dismiss()
	shop.close_all()
	shop.armed = false


# A tap can be over before the ball reads its keys: pressed and let go between two physics ticks, with the card
# closing in between. It counts nowhere, and the next tap does.
func _quick_taps() -> void:
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for action: String in ["cl_bay_1", "cl_bay_2", "cl_bay_3", "cl_jump", "cl_boost"]:
			for pad in [false, true]:
				var events: Array = InputMap.action_get_events(action).filter(func(event): return event is InputEventJoypadButton if pad else event is InputEventKey)
				if not _t.check("%s has a %s" % [action, "button" if pad else "key"], not events.is_empty()):
					continue
				var keys := Intent.Keyboard.new()
				keys.enabled = false
				for closing in [true, false]:
					await physics_frame
					await process_frame
					_send(events[0], true)
					if closing:
						keys.enabled = true
					if closing and T.plant_active("--plant-press-twice"):
						keys = Intent.Keyboard.new()
					_send(events[0], false)
					var got := false
					for i in 3:
						await physics_frame
						var out := Intent.new()
						keys.poll(out)
						got = got or out.jump_pressed or out.shift_pressed or out.slot_pick >= 0
					_t.eq("%s by %s at %d Hz: a tap that %s" % [action, "pad" if pad else "key", hz,
						"closed the card does nothing more" if closing else "comes after it counts"], got, not closing)
	Engine.physics_ticks_per_second = usual
	_t.check("the pad's B closes a card and boosts", InputMap.action_get_events("cl_boost").any(func(event):
		return event is InputEventJoypadButton and InputMap.event_is_action(event, "ui_cancel")))


func _send(like: InputEvent, down: bool) -> void:
	var event: InputEvent = like.duplicate()
	event.set("pressed", down)
	if event is InputEventJoypadButton:
		event.pressure = 1.0 if down else 0.0
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		if down and T.plant_active("--plant-press-twice"):
			_player.source = Intent.Keyboard.new()
		await _wait(0.1)


func _continue_at_the_door() -> void:
	var tree = _player.tree
	var shop = _game.get_node("Workshop")
	var three := ["turn_s_standing", "turn_s_fence", "turn_s_home"]
	var stages = _game.ctx.stages
	await _new_run(SABLE, three, StageDefs.first_of(2))
	await _stand_still()
	_game.ctx.stages = LastWorld
	_t.check("the door offers the last turn", _game.world.offer_last_turn() and tree.turn_pending())
	_game.ctx.stages = stages
	_game.flow.show_title()
	_t.check("the run goes on from the title, at the last door", _game.flow.resume_run())
	_t.eq("with the three turns it had", Array(tree.turns), three)
	_t.eq("and the chain of its world", _player.chain.cap, CraftTurns.chain_cap(2))
	_t.check("the last one waits for its door", not tree.turn_pending())
	shop.armed = true
	await _long_there()
	_game.ctx.stages = LastWorld
	var again: bool = not T.plant_active("--plant-no-offer") and _game.world.offer_last_turn()
	await _until(func(): return shop.pick.is_open(), COMES_S)
	_t.check("which offers it again", again and shop.pick.is_open() and shop.pick.depth == -4)
	shop.choose(1)
	_t.eq("and it is taken", Array(tree.turns), three + ["turn_s_storm"])
	shop.close_all()
	shop.armed = false
	_game.ctx.stages = stages

extends SceneTree
# guards: src/ui/first_steps.gd _teach_turn
# smoke: timeout=420s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Bindings := preload("res://src/core/bindings.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const TurnMoves := preload("res://src/combat/turn_moves.gd")
const Interact := preload("res://src/world/interact.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const T := preload("res://tests/support/t.gd")

# The key of a craft turn, beside the ball (turn_moves.gd, first_steps.gd, key_glyphs.gd):
#   - it is the player's own, a pad's when a pad was used last; of two the first, and the second once that is pressed;
#   - it stands there only while the move would do something, six seconds at most, and never again once it was done;
#   - a Warden, another card, another key and a thing to open in front of the ball come first;
#   - one press of the use key opens the thing or makes the move, on the rope too, never both;
#   - opening any kind of thing in mid-swing leaves the ball its speed and its way, and the game runs on;
#   - a turn that needs no key costs no search in front of the ball.
#
#   --plant-hint-deaf    nothing in front of the ball ever has the use key first
#   --plant-hint-forgets the move is never counted as done
#   --plant-hint-stalls  opening a thing holds the ball for a moment
#   --plant-hint-crowds  the hint does not wait behind other keys (key_glyphs.gd is changed before it loads)

# It looks for the park's ground, which lies far under the deck of this test.
class OnTheDeck:
	extends "res://src/world/cracked_cache.gd"

	func ground_y(_at: Vector3) -> float:
		return 0.0


const SABLE := "pylon_engineer"
const START := Vector3(0.0, 401.5, 0.0)
const AHEAD := Vector3(3.0, -0.5, -9.0)

var _t := T.new("turn_hint_test")
var _game
var _player
var _combat
var _lessons
var _profile
var _source := Intent.Scripted.new()
var _in_front := false
var _opened := 0
var _saves := 0
var _crowded := 0
var _searched := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if T.plant_active("--plant-hint-crowds"):
		var looks := "not alone or "
		var script: GDScript = KeyGlyphs
		_t.check("the plant finds its place", script.source_code.contains(looks))
		script.source_code = script.source_code.replace(looks, "")
		script.reload()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_lessons = _game.hud.first_steps
	_profile = _game.hud.profile
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	Glyphs.device = "kbm"
	_cards()
	await _shown_and_done()
	await _others_first()
	await _one_press()
	await _in_mid_swing()
	await _two_keys()
	await _other_pilots()
	_t.eq("never two lessons side by side, not for one tick", _crowded, 0)
	Glyphs.device = "kbm"
	_game.free()
	quit(_t.verdict())


func _cards() -> void:
	for id in TurnMoves.HELPED:
		var press: Array = CraftTurns.press(id)
		_t.check("%s names keys there are pictures for" % id, not press.is_empty() and Glyphs.of_press(press).size() == press.size(), str(press))
	for class_id in CraftTurns.ROWS:
		for row in CraftTurns.ROWS[class_id]:
			for side in row["pair"]:
				_t.check("%s asks only for keys there are" % side["id"], side.get("press", []).all(func(name):
					return Bindings.VERBS.has(name) or InputMap.has_action(name)), str(side.get("press", [])))
	_t.eq("two keys, in order", Glyphs.of_press(CraftTurns.press("turn_l_tag")), ["key_2", "key_lmb"])
	_t.eq("no key on a plain upgrade", Glyphs.of_press(CraftTurns.press("s_cannonball")), [])
	Glyphs.device = "pad"
	_t.eq("on a pad its own", Glyphs.of_press(CraftTurns.press("turn_l_tag")), ["pad_du", "pad_rt"])
	Glyphs.device = "kbm"
	var usual := InputMap.action_get_events("cl_interact")
	InputMap.action_erase_events("cl_interact")
	var other := InputEventKey.new()
	other.physical_keycode = KEY_H
	InputMap.action_add_event("cl_interact", other)
	_t.eq("a key the player moved", Glyphs.of_press(CraftTurns.press("turn_s_pass")), ["key_h"])
	InputMap.action_erase_events("cl_interact")
	for event in usual:
		InputMap.action_add_event("cl_interact", event)


# Lets time go by with the screen free of cards, and says whether the keys stood there at any tick of it.
func _pass_time(seconds: float) -> bool:
	var seen := false
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_hush()
		await physics_frame
		seen = seen or not _keys().is_empty()
		_look()
	return seen


func _until_keys(want: bool, seconds := 3.0) -> bool:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_hush()
		await physics_frame
		_look()
		if _keys().is_empty() != want:
			return true
	return false


# One tick with the turn's key beside the first steps' own is one too many.
func _look() -> void:
	_crowded += int(not _keys().is_empty() and not _lessons.shown.is_empty())


func _keys() -> Array:
	var keys = _game.hud.key_glyphs
	return keys.shown_glyphs() if keys.shown_prompts().any(func(id): return id.begins_with("turn_")) else []


# Whoever has a craft turn has long learned the keys everybody begins with. In a save of its own each time: a lesson
# once saved as learned stays learned.
func _learned(but := "") -> void:
	_saves += 1
	_profile.path = "user://turn_hint_test_%d.json" % _saves
	DirAccess.remove_absolute(_profile.path)
	_profile.glyph_uses = {"roll": 99, "slam": 99, "plate": 99}
	for verb: String in KeyGlyphs.RETIRE_AFTER:
		_profile.glyph_uses[verb] = 0 if verb == but else 99


# Whoever has the screen loses it for good. A greeting that only lost the screen would wait and come back.
func _hush() -> void:
	var bubble = _game.get_node("Workshop").bubble
	if bubble.greeting():
		bubble.hush()
	var busy = _game.ctx.screen_busy
	busy.claim("test", busy.Rank.VICTORY)
	busy.done("test")
	busy.drop_all()


func _new_run(pilot: String, turns: Array) -> void:
	_source.hold = {}
	_in_front = false
	_game.flow.show_title()
	_game.flow.press_start()
	_t.check("%s starts a run" % pilot, _game.flow.launch_from_title(ClassDef.by_id(pilot)) or _choose(pilot))
	_player.tree.restore_turns(turns)
	_game.run.craft_turns.assign(turns)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	_combat.poles.thrown = 0
	_learned()
	_game.hud.key_glyphs.new_run()
	_player.interact_claim = func(_face: bool) -> bool:
		_searched += 1
		return _in_front and not T.plant_active("--plant-hint-deaf")
	_stand()
	for i in 20 * Engine.physics_ticks_per_second:
		if not _game.hud.launch_card.showing() and _player.state.grounded:
			break
		await physics_frame
	var quiet := 0
	for i in 10 * Engine.physics_ticks_per_second:
		quiet = quiet + 1 if _game.ctx.screen_busy.showing() == "" else 0
		if quiet > Engine.physics_ticks_per_second / 2:
			break
		_hush()
		await physics_frame


func _choose(pilot: String) -> bool:
	for i in _game.flow.classes.size():
		if _game.flow.classes[i].id == pilot:
			_game.flow.choose_class(i)
			return true
	return false


func _stand() -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _shown_and_done() -> void:
	await _new_run(SABLE, ["turn_s_standing"])
	_t.check("no machine near: no keys", not await _pass_time(1.0))
	var machine := _machine(START - AHEAD)
	_t.check("a machine behind the ball: no keys either", not await _pass_time(1.0))
	machine.global_position = START + AHEAD
	_t.check("a machine comes near: the key", await _until_keys(true))
	_t.eq("it is the use key", _keys(), ["key_e"])
	await process_frame
	await process_frame
	var ball: Rect2 = _game.hud.ball_rect()
	_t.check("it stands clear of the ball", _game.hud.key_glyphs.word_rects().all(func(rect): return not rect.intersects(ball)),
		"%s over %s" % [_game.hud.key_glyphs.word_rects(), ball])
	_t.check("it goes after six seconds", await _until_keys(false, 6.5))
	_in_front = true
	await _pass_time(0.3)
	_in_front = false
	_t.check("and stays away as long as nothing changes, whatever came in between", not await _pass_time(6.0), str(_keys()))
	machine.global_position = START + Vector3(0.0, 0.0, -200.0)
	await _pass_time(1.0)
	machine.global_position = START + AHEAD
	_t.check("the next good moment brings it back", await _until_keys(true))
	_source.press = {"mount_pressed": true}
	if T.plant_active("--plant-hint-forgets"):
		_combat.poles.thrown = -99
	_t.check("the key throws a pole and the hint goes", await _until_keys(false, 1.0) and _combat.poles.nodes.size() == 1)
	_t.eq("it is kept with the other lessons", _profile.uses("turn_s_standing"), 1)
	_t.check("and never comes again", not await _pass_time(2.0))


func _others_first() -> void:
	await _new_run(SABLE, ["turn_s_standing"])
	var machine := _machine(START + AHEAD)
	_t.check("the key is there", await _until_keys(true))
	_in_front = true
	_t.check("a thing to open comes first", await _until_keys(false, 0.2))
	_in_front = false
	_t.check("and gives it back", await _until_keys(true))
	var busy = _game.ctx.screen_busy
	busy.claim("other", busy.Rank.VICTORY)
	for i in 6:
		await physics_frame
	_t.check("another card comes first", _keys().is_empty() and busy.holds("other"))
	busy.done("other")
	_t.check("and gives it back too", await _until_keys(true))
	# Right where the hook aims.
	machine.global_position = START + Vector3(0.0, -0.5, -9.0)
	_learned("harpoon")
	_t.check("one key at a time: the hook's comes first while it is still to learn", await _until_keys(false, 1.0)
		and _game.hud.key_glyphs.shown_verbs() == ["harpoon"], "%s, aim %s" % [_game.hud.key_glyphs.shown_verbs(), _player.kit.aim])
	_learned()
	_t.check("and the move's own follows", await _until_keys(true))
	_profile.glyph_uses["roll"] = 0
	_lessons.new_run()
	_player.set_velocity_now(Vector3.ZERO)
	_lessons.step(_lessons.DRIVE_WAIT)
	await _pass_time(0.1)
	# _hush() takes the screen each step, and the lessons look again every third: one of three steps shows them.
	var steering := false
	for i in 3:
		_hush()
		await physics_frame
		steering = steering or "roll" in _lessons.shown_ids()
	_t.check("the steering keys come first while they are still to learn", _keys().is_empty() and steering, str(_lessons.shown_ids()))
	_profile.glyph_uses["roll"] = 99
	_t.check("and give it back", await _until_keys(true))
	var flow = _game.flow
	if not is_instance_valid(flow.warden):
		flow.warden = _machine(START + Vector3(0.0, -0.5, -40.0))
	flow.sealed = true
	_game.events.enemy_struck.emit(flow.warden, "arc", 1.0)
	_t.check("a Warden comes first", flow.engaged() and await _until_keys(false, 0.2))


# On the ground and on the rope, with a thing in front of the ball and without.
func _one_press() -> void:
	for turn in ["turn_s_standing", "turn_s_pass"]:
		await _new_run(SABLE, [turn])
		for roped in [false, true]:
			for front in [true, false]:
				_stand()
				_combat.poles.fold()
				await _pass_time(0.8)
				_in_front = front
				if roped:
					_player.grapple_to(START + Vector3(0.0, 12.0, -14.0), Vector3.BACK, null)
					await physics_frame
				var before: int = _combat.poles.nodes.size()
				_source.press = {"mount_pressed": true}
				var opened := false
				for i in 4:
					await physics_frame
					opened = opened or _player.intent.interact_pressed
				var moved: bool = _combat.poles.nodes.size() > before or _player.kit.mounted
				_t.eq("%s, %s, %s: opens" % [turn, "on the rope" if roped else "on the ground", "a thing in front" if front else "nothing in front"], opened, front)
				if front:
					_t.check("and makes no move with it", not moved)
				elif turn == "turn_s_standing":
					_t.check("and throws the pole", moved)
				_player.release_grapple()
				_in_front = false


# The same swing twice past the same thing, once without the key and once opening it.
func _in_mid_swing() -> void:
	var opened := []
	_game.events.interact_armed.connect(func(_family: String, id: String, _at: Vector3): opened.append(id))
	for turn in ["turn_s_standing", "turn_s_pass"]:
		await _new_run(SABLE, [turn])
		_player.interact_claim = _game.world.interact.claims
		for kind: String in Interact.DEVICES.keys() + [StakeDevices.CHALLENGE_DEVICE]:
			var ways := []
			for opens in [false, true]:
				opened.clear()
				ways.append(await _swing_past(kind, opens))
				_t.eq("%s, %s: %s" % [turn, kind, "the key opens it from the rope" if opens else "it stays shut without the key"], opened.size(), int(opens))
			var slower := 0.0
			var aside := 0.0
			for i in ways[0]["at"].size():
				slower = maxf(slower, ways[0]["speed"][i] - ways[1]["speed"][i])
				aside = maxf(aside, ways[0]["at"][i].distance_to(ways[1]["at"][i]))
			print("turn_hint_test: %s, %s: at most %.3f m/s slower and %.3f m aside, slowest %.1f m/s" % [turn, kind, slower, aside, ways[1]["speed"].min()])
			_t.check("and the ball swings on as if nothing was opened", slower < 0.3 and aside < 0.3, "%.2f m/s slower, %.2f m aside" % [slower, aside])
			_t.check("on the same rope, in a game that runs on", ways[1]["on"])
	_game.ctx.calm = true


func _swing_past(kind: String, opens: bool) -> Dictionary:
	var hz := Engine.physics_ticks_per_second
	var run = _game.run
	_game.ctx.calm = kind != "ambush_altar"
	run.hp = run.max_hp * (0.4 if kind == "healing_ward" else 1.0)
	run.bonus_cores = 9
	run.cogs = 900
	var device: Node3D = OnTheDeck.new() if kind == "cracked_cache" else \
		Interact.DEVICES["trade_chest" if kind == StakeDevices.CHALLENGE_DEVICE else kind].new()
	_game.world.interact.add_child(device)
	device.global_position = START + Vector3(4.0, -1.0, -6.0)
	var spec := {"id": "swing_%d_%s_%s" % [_saves, kind, opens], "device": kind, "tier": 1}
	if kind == "cracked_cache":
		# The one that lies open on a shelf: the other stands in a room no rope reaches into.
		spec["hook"] = device.global_position + Vector3.UP * 12.0
	device.setup(_game.ctx, _game.world.interact, spec)
	if kind == "cracked_cache":
		device.state = device.OPEN
	_game.world.interact.register(device)
	_stand()
	for i in hz / 4:
		_hush()
		await physics_frame
	_player.reset_to(START + Vector3(0.0, 3.0, 0.0), Vector3(0.0, 0.0, -16.0))
	await physics_frame
	_player.grapple_to(START + Vector3(0.0, 20.0, -10.0), Vector3.BACK, null)
	var out := {"at": [], "speed": [], "on": true}
	for i in roundi(hz * 0.9):
		if opens and i == roundi(hz * 0.22):
			_source.press = {"mount_pressed": true}
			_source.hold = {"mount_held": true}
		_hush()
		await physics_frame
		if opens and i == roundi(hz * 0.6) and T.plant_active("--plant-hint-stalls"):
			_player.set_frozen(true)
			_player.set_frozen(false)
		out["at"].append(_player.ball_position())
		out["speed"].append(_player.state.velocity.length())
		out["on"] = out["on"] and _player.kit.hooked and not _player.frozen() and not paused and is_equal_approx(Engine.time_scale, 1.0)
	_source.hold = {}
	_player.release_grapple()
	_game.world.interact.unregister(device)
	device.free()
	return out


func _two_keys() -> void:
	for turn in ["turn_l_tag", "turn_l_circuit"]:
		await _new_run("tally", [turn])
		_t.check("%s, no machine near: no keys" % turn, not await _pass_time(1.0))
		_machine(START + Vector3(0.0, -0.5, -12.0))
		_player.abilities.refill()
		_t.check("%s: a machine ahead brings the keys" % turn, await _until_keys(true))
		_t.eq("first the tool", _keys(), ["key_2"])
		Glyphs.device = "pad"
		await _pass_time(0.1)
		_t.eq("the pad's, once it was used", _keys(), ["pad_du"])
		Glyphs.device = "kbm"
		_source.press = {"slot_pick": 1}
		await _pass_time(0.1)
		_t.eq("with the tool in hand the trigger", _keys(), ["key_lmb"])
		_source.press = {"fire_pressed": true, "fire_held": true}
		_t.check("the trigger does it and the hint goes", await _until_keys(false, 2.0) and _profile.uses(turn) == 1, "used %d" % _profile.uses(turn))


func _other_pilots() -> void:
	await _new_run("tarn", ["turn_t_carry"])
	_machine(START + Vector3(0.0, -0.5, -7.0))
	_player.abilities.refill()
	_t.check("Tarn: a machine in reach brings the keys", await _until_keys(true))
	_t.eq("first the clamp", _keys(), ["key_2"])
	var claw = _combat.get_node("TarnClaw")
	_source.press = {"slot_pick": 1}
	await _pass_time(0.1)
	_source.hold = {"fire_held": true}
	_source.press = {"fire_pressed": true}
	for i in 2 * Engine.physics_ticks_per_second:
		if claw.carrying():
			break
		await physics_frame
	_source.hold = {}
	_t.check("Tarn holds it", claw.carrying())
	_t.check("the trigger is left", await _until_keys(true) and _keys() == ["key_lmb"], str(_keys()))
	_source.press = {"fire_pressed": true}
	await _pass_time(0.5)
	_t.eq("the throw is what counts", _profile.uses("turn_t_carry"), 1)

	var searches := []
	for turns in [[], ["turn_t_leap"]]:
		await _new_run("tarn", turns)
		_searched = 0
		await _pass_time(1.0)
		searches.append(_searched)
	_t.eq("a turn without a key of its own adds no search in front of the ball", searches[1], searches[0])

	await _new_run("demolitions_caster", ["turn_k_wait"])
	_player.abilities.refill()
	_machine(START + Vector3(0.0, -0.5, -14.0))
	_t.check("Kest: no charge out, no keys", not await _pass_time(1.0))
	_combat.sticky.drop(START + Vector3(1.0, -1.0, -14.0), 1.0, 5.0, 60.0, 0.0, 3.0, 0.0)
	_t.check("a charge beside a machine brings the keys", await _until_keys(true))
	_t.eq("first the line", _keys(), ["key_2"])

	for turn in ["turn_p_crash", "turn_p_pin"]:
		await _new_run("line_splicer", [turn])
		_t.check("Patch, %s: nothing marked, no key" % turn, not await _pass_time(0.5))
		var first := _machine(START + Vector3(0.0, 0.0, -16.0))
		_t.check("a machine is marked: the hook key", await _until_keys(true) and _keys() == ["key_rmb"], str(_keys()))
		_t.check("it stands at the machine", _game.hud.key_glyphs.prompt_point(turn).distance_to(first.global_position) < 4.0)

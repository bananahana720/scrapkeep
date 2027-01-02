# smoke: fixed-fps=90 (the hands are called by hand, so the first 36 steps of the game must be whole ones)
extends SceneTree

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")
const EXPECTED_CHECKS := 55
const DT := 1.0 / 90.0

class AnchorDriver extends BotDriver:
	func latch(guard: Node3D) -> void:
		_anchor_bite(guard, game.player.ball_position())
		_cast_hands()
		source.hold["harpoon_held"] = true

	func try_bank() -> bool:
		_line_hands()
		return _cast_phase != ""

	func play_cast() -> void:
		_line_hands()
		_cast_hands()


var _t := T.new("sable_bot_hands_test")
var _game
var _player
var _driver
var _casts: Array = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _never() -> bool:
	return false


func _fresh(line_id: String) -> void:
	_player.kit.drop_line("reset")
	_player.kit.rewind_left = 0.0
	_player.chain.reset()
	_player.abilities.swap(AbilityState.LINE, line_id)
	_player.abilities.refill()
	_player.abilities.snap_back("test")
	_player._fire_latched = false
	_player._winch_was_held = false
	_player.bank_last = {}
	_player._bank_pending = {}
	_player.set_velocity_now(Vector3.RIGHT * 20.0)
	_player.state.grounded = true
	_game.combat._line_load = {}
	_game.combat._bite_pending = false
	_driver = AnchorDriver.new(_game, "skipper", 0)
	_driver._off_line = BotDriver.DROP_MEMORY + DT
	_player.source = _driver.source
	_casts.clear()


# Use the same order as _ram_laps, _act and _drive, then the real player/router/combat.
func _hand(target: Node3D) -> void:
	_driver.source.press.clear()
	_driver.source.hold.clear()
	_driver._harpoon_hand(target, DT)
	_driver._line_hands()
	if _driver._harpoon_held:
		_driver.source.hold["harpoon_held"] = true
	if _driver._harpoon_commit:
		_driver.source.hold["winch_held"] = true
	_driver._cast_hands()
	_poll_slots()


func _poll_slots() -> void:
	_driver.source.poll(_player.intent)
	_player._route_slots(DT)


func _set_guard(guard: Node3D, open: bool) -> void:
	var model = guard.posture_model()
	model.staggered = open
	model.stagger_left = 3.0 if open else 0.0


func _consume() -> void:
	_player._read_grammar()
	_game.combat._step_line(_player.intent, DT)


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_player = _game.player
	for i in 36:
		await physics_frame
	_player.set_physics_process(false)
	_game.combat.set_physics_process(false)
	_game.combat.ultimate.set_physics_process(false)
	_game.events.slot_cast.connect(func(slot: String, _id: String, _at: Vector3):
		if slot == AbilityState.LINE:
			_casts.append(_player.kit.line_state))
	var target: Node3D = _game.combat.spawn_enemy("chaser", _player.ball_position() + Vector3(9.0, 1.0, 0.0))
	target.live = _never
	target.hp = 5000.0
	target.max_hp = 5000.0
	_fresh("bank_shot")
	_t.eq("Bank Shot equipped through AbilityState", _player.abilities.id_of(AbilityState.LINE), "bank_shot")
	_player.kit.aim = {"state": Augments.AIM_BODY, "body": target, "point": target.global_position, "normal": Vector3.LEFT}
	_hand(target)
	_t.check("planned body bite presses RMB", _player.intent.harpoon_pressed)
	_t.check("planned body bite does not cast slot 3", not _player.intent.line_pressed)
	_consume()
	_t.check("plain bite keeps its body line", _player.kit.hooked and _player.kit.on_body)
	_t.eq("no Bank Shot cast before haul", _casts, [])
	_player._winch_was_held = true
	_hand(target)
	_t.check("held Z must come up before the haul", not _driver._harpoon_commit)
	_t.check("standing-line hand cannot bank on the Z release tick", not _player.intent.line_pressed)
	_consume()
	_t.eq("Z release leaves the latch intact", _player.kit.line_state, Augments.LINE_LATCHED)
	_hand(target)
	_t.check("next tick presses Z", _driver._harpoon_commit)
	_t.check("Bank Shot waits until the smash is observed", not _player.intent.line_pressed)
	_consume()
	_t.eq("real Z grammar commits the smash", _player.kit.line_state, Augments.LINE_SMASH)
	_hand(target)
	_t.check("observed smash casts Bank Shot", _player.intent.line_pressed)
	_consume()
	_t.eq("every Bank Shot cast sees a committed smash", _casts, [Augments.LINE_SMASH])
	_t.check("Bank Shot leaves the committed haul standing", _player.kit.hooked and not _player._bank_pending.is_empty())
	_t.check("real landing consumes the committed line", _player._begin_landing(target))
	_player._finish_landing(target, 20.0)
	_t.check("landing pays the deferred Bank Shot exit", _player._bank_pending.is_empty() and not _player.bank_last.is_empty())
	var guard = _game.combat.spawn_enemy("warden", _player.ball_position() + Vector3(9.0, 1.0, 0.0))
	_t.check("real guard fixture is available", is_instance_valid(guard))
	if not is_instance_valid(guard):
		_t.eq("expected check count", _t.checks + 1, EXPECTED_CHECKS)
		quit(_t.verdict())
		return
	_fresh("bank_shot")
	guard.live = _never
	guard.harpoon_anchor = false
	_set_guard(guard, false)
	_player.grapple_to(guard.global_position, Vector3.LEFT, guard)
	_hand(guard)
	_consume()
	_t.eq("closed guard still receives the committed haul", _player.kit.line_state, Augments.LINE_SMASH)
	_hand(guard)
	_t.check("closed guard haul keeps Bank Shot in hand", not _player.intent.line_pressed and _driver._harpoon_held)
	_consume()
	_t.eq("closed guard did not spend Bank Shot", _casts, [])
	_set_guard(guard, true)
	_hand(guard)
	_t.check("open core permits Bank Shot on the committed haul", _player.intent.line_pressed)
	_consume()
	_t.eq("open core Bank Shot still observes LINE_SMASH", _casts, [Augments.LINE_SMASH])
	_fresh("bank_shot")
	_player.grapple_to(target.global_position, Vector3.LEFT, target)
	_hand(target)
	_player.kit.drop_line("snip")
	_hand(target)
	_t.eq("a cut clears the waiting cast", _driver._cast_phase, "")
	_t.check("a special can cast after the cut", _driver._cast(2))
	for id in ["line_reel", "claw_drag", "link_clips", "cable_charge"]:
		_fresh(id)
		_player.kit.aim = {"state": Augments.AIM_BODY, "body": target, "point": target.global_position, "normal": Vector3.LEFT}
		_hand(target)
		_t.check("%s still loads slot 3 on its planned bite" % id, _player.intent.line_pressed and _player.intent.harpoon_pressed)
	_closed_guard_hold(guard)
	_retarget_casts(target, guard)
	_anchor_bank(guard)
	_t.eq("expected check count", _t.checks + 1, EXPECTED_CHECKS)
	quit(_t.verdict())


func _anchor_bank(guard: Node3D) -> void:
	_fresh("bank_shot")
	guard.set_harpoon_anchor(true)
	guard.global_position = _player.ball_position() + Vector3.RIGHT * 9.0
	_set_guard(guard, false)
	_player.kit.aim = {"state": Augments.AIM_BODY, "body": guard, "point": guard.global_position, "normal": Vector3.LEFT}
	_driver.latch(guard)
	_poll_slots()
	_t.check("an anchor bite leaves Bank Shot for the haul", _player.intent.harpoon_pressed and not _player.intent.line_pressed)
	_consume()
	_t.check("the new anchor line survives its first tick", _player.kit.hooked and _player.kit.anchor_body == guard)
	_fresh("bank_shot")
	_player.grapple_to(guard.global_position, Vector3.LEFT, guard)
	_t.check("a closed anchor ride leaves room for other casts", not _driver.try_bank())
	_set_guard(guard, true)
	_t.check("the open core still waits for a committed haul", not _driver.try_bank())
	Augments.commit_smash(_player.kit, _player.tuning, _player.state.velocity)
	_driver.play_cast()
	_poll_slots()
	_consume()
	_t.check("a committed anchor haul can bank", _casts == [Augments.LINE_SMASH] and _player.kit.hooked,
		"line %s, fired %s" % [_player.kit.line_state, _casts])


func _retarget(body: Node3D, guard: Node3D) -> void:
	_fresh("bank_shot")
	guard.harpoon_anchor = true
	_set_guard(guard, false)
	_player.grapple_to(body.global_position, Vector3.LEFT, body)
	_hand(body)
	_t.check("retarget fixture leaves the body haul outside LINE_SMASH", _player.kit.hooked and _player.kit.on_body and _player.kit.line_state != Augments.LINE_SMASH)
	_driver._anchor_fight(guard, false, DT)
	_t.check("anchor Warden becomes the fight target", _driver._anchor_target == guard)


func _retarget_casts(body: Node3D, guard: Node3D) -> void:
	_retarget(body, guard)
	_t.check("slot 2 remains available after retarget", _driver._cast(2))
	_retarget(body, guard)
	_player.kit.drop_line("retarget")
	_player.kit.rewind_left = 0.0
	_player.grapple_to(guard.global_position, Vector3.LEFT, guard)
	Augments.commit_smash(_player.kit, _player.tuning, _player.state.velocity)
	_set_guard(guard, true)
	_hand(guard)
	_t.check("later open-core smash permits slot 3 after retarget", _player.intent.line_pressed)
	_consume()
	_t.eq("retarget Bank Shot casts on the later smash", _casts, [Augments.LINE_SMASH])
	_retarget(body, guard)
	_set_guard(guard, true)
	_player.abilities.meter.value = _player.abilities.meter.CAP
	_player.abilities.meter.locked = false
	_driver._ultimate_hands(guard)
	_t.check("Q remains available on the open core after retarget", _driver.source.press.get("ultimate_pressed", false))


func _closed_guard_hold(guard: Node3D) -> void:
	_fresh("bank_shot")
	guard.harpoon_anchor = false
	_set_guard(guard, false)
	_player.grapple_to(guard.global_position, Vector3.LEFT, guard)
	Augments.commit_smash(_player.kit, _player.tuning, _player.state.velocity)
	_driver._fight_target = guard
	_player.abilities.meter.value = _player.abilities.meter.CAP
	_player.abilities.meter.locked = false
	for tick in 3:
		_hand(guard)
		_t.check("closed-guard tick %d refuses slot 2" % tick, not _driver._cast(2))
		_t.eq("closed-guard tick %d keeps await_smash after slot 2" % tick, _driver._cast_phase, "await_smash")
		_driver._ultimate_hands(guard)
		_t.check("closed-guard tick %d keeps await_smash and refuses Q" % tick,
			_driver._cast_phase == "await_smash" and not _driver.source.press.get("ultimate_pressed", false))
	_set_guard(guard, true)
	_hand(guard)
	_t.check("stagger casts Bank Shot on the next harpoon tick", _player.intent.line_pressed)
	_consume()
	_t.eq("closed-guard hold ends with one smash cast", _casts, [Augments.LINE_SMASH])

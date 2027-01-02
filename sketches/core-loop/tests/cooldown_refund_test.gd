# smoke: timeout=120s (a good blow or a near miss takes a second off the moves that wait, never more than half a wait)
extends SceneTree
# guards: src/core/ability_state.gd give_back

const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Combat := preload("res://src/combat/combat.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Measurement := preload("res://tools/pattern_dps.gd")
const T := preload("res://tests/support/t.gd")

# Every pilot first, without a game: both waits get shorter, and half of each stands under any storm of blows. Then in
# the game: a ram at full roll, a slam and a near miss give time back. A slow bump, a shot, an item and being hit do not.
# `--plant-hurt` gives time back for being hit as well.

const DT := 1.0 / 60.0
const STORM_S := 60.0
const FULL_ROLL := 30.0
const BUMP := 9.0


class StillMachine extends "res://src/combat/enemy.gd":
	func state_name() -> String:
		return "idle"


var _t := T.new("cooldown_refund_test")
var _game: Node
var _begun := false


func _initialize() -> void:
	for def: ClassDef in ClassDef.all():
		_pilot(def)
	_game = Measurement.MeasurementGame.new()
	_game.set("test_mode", true)
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _begun:
		quit(_t.verdict())
		return true
	if not _game.get("ticked"):
		return false
	_begun = true
	Measurement.prepare(_game)
	_in_the_game()
	return false


func _pilot(def: ClassDef) -> void:
	for slot: String in AbilityState.REFUND_SLOTS:
		var a := AbilityState.new()
		a.fit(def)
		var wait := a.cooldown_of(slot)
		if wait <= 0.0:
			continue
		var title := "%s %s" % [def.display_name, slot]
		var _ok := _t.near(title + " that is ready takes nothing", a.give_back(), 0.0, 0.001)
		_ok = _t.check(title + " is spent", a.spend(slot))
		_ok = _t.near(title + " waits a second less", a.give_back(), minf(AbilityState.GIVEN_BACK_S, wait * 0.5), 0.001)
		var told := a.drain_refunds()
		_ok = _t.check(title + " tells the row once", told.size() == 1 and told[0]["slot"] == slot, "%s" % [told])
		var casts := 0
		var last := -1.0
		var shortest := INF
		a.refill()
		for i in roundi(STORM_S / DT):
			var now := i * DT
			if a.ready(slot) and a.spend(slot):
				casts += 1
				if last >= 0.0:
					shortest = minf(shortest, now - last)
				last = now
			var _given := a.give_back()
			a.tick(DT)
		_ok = _t.check(title + " keeps half of its wait in a storm of blows",
			casts > 2 and shortest >= wait * AbilityState.REFUND_CYCLE_SHARE - 2.0 * DT, "%.2f s of %.2f s, %d casts" % [shortest, wait, casts])


func _in_the_game() -> void:
	var events: GameEvents = _game.get("events")
	var combat: Combat = _game.get("combat")
	var run: RunState = _game.get("run")
	if "--plant-hurt" in OS.get_cmdline_user_args():
		var _c := events.player_hit.connect(func(_amount: float, _source: String) -> void: var _g := _abilities().give_back())
	var _ok := _t.near("a slow bump gives nothing", _blow("ram", "", BUMP), 0.0, 0.001)
	_ok = _t.near("a shot gives nothing", _blow("bolt", "weapon", FULL_ROLL), 0.0, 0.001)
	_ok = _t.near("an item's blow gives nothing", _blow("ram", "item_proc", FULL_ROLL), 0.0, 0.001)
	run.hp = run.max_hp
	_ok = _t.near("being hit gives nothing", _wait_less(func() -> void: run.damage(10.0, "test")), 0.0, 0.001)
	_ok = _t.check("nothing was learned yet", not combat.discovered.has("time_back"))
	_ok = _t.near("a ram at full roll gives a second", _blow("ram", "", FULL_ROLL), 1.0, 0.001)
	_ok = _t.near("a slam gives a second", _blow("slam", "", BUMP), 1.0, 0.001)
	_ok = _t.near("a near miss gives a second",
		_wait_less(func() -> void: events.near_miss.emit("threat_instant", Measurement.BALL)), 1.0, 0.001)
	_ok = _t.check("the codex has it", combat.discovered.has("time_back"))


func _abilities() -> AbilityState:
	var player: PlayerBall = _game.get("player")
	return player.abilities


func _blow(kind: String, source: String, force: float) -> float:
	var combat: Combat = _game.get("combat")
	var machine := StillMachine.new()
	machine.hp = 1000000.0
	machine.max_hp = machine.hp
	machine.collision_layer = 0
	machine.collision_mask = 0
	_game.add_child(machine)
	machine.global_position = Measurement.BALL + Vector3.FORWARD * 5.0
	var less := _wait_less(func() -> void: combat.strike(machine, kind, force, "", source))
	machine.free()
	return less


# How much shorter the wait of the line is after `what`.
func _wait_less(what: Callable) -> float:
	var a := _abilities()
	a.refill()
	var _spent := a.spend(AbilityState.LINE)
	var line: AbilityState.Slot = a.slot(AbilityState.LINE)
	what.call()
	return line.recharge

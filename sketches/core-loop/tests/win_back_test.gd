# smoke: solo fixed-fps=90 timeout=120s
extends SceneTree

# Health does not mend by itself. Part of what a blow took stays loose for a few seconds, and hard hits at speed win it
# back. First the bare rule at three clocks, then a real ball in a real park, then the dial that sizes a blow.
# PLANT --plant-slow -> [a real ram at speed wins health back]

const T := preload("res://tests/support/t.gd")
const WinBack := preload("res://src/core/win_back.gd")
const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Combat := preload("res://src/combat/combat.gd")
const BLOW := 40.0

var t := T.new("win_back_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ChallengeDials.reset()
	for hz: int in [60, 90, 120]:
		_rule(1.0 / hz, "%d Hz: " % hz)
	_blow_sizes()
	await _real()
	quit(t.verdict())


# What `hits` hard hits win back `after` seconds from the blow.
func _won(delta: float, after: float, fast: bool, hits: int) -> float:
	var chance := WinBack.new()
	chance.took(BLOW)
	for i in roundi(after / delta):
		chance.step(delta, fast)
	var won := 0.0
	for i in hits:
		won += chance.hit()
	return won


func _rule(delta: float, clock: String) -> void:
	var whole := BLOW * WinBack.SHARE
	var _ok1 := t.near(clock + "one hit at speed wins a third of what can be won", _won(delta, 0.5, true, 1), whole / WinBack.HITS, 0.01)
	var _ok2 := t.near(clock + "three hits win all of it, and more win no more", _won(delta, 0.5, true, 9), whole, 0.01)
	var _ok3 := t.eq(clock + "a slow ball wins nothing", _won(delta, 0.5, false, 9), 0.0)
	var _ok4 := t.eq(clock + "after the window nothing is left", _won(delta, WinBack.WINDOW_S + 0.1, true, 9), 0.0)
	var half := (WinBack.WINDOW_S + WinBack.STAYS_S) * 0.5
	var _ok5 := t.near(clock + "half way through the slipping half is left", _won(delta, half, true, 9), whole * 0.5, 0.5)
	var chance := WinBack.new()
	chance.step(delta, true)
	var _ok6 := t.eq(clock + "without a blow there is nothing to win", chance.hit(), 0.0)
	chance.took(BLOW)
	chance.took(1.0)
	var _ok7 := t.near(clock + "a scratch does not shut the chance of a big blow", chance.loose, whole, 0.01)
	chance.took(BLOW)
	var _ok9 := t.eq(clock + "the crowd pays nothing for a blow another machine dealt", _from_dealer(delta, false, false), 0.0)
	var _ok10 := t.check(clock + "the machine that dealt it pays, and so does a heavy one", _from_dealer(delta, true, false) > 0.0 and _from_dealer(delta, false, true) > 0.0)
	var _ok8 := t.near(clock + "a second big blow does not add to it", chance.loose, whole, 0.01)


# One hit after a blow by a known machine, on that machine or on another.
func _from_dealer(delta: float, same: bool, heavy: bool) -> float:
	var dealer := RefCounted.new()
	var other := RefCounted.new()
	var chance := WinBack.new()
	chance.took(BLOW, 1.0, dealer)
	chance.step(delta, true)
	return chance.hit(dealer if same else other, heavy)


func _blow_sizes() -> void:
	var run := RunState.new()
	var told := true
	var bus: GameEvents = GameEvents.new()
	run.events = bus
	for size: float in [1.0, 2.0]:
		ChallengeDials.set_overrides({"pilot.hurt_mult": size}, true)
		run.hp = run.max_hp
		run.mass = 0.0
		run.damage(10.0, "test")
		told = t.near("a blow of 10 takes %s with the hurt dial at %s" % [10.0 * size, size], run.max_hp - run.hp, 10.0 * size, 0.01) and told
	run.hp = run.max_hp
	run.mass = 100.0
	run.armor_mode = true
	run.damage(30.0, "test")
	told = t.near("doubled, a blow of 30 takes 50 past 10 of armour", run.max_hp - run.hp, 50.0, 0.01) and told
	for row: Array in [[2.0, 44.0, RunState.GROWN_BLOW_SHARE * 0.5], [1.0, 80.0, 0.4], [2.0, 80.0, 0.4]]:
		ChallengeDials.set_overrides({"pilot.hurt_mult": row[0]}, true)
		run.hp = run.max_hp
		run.mass = 9000.0
		run.damage(run.max_hp * row[1] / 100.0, "test")
		told = t.near("at %s a blow of %s %% takes no more than a third past armour, or what it took before" % [row[0], row[1]], (run.max_hp - run.hp) / run.max_hp, row[2], 0.001) and told
	ChallengeDials.set_overrides({"pilot.hurt_mult": 0.5}, true)
	run.hp = run.max_hp
	run.damage(RunState.SCRIPTED_KILL, "test")
	told = t.eq("a scripted kill still kills with the hurt dial at 0.5", run.hp, 0.0) and told
	ChallengeDials.set_overrides({})
	told = t.eq("the hurt dial ships at 1", ChallengeDials.value("pilot.hurt_mult"), 1.0) and told
	run.armor_mode = false
	run.events = null
	bus.free()
	var _told := told
	ChallengeDials.reset()


func _real() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	var ball: PlayerBall = game.player
	ball.source = Intent.Scripted.new()
	var flow: Object = game.flow
	flow.call("press_start")
	flow.call("choose_class", 0)
	for _i in 6:
		await physics_frame
	var run: RunState = game.run
	var combat: Combat = game.ctx.spawner
	var at := ball.ball_position()
	run.hp = run.max_hp * 0.5
	var before := run.hp
	for _i in 180:
		await physics_frame
	var _ok1 := t.near("two seconds of rolling mend nothing", run.hp, before)
	for fast: bool in [false, true]:
		var enemy: Node3D = combat.spawn_enemy("chaser", at + Vector3(0.0, 30.0, 0.0))
		enemy.set("hp", 9000.0)
		run.hp = run.max_hp
		run.win_back.forget()
		run.damage(20.0, "test")
		before = run.hp
		ball.reset_to(at, Vector3(40.0 if fast and not T.plant_active("--plant-slow") else 0.0, 0.0, 0.0))
		for _i in 3:
			await physics_frame
		combat.strike(enemy, "shot", 5.0)
		var shot := run.hp - before
		combat.strike(enemy, "ram", 200.0)
		var won := run.hp - before
		if fast:
			var _ok2 := t.check("a real ram at speed wins health back", won > 1.0, "%.1f" % won)
		else:
			var _ok3 := t.near("a slow ram wins nothing", won, 0.0)
		var _ok4 := t.near("a shot that only scratches wins nothing, fast %s" % fast, shot, 0.0)
		enemy.queue_free()
	game.free()

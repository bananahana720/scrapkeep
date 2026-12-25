# smoke: solo timeout=300s fixed-fps=120
extends SceneTree

# A ball that waits in the Lamp Warden's bowl calls his machines. They appear 25 m away or more, never in the lens, and
# no blow of theirs lands within a second of their coming. When they are called and how soon they strike is printed.
# PLANT --plant-near -> [they appear 25 m away or more]
# Evidence limit: the ball is placed at rest and never moves away.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const FLAT := Vector3(1, 0, 1)
const AWAY_M := 25.0
const SIGN_S := 1.0
const WATCH_S := 9.0
# Where the ball waits, from the middle of the bowl.
const PLACES := [Vector3(0, 0, 20), Vector3(-12, 0, 8), Vector3(18, 0, -10), Vector3(4, 0, 34), Vector3(0, 0, 11)]

var t := T.new("caisson_brood_test")
var _game
var _warden
var _fight
var _hurt := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(4):
			break
	_warden = _game.flow.warden
	for i in 900:
		if _warden.mount_driver.caisson != null:
			break
		await physics_frame
	_fight = _warden.mount_driver.caisson
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson", _fight != null):
		if T.plant_active("--plant-near"):
			_fight.called_m = 6.0
		_game.events.player_hit.connect(func(amount: float, source: String) -> void: _hurt.append([source, amount]))
		for hz in [60, 120]:
			Engine.physics_ticks_per_second = hz
			for place: Vector3 in PLACES:
				await _wait_there(hz, place)
	Engine.physics_ticks_per_second = rate
	StageLocks.active = locks
	quit(t.verdict())


func _wait_there(hz: int, place: Vector3) -> void:
	var label := "%d Hz, ball at %s" % [hz, place]
	for foe in _rack():
		foe.withdraw()
	await physics_frame
	await physics_frame
	_fight.rig.drain(4)
	_fight.lose(4)
	var spot: Vector3 = _game.ctx.terrain.drop_point(_fight.centre.x + place.x, _fight.centre.z + place.z, 1.3)
	_game.player.reset_to(spot, Vector3.ZERO)
	_hurt.clear()
	var came := -1.0
	var away := INF
	var marked := -1.0
	var struck := -1.0
	for i in roundi(WATCH_S * hz):
		_game.run.hp = _game.run.max_hp
		_fight.rig.call_off()
		await physics_frame
		var now := float(i) / hz
		var rack := _rack()
		if came < 0.0 and not rack.is_empty():
			came = now
			for foe in rack:
				away = minf(away, ((foe.global_position - _game.player.shown_position()) * FLAT).length())
		if came >= 0.0 and marked < 0.0 and rack.any(func(foe) -> bool: return foe.is_telegraphing()):
			marked = now - came
		if came >= 0.0 and struck < 0.0 and _hurt.any(func(hit: Array) -> bool: return hit[1] > 0.0):
			struck = now - came
	print("BROOD %s: called after %.2f s, nearest %.1f m, first mark %.2f s later, first blow %.2f s later (-1: none)" % [label, came, away, marked, struck])
	t.check(label + ": a waiting ball calls them", came >= 0.0)
	t.check(label + ": they appear 25 m away or more", away >= AWAY_M, "%.1f m" % away)
	t.check(label + ": and nothing hurts for a second", struck < 0.0 or struck >= SIGN_S, "%.2f s" % struck)


func _rack() -> Array:
	return get_nodes_in_group("enemy").filter(func(foe) -> bool: return foe.kind == "swarm_remnant" and not foe.is_dead())

extends SceneTree
# smoke: fixed-fps=60 (a fight's end is timed on the game's clock)

# What an ordinary fight is to the cards and the pilot (screen_busy.gd), in the first park with real machines and a real
# shell, at three physics rates: an exchange of blows, never the mere presence of machines. Idle machines hold nothing
# back, whatever the crowd score says. A machine winding up near the ball, a mark laid near it from afar, a shell on its
# way, a hit given and a hit taken each are a fight, and each is over LULL_S after the last blow.
#
# PLANT --plant-crowd -> [a machine at 50 m doing nothing is no fight]
# PLANT --plant-crowd -> [three machines beside the ball doing nothing are no fight]
# PLANT --plant-no-reach -> [a machine winding up far off is no fight]
# PLANT --plant-no-reach -> [a shell that comes down well beside the ball is no fight]
# PLANT --plant-windup -> [a machine winding up near the ball is a fight]
# PLANT --plant-mark -> [a blow marked near the ball from afar is a fight]
# PLANT --plant-shot -> [a shell on its way to the ball is a fight]
# PLANT --plant-given -> [a hit given is a fight]
# PLANT --plant-taken -> [a hit taken is a fight]
# PLANT --plant-here -> [a machine winding up 50 m ahead of a fast ball is a fight]
# PLANT --plant-endless -> [the fight is over soon after the last blow]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const MachineNear := preload("res://tests/support/machine_near.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

const RATES := [60, 90, 120]
const FLIGHT_S := 1.9
const PLANTS := {
	"--plant-crowd": ["and node.winding_up() \\\n\t\t\t\tand (_near(node.global_position, at, to, NEAR_M) or", "and (_near(node.global_position, at, to, 60.0) or"],
	"--plant-no-reach": ["<= metres", "<= 1000.0"],
	"--plant-windup": ["(_near(node.global_position, at, to, NEAR_M) or", "(false or"],
	"--plant-mark": ["or _mark_near(node.telegraph(), at, to))", "or false)"],
	"--plant-shot": ["and _near(shot.get(\"landing\"), at, to, LANDS_M)", "and false"],
	"--plant-given": ["_force: float): _blows_for = LULL_S)", "_force: float): pass)"],
	"--plant-taken": ["_hit = HIT_S; _blows_for = LULL_S)", "_hit = HIT_S)"],
	"--plant-here": ["velocity.z) * AHEAD_S", "velocity.z) * 0.0"],
	"--plant-endless": ["maxf(0.0, _blows_for - delta)", "_blows_for"],
}

var _t := T.new("fight_exchange_test")
var _game
var _busy
var _hz := 60


func _initialize() -> void:
	for plant: String in PLANTS:
		if T.plant_active(plant):
			_plant(ScreenBusy, PLANTS[plant][0], PLANTS[plant][1])
	_run.call_deferred()


func _plant(script: GDScript, good: String, bad: String) -> void:
	_t.check("the plant finds its place", script.source_code.count(good) == 1)
	script.source_code = script.source_code.replace(good, bad)
	script.reload()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _pass(0.2)
	ClearScreen.now(_game)
	_busy = _game.ctx.screen_busy
	for hz: int in RATES:
		_hz = hz
		Engine.physics_ticks_per_second = hz
		await _idle()
		await _coming()
		await _ahead()
		await _struck()
	Engine.physics_ticks_per_second = 60
	_game.free()
	quit(_t.verdict())


# The ball holds still, so that every distance stays what it was set to.
func _pass(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		_game.player.set_velocity_now(Vector3.ZERO)
		await process_frame
		left -= _game.get_process_delta_time()


func _ball() -> Vector3:
	return _game.player.shown_position()


# A real thrower that only stands there: its own steps are off.
func _machine(metres: float, way := Vector3.RIGHT) -> Node3D:
	var machine: Node3D = _game.ctx.spawner.spawn_enemy("lobber", _ball() + way * metres)
	machine.process_mode = Node.PROCESS_MODE_DISABLED
	machine.global_position = _ball() + way * metres
	return machine


# Nothing of the case before, nor any machine of the park's own, is left.
func _clean() -> void:
	for group in ["enemy", "enemy_shot", "telegraph", Threat.GROUP]:
		for node in get_nodes_in_group(group):
			node.queue_free()
	await _pass(0.1)
	_busy.fight_over()
	await _pass(0.1)
	_t.check("nothing is on before the case", not _busy.fighting(), "%d Hz" % _hz)


func _is_no_fight(what: String) -> void:
	_game.events.pressure_changed.emit(1.0)
	var on := false
	for i in 10:
		await _pass(0.1)
		on = on or _busy.fighting()
	_t.check(what, not on, "%d Hz" % _hz)
	_game.events.pressure_changed.emit(0.0)


func _is_a_fight(what: String) -> void:
	await _pass(0.1)
	_t.check(what, _busy.fighting(), "%d Hz" % _hz)


func _idle() -> void:
	await _clean()
	_machine(50.0)
	await _is_no_fight("a machine at 50 m doing nothing is no fight")
	for way: Vector3 in [Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		_machine(12.0, way)
	await _is_no_fight("three machines beside the ball doing nothing are no fight")
	await _clean()
	_machine(50.0).set_windup_fact_progress(0.3)
	await _is_no_fight("a machine winding up far off is no fight")
	await _clean()
	_throw(_machine(50.0), _ball() + Vector3.BACK * 25.0)
	await _is_no_fight("a shell that comes down well beside the ball is no fight")


func _throw(machine: Node3D, landing: Vector3) -> void:
	machine.fired.emit(machine.muzzle_point(), landing, FLIGHT_S)
	_t.check("the shell is in the air", get_nodes_in_group("enemy_shot").size() == 1, "%d Hz" % _hz)


func _coming() -> void:
	await _clean()
	var machine := _machine(20.0)
	machine.set_windup_fact_progress(0.3)
	await _is_a_fight("a machine winding up near the ball is a fight")
	machine.free()
	await _pass(ScreenBusy.LULL_S - 0.3)
	_t.check("the fight goes on for a while after the last blow", _busy.fighting(), "%d Hz" % _hz)
	await _pass(0.5)
	_t.check("the fight is over soon after the last blow", not _busy.fighting(), "%d Hz" % _hz)
	await _clean()
	var striker := MachineNear.stand(_game, 50.0)
	striker.mark = Telegraph.ring(_game, _game.world.terrain, Threat.Type.INSTANT, _ball() + Vector3.BACK * 5.0, 3.0)
	await _is_a_fight("a blow marked near the ball from afar is a fight")
	await _clean()
	_throw(_machine(50.0), _ball() + Vector3.BACK * 8.0)
	await _is_a_fight("a shell on its way to the ball is a fight")


# Only one step of the rule is asked for, so the ball has not moved yet.
func _ahead() -> void:
	await _clean()
	_machine(50.0).set_windup_fact_progress(0.3)
	for case: Array in [[Vector3.LEFT, false, "a machine winding up 50 m behind a fast ball is no fight"],
			[Vector3.RIGHT, true, "a machine winding up 50 m ahead of a fast ball is a fight"]]:
		_busy.fight_over()
		_game.player.state.velocity = case[0] * 20.0
		_busy.step(0.0)
		_t.check(case[2], _busy.fighting() == case[1], "%d Hz" % _hz)


func _struck() -> void:
	await _clean()
	_game.ctx.spawner.strike(_machine(5.0), "ram", 1.0)
	await _is_a_fight("a hit given is a fight")
	await _clean()
	_game.run.damage(1.0, "lobber")
	await _is_a_fight("a hit taken is a fight")
